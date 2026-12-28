// Dal modello 3D ai file per stampa 3D, nuvole di punti e BIM: logica pura, senza DOM. Z in alto. La posizione geografica non compare mai (R19).
const Formati = (() => {
  // Nel browser Logica e Solido sono già globali.
  const L = typeof module !== 'undefined' ? require('./logica.js') : Logica, S = typeof module !== 'undefined' ? require('./solido.js') : Solido;
  const AVVISO = 'Muri senza spessore: la scansione non lo misura. Scale schematiche. Rilievo indicativo, non catastale.', DEMO = 'DATI DIMOSTRATIVI, non misurati. ';
  const avviso = p => (p.dimostrativa ? DEMO : '') + AVVISO;
  const su = ([x, y, z]) => [x, -z, y];
  const normale = ([a, b, c]) => { const u = b.map((x, i) => x - a[i]), w = c.map((x, i) => x - a[i]), n = [u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]], l = Math.hypot(...n) || 1; return n.map(x => x / l); };
  const punto = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2], gira = ([a, b, c]) => [a, c, b];
  // Facce dritte: oggetti verso fuori, pavimenti e gradini verso l'alto, il resto verso la stanza se si sa da che parte sta.
  const orientati = k => {
    const t = k.triangoli; if (!t.length) return t;
    if (k.tipo === 'oggetto') { const c = k.sorgente.trasformata.slice(12, 15); return t.map(f => punto(normale(f), f[0].map((x, i) => x - c[i])) < 0 ? gira(f) : f); }
    const verso = k.tipo === 'pavimento' || k.tipo === 'scala' ? [0, 1, 0] : k.interno;
    return verso && t.reduce((s, f) => s + punto(normale(f), verso), 0) < 0 ? t.map(gira) : t;
  };
  // Pezzi pronti: Z in alto, facce orientate. Un punto non valido si dichiara qui, non nel programma che apre il file.
  const pronti = v => {
    if (!v.some(k => k.triangoli.length)) throw new Error('Non c\'è nulla da esportare');
    const r = v.map(k => ({ k, t: orientati(k).map(f => f.map(su)) }));
    if (r.some(({ t }) => t.some(f => f.some(q => !q.every(Number.isFinite))))) throw new Error('Il rilievo contiene coordinate non valide');
    return r;
  };
  // Vertici in comune fra i triangoli dello stesso pezzo, al millesimo di millimetro.
  const rete = t => {
    const punti = [], visti = new Map(), facce = t.map(f => f.map(q => { const c = q.map(x => Math.round(x * 1e6)).join(); if (!visti.has(c)) visti.set(c, punti.push(q) - 1); return visti.get(c); }));
    return { punti, facce };
  };

  // STL binario in millimetri. Il formato non dichiara l'unità: lo dice l'intestazione.
  const stl = (p, v) => {
    const t = pronti(v).flatMap(x => x.t), file = new ArrayBuffer(84 + 50 * t.length), w = new DataView(file);
    const testa = `Pianta. ${p.dimostrativa ? 'DATI DIMOSTRATIVI. ' : ''}Unita: mm, Z in alto. Muri senza spessore.`.padEnd(80);
    for (let i = 0; i < 80; i++) w.setUint8(i, testa.charCodeAt(i));
    w.setUint32(80, t.length, true);
    t.forEach((f, i) => [normale(f), ...f.map(q => q.map(x => x * 1000))].flat().forEach((x, j) => w.setFloat32(84 + i * 50 + j * 4, x, true)));
    return file;
  };

  // PLY binario in metri, con i colori del modello 3D sui vertici.
  const ply = (p, v) => {
    const r = pronti(v).map(({ k, t }) => ({ c: S.COLORI[k.tipo].map(x => Math.round(x * 255)), ...rete(t) })), nv = r.reduce((s, x) => s + x.punti.length, 0), nf = r.reduce((s, x) => s + x.facce.length, 0);
    // L'intestazione è solo ASCII e finisce con una parola che un nome non deve contenere.
    const pulito = s => String(s ?? '').normalize('NFKD').replace(/\p{M}+/gu, '').replace(/[\s\p{C}]+/gu, ' ').replace(/[^\x20-\x7e]/gu, '?').replace(/end_header/gi, 'end header').trim();
    const testa = new TextEncoder().encode(['ply', 'format binary_little_endian 1.0', `comment Pianta - ${pulito(p.nome)}`, ...(p.dimostrativa ? ['comment DATI DIMOSTRATIVI, non misurati'] : []), 'comment Metri, Z in alto', `comment ${pulito(AVVISO)}`,
      `element vertex ${nv}`, ...['x', 'y', 'z'].map(x => `property float ${x}`), ...['red', 'green', 'blue', 'alpha'].map(x => `property uchar ${x}`), `element face ${nf}`, 'property list uchar int vertex_indices', 'end_header', ''].join('\n'));
    const file = new ArrayBuffer(testa.length + nv * 16 + nf * 13), w = new DataView(file); new Uint8Array(file).set(testa); let o = testa.length, n = 0;
    for (const { c, punti } of r) for (const q of punti) { q.forEach((x, i) => w.setFloat32(o + i * 4, x, true)); c.forEach((x, i) => w.setUint8(o + 12 + i, x)); o += 16; }
    for (const { punti, facce } of r) { for (const f of facce) { w.setUint8(o, 3); f.forEach((x, i) => w.setInt32(o + 1 + i * 4, n + x, true)); o += 13; } n += punti.length; }
    return file;
  };

  // GlobalId dell'IFC: 128 bit in 22 cifre, base 64 con un alfabeto proprio.
  const CIFRE = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_$';
  const comprimi = esa => { let n = BigInt('0x' + esa), r = ''; for (let i = 0; i < 22; i++) { r = CIFRE[Number(n & 63n)] + r; n >>= 6n; } return r; };
  const standard = id => { const e = String(id ?? '').replaceAll('-', ''); return /^[0-9a-f]{32}$/i.test(e) ? comprimi(e) : null; };
  // Quattro impronte da 32 bit: non serve segretezza, solo lo stesso risultato ogni volta.
  const impronta = s => comprimi([0x9E3779B9, 0x243F6A88, 0xB7E15162, 0x6A09E667].map(h => {
    for (let i = 0; i < s.length; i++) { h = Math.imul(h ^ s.charCodeAt(i), 0x5BD1E995); h ^= h >>> 15; }
    h = Math.imul(h ^ (h >>> 16), 0x85EBCA6B); h = Math.imul(h ^ (h >>> 13), 0xC2B2AE35); return ((h ^ (h >>> 16)) >>> 0).toString(16).padStart(8, '0');
  }).join(''));
  // Guarda tutta la proprietà e non solo ciò che si esporta: così un elemento conserva il suo GlobalId anche esportando un piano solo.
  const anagrafe = p => {
    const tutti = [['', p.id]], usati = new Set(), noti = new Map(), chiave = (dove, id) => JSON.stringify([dove, id]);
    for (const e of p.edifici) { tutti.push(['edificio', e.id]); for (const f of e.piani) { tutti.push(['piano', f.id]); for (const st of f.stanze) { tutti.push([f.id, st.id]); for (const s of [...st.superfici, ...st.oggetti]) tutti.push([f.id + '/' + st.id, s.id]); } } }
    for (const s of p.scale ?? []) tutti.push(['scala', s.id]);
    const nuovo = seme => { let g, i = 0; do g = impronta(seme + (i++ || '')); while (usati.has(g)); usati.add(g); return g; }, doppi = [];
    for (const [dove, id] of tutti) { const g = standard(id), c = chiave(dove, id); if (noti.has(c)) continue; if (g && !usati.has(g)) { usati.add(g); noti.set(c, g); } else { noti.set(c, null); doppi.push(c); } }
    for (const c of doppi) noti.set(c, nuovo(c));
    // Ogni GlobalId si consegna una volta sola.
    return { nuovo, di: (dove, id) => { const c = chiave(dove, id), g = noti.get(c); if (!g) return nuovo(c); noti.delete(c); return g; } };
  };

  // Valori STEP. I testi sono solo ASCII: il resto diventa \X2\ o, fuori dal BMP, \X4\.
  const testo = (s, max = Infinity) => "'" + Array.from(String(s ?? '').replace(/\p{Cs}/gu, '\ufffd').replace(/[\p{Cc}\u2028\u2029]+/gu, ' ').trim()).slice(0, max).join('').replace(/[^\x20-\x7e]+|['\\]/gu, m => {
    if (m === "'" || m === '\\') return m + m;
    return m.replace(/[\u{10000}-\u{10ffff}]+|[^\u{10000}-\u{10ffff}]+/gu, q => { const alto = q.codePointAt(0) > 0xffff; return (alto ? '\\X4\\' : '\\X2\\') + Array.from(q, c => c.codePointAt(0).toString(16).toUpperCase().padStart(alto ? 8 : 4, '0')).join('') + '\\X0\\'; });
  }) + "'";
  const nome = s => testo(s, 255), num = x => { const r = x.toFixed(6).replace(/0+$/, ''); return /^-0?0\.$/.test(r) ? '0.' : r; };
  const lista = a => `(${a.join()})`, misura = x => Number.isFinite(x) && x > 0 ? num(x) : '$';
  const ARREDI = { letto: 'BED', tavolo: 'TABLE', divano: 'SOFA', sedia: 'CHAIR', 'mobile contenitore': 'NOTDEFINED' };
  const fonte = (k, m) => {
    const s = k.sorgente; if (k.tipo === 'scala') return 'non misurata';
    if (k.tipo === 'oggetto') return s.provenienza === 'osservato' ? 'scansione' : 'non misurata';
    return s.aMano?.[m] ? 'a mano' : s.scansione?.[m] ? 'scansione' : 'non misurata';
  };

  // IFC4 in metri. Un piano IFC per ogni piano presente nei pezzi, con le sue stanze; le scale stanno nel piano da cui partono.
  const ifc = (p, v) => {
    const pezzi = pronti(v), righe = [], ids = anagrafe(p), e = (tipo, ...a) => { righe.push(`#${righe.length + 1}=${tipo}(${a.join()});`); return '#' + righe.length; }, q = testo;
    const assi = (x, y, z) => e('IFCAXIS2PLACEMENT3D', e('IFCCARTESIANPOINT', lista([x, y, z].map(num))), '$', '$'), posto = (sopra, z = 0) => e('IFCLOCALPLACEMENT', sopra, assi(0, 0, z));
    const contesto = e('IFCGEOMETRICREPRESENTATIONCONTEXT', '$', "'Model'", 3, '1.E-05', assi(0, 0, 0), '$'), corpo = e('IFCGEOMETRICREPRESENTATIONSUBCONTEXT', "'Body'", "'Model'", '*', '*', '*', '*', contesto, '$', '.MODEL_VIEW.', '$');
    const unita = e('IFCUNITASSIGNMENT', lista([['LENGTHUNIT', 'METRE'], ['AREAUNIT', 'SQUARE_METRE'], ['VOLUMEUNIT', 'CUBIC_METRE'], ['PLANEANGLEUNIT', 'RADIAN']].map(([a, b]) => e('IFCSIUNIT', '*', `.${a}.`, '$', `.${b}.`))));
    const gProgetto = ids.di('', p.id), g = s => `'${ids.nuovo(gProgetto + '|' + s)}'`;
    const progetto = e('IFCPROJECT', `'${gProgetto}'`, '$', nome(p.nome), q(avviso(p)), '$', '$', '$', lista([contesto]), unita);
    const aggrega = (chi, sopra, sotto) => { if (sotto.length) e('IFCRELAGGREGATES', g('parti|' + chi), '$', '$', '$', sopra, lista(sotto)); };
    const contiene = (chi, dove, che) => { if (che.length) e('IFCRELCONTAINEDINSPATIALSTRUCTURE', g('contiene|' + chi), '$', '$', '$', lista(che), dove); };
    const pSito = posto('$'), sito = e('IFCSITE', g('sito'), '$', "'Sito'", q('Posizione geografica non indicata.'), '$', pSito, '$', '$', '.ELEMENT.', '$', '$', '$', '$', '$'); aggrega('progetto', progetto, [sito]);

    const colori = new Map(), colore = tipo => {
      if (!colori.has(tipo)) { const [r, v, b, a] = S.COLORI[tipo]; colori.set(tipo, e('IFCSURFACESTYLE', nome(tipo), '.BOTH.', lista([e('IFCSURFACESTYLESHADING', e('IFCCOLOURRGB', '$', ...[r, v, b].map(num)), num(1 - a))]))); }
      return colori.get(tipo);
    };
    const forma = ({ k, t }, quota) => {
      const { punti, facce } = rete(t.map(f => f.map(([x, y, z]) => [x, y, z - quota]))), buone = facce.filter(([a, b, c]) => a !== b && b !== c && a !== c); if (!buone.length) return '$';
      // Solo la scatola intera di un oggetto racchiude un volume: il resto sono superfici.
      const chiusa = k.tipo === 'oggetto' && buone.length === 12 && punti.length === 8;
      const s = e('IFCTRIANGULATEDFACESET', e('IFCCARTESIANPOINTLIST3D', lista(punti.map(x => lista(x.map(num))))), '$', chiusa ? '.T.' : '.F.', lista(buone.map(f => lista(f.map(i => i + 1)))), '$');
      e('IFCSTYLEDITEM', s, lista([colore(k.tipo)]), '$');
      return e('IFCPRODUCTDEFINITIONSHAPE', '$', '$', lista([e('IFCSHAPEREPRESENTATION', corpo, "'Body'", "'Tessellation'", lista([s]))]));
    };
    const elemento = (x, sopra, quota) => {
      const { k } = x, s = k.sorgente, gid = ids.di(k.tipo === 'scala' ? 'scala' : k.pianoID + '/' + k.stanzaID, k.id), scala = k.tipo === 'scala';
      const comune = [`'${gid}'`, '$', nome(k.nome + (k.stanza ? ' - ' + k.stanza : '')), scala ? q('Scala schematica: gradini disegnati fra i due capi segnati, non rilevati.') : '$', nome(k.nome), posto(sopra), forma(x, quota), nome(k.id)];
      const fatto = {
        muro: () => e('IFCWALL', ...comune, '.NOTDEFINED.'), pavimento: () => e('IFCSLAB', ...comune, '.FLOOR.'), scala: () => e('IFCSTAIR', ...comune, '.NOTDEFINED.'),
        porta: () => e('IFCDOOR', ...comune, misura(s.altezza), misura(s.larghezza), '.DOOR.', '.NOTDEFINED.', '$'), finestra: () => e('IFCWINDOW', ...comune, misura(s.altezza), misura(s.larghezza), '.WINDOW.', '.NOTDEFINED.', '$'),
        oggetto: () => Object.hasOwn(ARREDI, k.nome) ? e('IFCFURNITURE', ...comune, `.${ARREDI[k.nome]}.`) : e('IFCBUILDINGELEMENTPROXY', ...comune, '.NOTDEFINED.'),
      }[k.tipo]();
      const dati = { provenienza: s.provenienza, affidabilita: s.affidabilita, fonteLarghezza: fonte(k, 'larghezza'), fonteAltezza: fonte(k, 'altezza'), stanza: k.stanza, ruolo: k.ruolo, schematica: scala || null, dimostrativo: p.dimostrativa || null };
      const voci = Object.entries(dati).filter(([, x]) => x != null && x !== '').map(([n, x]) => e('IFCPROPERTYSINGLEVALUE', `'${n}'`, '$', x === true ? 'IFCBOOLEAN(.T.)' : `IFCLABEL(${nome(x)})`, '$'));
      e('IFCRELDEFINESBYPROPERTIES', g('ha|' + gid), '$', '$', '$', lista([fatto]), e('IFCPROPERTYSET', g('dati|' + gid), '$', "'Pianta_Rilievo'", '$', lista(voci)));
      return fatto;
    };

    // Una scala di cui non si conosce il piano di partenza va nel primo presente.
    const piani = p.edifici.flatMap(d => d.piani), presenti = new Set(pezzi.map(({ k }) => k.pianoID ?? k.sorgente.bassoID)); if (!piani.some(f => presenti.has(f.id)) && piani.length) presenti.add(piani[0].id);
    const primo = piani.find(f => presenti.has(f.id))?.id, dove = k => k.pianoID ?? (piani.some(f => f.id === k.sorgente.bassoID) ? k.sorgente.bassoID : primo), edifici = [];
    for (const [i, d] of p.edifici.entries()) {
      const suoi = d.piani.filter(f => presenti.has(f.id)); if (!suoi.length) continue;
      const pEdificio = posto(pSito), gEdificio = ids.di('edificio', d.id), edificio = e('IFCBUILDING', `'${gEdificio}'`, '$', nome(d.nome || `Edificio ${i + 1}`), '$', '$', pEdificio, '$', '$', '.ELEMENT.', '$', '$', '$'), fatti = []; edifici.push(edificio);
      for (const f of suoi) {
        const quota = Number.isFinite(f.quota) ? f.quota : 0, pPiano = posto(pEdificio, quota), gPiano = ids.di('piano', f.id), qui = pezzi.filter(({ k }) => dove(k) === f.id), spazi = [], arredi = new Set();
        const piano = e('IFCBUILDINGSTOREY', `'${gPiano}'`, '$', nome(f.nome), '$', '$', pPiano, '$', nome(f.nome), '.ELEMENT.', num(quota)); fatti.push(piano);
        for (const st of f.stanze) {
          const pSpazio = posto(pPiano), gSpazio = ids.di(f.id, st.id), spazio = e('IFCSPACE', `'${gSpazio}'`, '$', nome(st.nome), '$', '$', pSpazio, '$', nome(st.nome), '.ELEMENT.', st.esterna ? '.EXTERNAL.' : '.INTERNAL.', '$'), a = L.areaPavimento(st); spazi.push(spazio);
          if (a > 0 && v.some(k => k.tipo === 'pavimento' && k.stanzaID === st.id)) e('IFCRELDEFINESBYPROPERTIES', g('ha|' + gSpazio), '$', '$', '$', lista([spazio]), e('IFCELEMENTQUANTITY', g('misure|' + gSpazio), '$', "'Qto_SpaceBaseQuantities'", '$', q('Area in pianta dei pavimenti rilevati'), lista([e('IFCQUANTITYAREA', "'GrossFloorArea'", '$', '$', num(a), '$')])));
          const suoi = qui.filter(x => x.k.tipo === 'oggetto' && x.k.stanzaID === st.id && !arredi.has(x)); suoi.forEach(x => arredi.add(x));
          contiene(gSpazio, spazio, suoi.map(x => elemento(x, pSpazio, quota)));
        }
        aggrega(gPiano, piano, spazi); contiene(gPiano, piano, qui.filter(x => !arredi.has(x)).map(x => elemento(x, pPiano, quota)));
      }
      aggrega(gEdificio, edificio, fatti);
    }
    aggrega('sito', sito, edifici);
    // La data è quella del rilievo, non di oggi: lo stesso rilievo dà lo stesso file.
    const data = new Date((Number.isFinite(p.modificata) ? p.modificata : 0) * 1000), ora = (isNaN(data) ? new Date(0) : data).toISOString().slice(0, 19) + '+00:00';
    return ['ISO-10303-21;', 'HEADER;', `FILE_DESCRIPTION((${[...(p.dimostrativa ? [DEMO.trim()] : []), AVVISO].map(x => q(x)).join()}),'2;1');`, `FILE_NAME(${nome((p.nome || 'Pianta') + '.ifc')},'${ora}',(''),(''),'Pianta','Pianta','');`, "FILE_SCHEMA(('IFC4'));", 'ENDSEC;', 'DATA;', ...righe, 'ENDSEC;', 'END-ISO-10303-21;', ''].join('\n');
  };
  return { stl, ply, ifc };
})();
if (typeof module !== 'undefined') module.exports = Formati;
