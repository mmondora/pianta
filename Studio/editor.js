// Modifiche a più elementi, calamita e versioni: logica pura, senza DOM.
const Editor = (L => {
  const VARCHI = ['porta', 'finestra', 'apertura'], piani = p => p.edifici.flatMap(e => e.piani);
  const pianoDi = (p, id) => piani(p).find(f => f.stanze.some(s => s.superfici.some(k => k.id === id)));
  const stanzaDi = (p, id) => L.stanze(p).find(s => s.superfici.some(k => k.id === id));
  const estremi = s => L.base(s).map(q => [q[0], q[2]]), lungo = (a, b) => Math.hypot(b[0] - a[0], b[1] - a[1]);
  const piede = s => s.trasformata[13] - s.altezza / 2;
  const uguali = (s, t) => {
    if (s.tipo !== t.tipo || Math.abs(piede(s) - piede(t)) > 0.01) return false; const [a, b] = estremi(s), [c, d] = estremi(t), v = (x, y) => lungo(x, y) < 0.01;
    return v(a, c) && v(b, d) || v(a, d) && v(b, c);
  };
  // Dividendo a T, da una parte il muro è intero e dall'altra a pezzi: stanno sulla stessa retta e si coprono in parte.
  const stessaParete = (s, t) => {
    if (s.tipo !== 'muro' || t.tipo !== 'muro' || Math.abs(piede(s) - piede(t)) > 0.01) return false; const [a, b] = estremi(s), l = lungo(a, b); if (l < 0.01) return false;
    const u = [(b[0] - a[0]) / l, (b[1] - a[1]) / l], e = estremi(t).map(q => [(q[0] - a[0]) * u[0] + (q[1] - a[1]) * u[1], (q[1] - a[1]) * u[0] - (q[0] - a[0]) * u[1]]);
    return e.every(k => Math.abs(k[1]) < 0.01) && Math.min(l, Math.max(e[0][0], e[1][0])) - Math.max(0, Math.min(e[0][0], e[1][0])) > 0.3;
  };
  // Solo stanze nate dalla stessa divisione: due muri accostati di stanze diverse restano due muri.
  const famiglia = s => s.divisaDa ?? s.id;
  // Lo stesso elemento può comparire in due ambienti ricavati dividendo una stanza: si muovono insieme.
  const conGemelle = (p, ids) => {
    const r = new Set(ids);
    for (const id of r) { const s = L.trova(p, id), f = s && s.tipo !== 'pavimento' && pianoDi(p, id), di = f && famiglia(stanzaDi(p, id)); if (f) for (const t of f.stanze.filter(x => famiglia(x) === di).flatMap(x => x.superfici)) if (uguali(s, t) || stessaParete(s, t)) r.add(t.id); }
    return [...r];
  };
  // Chi si muove: i muri con ciò che contengono, e a parte le aperture scelte senza il loro muro, che scorrono soltanto.
  const mobili = (p, ids) => {
    const tutte = L.stanze(p).flatMap(s => s.superfici), scelte = conGemelle(p, ids).map(id => tutte.find(s => s.id === id)).filter(Boolean);
    const muri = scelte.filter(s => s.tipo === 'muro'), di = new Set(muri.map(s => s.id)), contenute = tutte.filter(s => s.genitoreID && di.has(s.genitoreID)), gia = new Set(contenute.map(s => s.id));
    return { muri, contenute, sole: scelte.filter(s => VARCHI.includes(s.tipo) && !gia.has(s.id)) };
  };
  // Quanto può scorrere un'apertura restando nel suo muro. Se ne esce già, non deve uscirne di più.
  // Una porta comune a due ambienti deve restare in entrambi i muri.
  const muriDi = (p, s) => conGemelle(p, [s.id]).map(id => L.trova(p, L.trova(p, id).genitoreID)).filter(Boolean);
  const corsa = (p, s, d) => muriDi(p, s).reduce((v, m) => corsaIn(m, s, v), d);
  const corsaIn = (m, s, d) => {
    const u = [s.trasformata[0], s.trasformata[2]], t = estremi(m).map(q => (q[0] - s.trasformata[12]) * u[0] + (q[1] - s.trasformata[14]) * u[1]).sort((a, b) => a - b);
    return Math.max(Math.min(t[0] + s.larghezza / 2, 0), Math.min(Math.max(t[1] - s.larghezza / 2, 0), d));
  };
  // Sposta in pianta di [dx, dz] metri. Restituisce gli identificatori mossi, o false se non si è mosso nulla.
  const sposta = (p, ids, [dx, dz]) => {
    if (!Number.isFinite(dx) || !Number.isFinite(dz)) throw new Error('Spostamento non valido');
    const { muri, contenute, sole } = mobili(p, ids);
    if (!muri.length && !sole.length) throw new Error('Il pavimento resta dov\'è: scegli muri, porte o finestre');
    const di = new Set(muri.map(s => s.id));
    // Una stanza intera porta con sé mobili, scale, note e misure: lo fa l'app, qui resterebbero indietro.
    const intera = L.stanze(p).find(s => { const m = s.superfici.filter(k => k.tipo === 'muro'); return m.length > 2 && m.every(k => di.has(k.id)); });
    if (intera) throw new Error(`Hai scelto tutti i muri di ${intera.nome}: per spostare una stanza intera usa Allinea stanze nell'app`);
    const mossi = [], muovi = (s, x, z) => { if (Math.hypot(x, z) < 1e-6) return; s.trasformata[12] += x; s.trasformata[14] += z; s.provenienza = 'dichiarato'; mossi.push(s.id); };
    const passi = sole.map(s => { const u = [s.trasformata[0], s.trasformata[2]], k = corsa(p, s, dx * u[0] + dz * u[1]); return [s, u[0] * k, u[1] * k]; });
    for (const s of [...muri, ...contenute]) muovi(s, dx, dz);
    for (const x of passi) muovi(...x);
    return mossi.length ? mossi : false;
  };
  // Corregge lo spostamento perché ciò che si muove si fermi su angoli e linee dei muri vicini.
  const calamita = (p, ids, [dx, dz], soglia = 0.15) => {
    const niente = { delta: [dx, dz], guide: [], punto: null }, { muri, sole } = mobili(p, ids), primo = muri[0] ?? sole[0]; if (!primo) return niente;
    if (!muri.length) {
      const s = sole[0], m = s.genitoreID && L.trova(p, s.genitoreID); if (!m || sole.length > 1 && conGemelle(p, [s.id]).length < sole.length) return niente;
      const u = [s.trasformata[0], s.trasformata[2]], v = corsa(p, s, dx * u[0] + dz * u[1]), [a, b] = estremi(m), t = q => (q[0] - s.trasformata[12]) * u[0] + (q[1] - s.trasformata[14]) * u[1];
      const mete = [(t(a) + t(b)) / 2, Math.min(t(a), t(b)) + s.larghezza / 2, Math.max(t(a), t(b)) - s.larghezza / 2].filter(k => Math.abs(k - v) <= soglia).sort((x, y) => Math.abs(x - v) - Math.abs(y - v));
      const k = mete[0] ?? v; return { delta: [u[0] * k, u[1] * k], guide: mete.length ? [[a, b]] : [], punto: null };
    }
    const mossi = new Set(muri.map(s => s.id)), miei = muri.map(estremi).filter(([a, b]) => lungo(a, b) > 0.05), piu = q => [q[0] + dx, q[1] + dz];
    const fissi = (pianoDi(p, primo.id)?.stanze ?? []).flatMap(s => s.superfici).filter(s => s.tipo === 'muro' && !mossi.has(s.id)).map(estremi).filter(([a, b]) => lungo(a, b) > 0.05);
    // Prima un angolo su un angolo. Quelli già uniti in partenza non trattengono, altrimenti non ci si staccherebbe mai.
    let angolo = null;
    for (const q of miei.flat()) for (const n of fissi) for (const r of n) { const d = lungo(piu(q), r); if (d <= soglia && lungo(q, r) > 0.001 && d < (angolo?.d ?? Infinity)) angolo = { d, r, n, delta: [r[0] - q[0], r[1] - q[1]] }; }
    if (angolo) return { delta: angolo.delta, guide: [angolo.n], punto: angolo.r };
    // Poi le linee: un muro in fila con uno parallelo, o un suo estremo su uno che lo incontra. Al massimo due direzioni.
    const righe = [];
    for (const n of fissi) {
      const l = lungo(...n), u = [(n[1][0] - n[0][0]) / l, (n[1][1] - n[0][1]) / l], f = [-u[1], u[0]], scarto = q => (n[0][0] - q[0]) * f[0] + (n[0][1] - q[1]) * f[1], posto = q => (q[0] - n[0][0]) * u[0] + (q[1] - n[0][1]) * u[1];
      for (const m of miei) {
        const a = piu(m[0]), b = piu(m[1]), k = lungo(a, b), c = Math.abs((b[0] - a[0]) * u[0] + (b[1] - a[1]) * u[1]) / k, t = [posto(a), posto(b)];
        if (c > Math.cos(5 * Math.PI / 180)) { const d = (scarto(a) + scarto(b)) / 2; if (Math.abs(d) <= soglia && Math.min(Math.max(...t), l) - Math.max(Math.min(...t), 0) >= -1) righe.push({ d, f, n }); }
        else if (c < 0.87) for (const q of [a, b]) { const d = scarto(q); if (Math.abs(d) <= soglia && posto(q) >= -soglia && posto(q) <= l + soglia) righe.push({ d, f, n }); }
      }
    }
    righe.sort((a, b) => Math.abs(a.d) - Math.abs(b.d));
    const a = righe[0]; if (!a) return niente;
    const b = righe.find(r => Math.abs(r.f[0] * a.f[0] + r.f[1] * a.f[1]) < 0.5); if (!b) return { delta: [dx + a.d * a.f[0], dz + a.d * a.f[1]], guide: [a.n], punto: null };
    const det = a.f[0] * b.f[1] - a.f[1] * b.f[0]; return { delta: [dx + (a.d * b.f[1] - b.d * a.f[1]) / det, dz + (b.d * a.f[0] - a.d * b.f[0]) / det], guide: [a.n, b.n], punto: null };
  };
  // Stesse misure o stesso spostamento in alto per tutti: o riescono tutti o non cambia nulla (lo garantisce la cronologia).
  const gruppo = (p, ids, { larghezza, altezza, su = 0 }) => {
    const s = conGemelle(p, ids).map(id => L.trova(p, id)).filter(k => k && k.tipo !== 'pavimento'), di = new Set(s.map(k => k.id));
    if (!s.length) throw new Error('Il pavimento si corregge da solo: scegli muri, porte o finestre');
    if (larghezza !== undefined && s.some(k => k.tipo === 'muro')) throw new Error('La larghezza si può dare insieme solo a porte, finestre e aperture');
    const storti = altezza === undefined && larghezza === undefined ? [] : s.filter(k => !k.contorno.every(q => Math.abs(Math.abs(q.x) - k.larghezza / 2) < 0.001 && Math.abs(Math.abs(q.y) - k.altezza / 2) < 0.001));
    if (storti.length) throw new Error(storti.length === 1 ? 'Un elemento scelto ha un contorno irregolare: toglilo dalla selezione' : `${storti.length} elementi scelti hanno un contorno irregolare: toglili dalla selezione`);
    // Chi sta in un muro scelto si alza già con lui.
    const fatto = s.map(k => L.correggi(p, k.id, { larghezza, altezza, su: di.has(k.genitoreID) ? 0 : su })).some(Boolean); if (larghezza !== undefined) rientra(p, s); return fatto;
  };
  // Un'apertura allargata non esce dal suo muro: scorre quanto basta, o non ci sta.
  const rientra = (p, varchi) => {
    const passi = varchi.map(s => {
      const u = [s.trasformata[0], s.trasformata[2]]; let da = -Infinity, a = Infinity;
      for (const m of muriDi(p, s)) { const t = estremi(m).map(q => (q[0] - s.trasformata[12]) * u[0] + (q[1] - s.trasformata[14]) * u[1]).sort((x, y) => x - y); da = Math.max(da, t[0] + s.larghezza / 2); a = Math.min(a, t[1] - s.larghezza / 2); }
      if (da > a + 0.001) throw new Error('Un elemento scelto non sta nel suo muro con questa larghezza');
      return [s, u, Math.max(da, Math.min(a, 0))];
    });
    for (const [s, u, k] of passi) if (Math.abs(k) > 0.001) { s.trasformata[12] += u[0] * k; s.trasformata[14] += u[1] * k; s.provenienza = 'dichiarato'; }
  };
  // Il pannello di un solo elemento: ciò che è comune a due ambienti cambia in entrambi. Ai pezzi di un muro diviso a T si danno solo altezza e quota.
  const correggi = (p, id, v) => {
    const s = L.trova(p, id); if (!s) throw new Error('Superficie inesistente');
    const altri = conGemelle(p, [id]).filter(k => k !== id).map(k => { const t = L.trova(p, k), verso = Math.sign(s.trasformata[0] * t.trasformata[0] + s.trasformata[2] * t.trasformata[2]); return [k, uguali(s, t) ? { ...v, lungo: (v.lungo ?? 0) * verso } : { altezza: v.altezza, su: v.su }]; });
    return [[id, v], ...altri].map(([k, x]) => L.correggi(p, k, x)).some(Boolean);
  };
  // Una linea tracciata a mano quasi parallela o perpendicolare a un muro lo diventa del tutto.
  const raddrizza = (p, piano, a, b) => {
    const l = lungo(a, b), g = Math.atan2(b[1] - a[1], b[0] - a[0]), q = Math.PI / 2; let meglio = null;
    for (const s of piani(p).find(f => f.id === piano)?.stanze.flatMap(s => s.superfici) ?? []) if (s.tipo === 'muro') {
      const d = Math.atan2(s.trasformata[2], s.trasformata[0]) - g, r = d - Math.round(d / q) * q; if (Math.abs(r) < Math.PI / 30 && (!meglio || Math.abs(r) < Math.abs(meglio))) meglio = r;
    }
    return meglio == null ? b : [a[0] + Math.cos(g + meglio) * l, a[1] + Math.sin(g + meglio) * l];
  };
  const simili = (p, id, dove) => {
    const s = L.trova(p, id); if (!s) return []; const di = dove === 'stanza' ? [stanzaDi(p, id)] : pianoDi(p, id).stanze;
    return di.flatMap(r => r.superfici).filter(k => k.tipo === s.tipo).map(k => k.id);
  };

  const m = v => v.toFixed(2).replace('.', ',') + ' m', NOMI = { muro: 'Muro', porta: 'Porta', finestra: 'Finestra', apertura: 'Apertura', pavimento: 'Pavimento' };
  // Che cosa cambia passando da `prima` a `dopo`, in parole.
  const differenze = (prima, dopo) => {
    const r = [], vecchie = new Map(L.stanze(prima).map(s => [s.id, s])), k = v => v?.toFixed(3);
    if (prima.nome !== dopo.nome) r.push({ testo: `Rilievo: da "${prima.nome}" a "${dopo.nome}"` });
    for (const st of L.stanze(dopo)) {
      const v = vecchie.get(st.id); if (!v) { r.push({ testo: `${st.nome}: stanza nuova` }); continue; }
      if (v.nome !== st.nome) r.push({ testo: `Stanza: da "${v.nome}" a "${st.nome}"` });
      const sue = new Map(v.superfici.map(s => [s.id, s]));
      for (const s of st.superfici) {
        const o = sue.get(s.id), c = []; if (!o) continue;
        for (const [n, nome] of [['larghezza', 'larghezza'], ['altezza', s.tipo === 'pavimento' ? 'profondità' : 'altezza']]) {
          if (k(o[n]) !== k(s[n])) c.push(`${nome} da ${m(o[n])} a ${m(s[n])}`);
          else if (k(o.aMano?.[n]) !== k(s.aMano?.[n])) c.push(`${nome} ${m(s[n])}: ${s.aMano?.[n] ? 'confermata a mano' : 'tolta la misura a mano'}`);
        }
        const d = [12, 13, 14].map(i => s.trasformata[i] - o.trasformata[i]), piano = Math.hypot(d[0], d[2]), base = d[1] - (s.tipo === 'pavimento' ? 0 : (s.altezza - o.altezza) / 2);
        if (piano >= 0.005) c.push(`spostamento di ${Math.round(piano * 100)} cm`); if (Math.abs(base) >= 0.005) c.push(`${base > 0 ? 'alzamento' : 'abbassamento'} di ${Math.round(Math.abs(base) * 100)} cm`);
        if (c.length) r.push({ id: s.id, testo: `${NOMI[s.tipo]} di ${st.nome}: ${c.join(', ')}` });
      }
    }
    const note = new Map(prima.note.map(n => [n.id, n]));
    for (const n of dopo.note) { const o = note.get(n.id); if (!o) r.push({ testo: `Nota nuova: ${n.testo}` }); else if (o.testo !== n.testo) r.push({ testo: `Nota: da "${o.testo}" a "${n.testo}"` }); }
    for (const n of prima.note) if (!dopo.note.some(k => k.id === n.id)) r.push({ testo: `Nota che manca: ${n.testo}` });
    return r;
  };
  // Torna a una versione senza perdere le note scritte dopo. La revisione resta quella del file: serve all'app per accorgersi dei conflitti.
  const riprendi = (versione, oggi) => {
    const r = L.conNordDi(versione, oggi), ha = new Set(r.note.map(n => n.id));
    Object.assign(r, { id: oggi.id, versione: oggi.versione, revisione: oggi.revisione }); r.note.push(...structuredClone(oggi.note.filter(n => !ha.has(n.id)))); return r;
  };
  return { correggi, raddrizza, sposta, calamita, gruppo, simili, conGemelle, differenze, riprendi };
})(typeof module === 'undefined' ? Logica : require('./logica.js'));
if (typeof module !== 'undefined') module.exports = Editor;
