// Dalla pianta al modello 3D: logica pura, senza DOM. I muri sono superfici senza spessore: ciò che non è misurato non si inventa.
const Solido = (() => {
  const applica = (m, x, y, z) => [m[0] * x + m[4] * y + m[8] * z + m[12], m[1] * x + m[5] * y + m[9] * z + m[13], m[2] * x + m[6] * y + m[10] * z + m[14]];
  const inversa = (m, [x, y, z]) => { const d = [x - m[12], y - m[13], z - m[14]]; return [0, 4, 8].map(i => m[i] * d[0] + m[i + 1] * d[1] + m[i + 2] * d[2]); };
  const bordo = s => { const w = s.larghezza / 2, h = s.altezza / 2; return s.contorno?.length >= 3 ? s.contorno.map(p => [p.x, p.y]) : [[-w, -h], [w, -h], [w, h], [-w, h]]; };

  // Un poligono meno dei rettangoli, in trapezi: strisce verticali fra tutti gli angoli e gli incroci.
  const trapezi = (p, buchi) => {
    const lati = p.map((a, i) => [a, p[(i + 1) % p.length]]).filter(([a, b]) => Math.abs(a[0] - b[0]) > 1e-9);
    const y = ([a, b], x) => a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]);
    const xs = [...p.map(a => a[0]), ...buchi.flatMap(b => [b.x0, b.x1])];
    for (const [a, b] of lati) for (const h of buchi.flatMap(b => [b.y0, b.y1])) if ((a[1] - h) * (b[1] - h) < 0) xs.push(a[0] + (b[0] - a[0]) * (h - a[1]) / (b[1] - a[1]));
    const da = Math.min(...p.map(a => a[0])), fino = Math.max(...p.map(a => a[0]));
    const tagli = [...new Set(xs.filter(x => x >= da && x <= fino))].sort((a, b) => a - b), r = [];
    for (let i = 0; i + 1 < tagli.length; i++) {
      const u = tagli[i], v = tagli[i + 1], m = (u + v) / 2; if (v - u < 1e-6) continue;
      const qui = lati.filter(([a, b]) => (a[0] - m) * (b[0] - m) < 0).sort((a, b) => y(a, m) - y(b, m));
      for (let k = 0; k + 1 < qui.length; k += 2) {
        // Dal basso verso l'alto, saltando i buchi che attraversano la striscia.
        let sotto = [y(qui[k], u), y(qui[k], v)]; const tetto = [y(qui[k + 1], u), y(qui[k + 1], v)], media = c => (c[0] + c[1]) / 2;
        for (const b of buchi.filter(b => b.x0 < m && b.x1 > m).sort((a, b) => a.y0 - b.y0)) {
          if (b.y1 <= media(sotto) || b.y0 >= media(tetto)) continue;
          if (b.y0 > media(sotto) + 1e-6) r.push([[u, sotto[0]], [v, sotto[1]], [v, b.y0], [u, b.y0]]);
          sotto = [b.y1, b.y1];
        }
        if (media(tetto) > media(sotto) + 1e-6) r.push([[u, sotto[0]], [v, sotto[1]], [v, tetto[1]], [u, tetto[0]]]);
      }
    }
    return r;
  };
  const triangoli = q => [[q[0], q[1], q[2]], [q[0], q[2], q[3]]].filter(([a, b, c]) => { const u = b.map((v, i) => v - a[i]), w = c.map((v, i) => v - a[i]); return Math.hypot(u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0]) > 1e-9; });
  const giro = p => p.map((a, i) => [a, p[(i + 1) % p.length]]);

  const dentro = (p, x, z) => { let r = false; for (const [a, b] of giro(p)) if ((a[2] > z) !== (b[2] > z) && x < (b[0] - a[0]) * (z - a[2]) / (b[2] - a[2]) + a[0]) r = !r; return r; };
  // Da che parte di un muro sta la sua stanza. Null se non si sa.
  const interno = (s, pavimenti) => {
    if (s.tipo === 'pavimento') return null; const t = s.trasformata, lati = [1, -1].filter(l => { const [x, , z] = applica(t, 0, 0, l * 0.3); return pavimenti.some(p => dentro(p, x, z)); });
    return lati.length === 1 ? [t[8] * lati[0], t[9] * lati[0], t[10] * lati[0]] : null;
  };

  const buchi = (muro, aperture) => aperture.flatMap(a => {
    const q = bordo(a).map(([x, y]) => inversa(muro.trasformata, applica(a.trasformata, x, y, 0)));
    // Appartiene a questo muro se lo dice la scansione o, se non dice nulla, se gli sta addosso.
    if (a.genitoreID ? a.genitoreID !== muro.id : q.some(p => Math.abs(p[2]) > 0.2)) return [];
    const x = q.map(p => p[0]), y = q.map(p => p[1]); return [{ x0: Math.min(...x), x1: Math.max(...x), y0: Math.min(...y), y1: Math.max(...y) }];
  });

  const scatola = (t, d) => {
    const v = [0, 1, 2, 3, 4, 5, 6, 7].map(i => applica(t, d.x * ((i & 1) - 0.5), d.y * ((i >> 1 & 1) - 0.5), d.z * ((i >> 2 & 1) - 0.5)));
    const f = [[0, 1, 3, 2], [4, 5, 7, 6], [0, 1, 5, 4], [2, 3, 7, 6], [0, 2, 6, 4], [1, 3, 7, 5]].map(q => q.map(i => v[i]));
    return { triangoli: f.flatMap(triangoli), linee: [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]].map(e => e.map(i => v[i])) };
  };

  // Gradini fra i due capi segnati: schematici, solo se si conoscono posizione e dislivello.
  const gradini = s => {
    const a = s.partenza, b = s.arrivo; if (!a || !b) return null;
    const medio = c => [(c.a.x + c.b.x) / 2, (c.a.z + c.b.z) / 2], y0 = (a.a.y + a.b.y) / 2, h = (b.a.y + b.b.y) / 2 - y0;
    const p = [medio(a), ...a.giri.map(q => [q.x, q.z]), ...b.giri.map(q => [q.x, q.z]).reverse(), medio(b)];
    const l = p.slice(1).map((q, i) => Math.hypot(q[0] - p[i][0], q[1] - p[i][1])), tot = l.reduce((x, y) => x + y, 0);
    if (!(h > 0.3) || !(tot > 0.2)) return null;
    const w = Math.min(Math.hypot(a.b.x - a.a.x, a.b.z - a.a.z), Math.hypot(b.b.x - b.a.x, b.b.z - b.a.z)) / 2, n = Math.min(60, s.gradini || Math.max(2, Math.round(h / 0.17))), r = { triangoli: [], linee: [] };
    const punto = t => { let i = 0; while (i < l.length - 1 && t > l[i]) t -= l[i++]; const d = l[i] || 1, u = [(p[i + 1][0] - p[i][0]) / d, (p[i + 1][1] - p[i][1]) / d]; return { c: [p[i][0] + u[0] * t, p[i][1] + u[1] * t], u }; };
    for (let k = 0; k < n; k++) {
      const da = punto(tot * k / n), a = punto(tot * (k + 1) / n), m = punto(tot * (k + 0.5) / n).u, y = y0 + h * (k + 1) / n, sotto = y0 + h * k / n;
      const v = (c, lato, q) => [c[0] - m[1] * w * lato, q, c[1] + m[0] * w * lato];
      for (const f of [[v(da.c, 1, y), v(da.c, -1, y), v(a.c, -1, y), v(a.c, 1, y)], [v(da.c, 1, sotto), v(da.c, -1, sotto), v(da.c, -1, y), v(da.c, 1, y)]]) { r.triangoli.push(...triangoli(f)); r.linee.push(...giro(f)); }
    }
    return r;
  };

  // I pezzi del modello, ciascuno con il suo identificatore. `piani`: identificatori da comprendere.
  const pezzi = (p, piani, { oggetti = true } = {}) => {
    const r = [];
    for (const f of p.edifici.flatMap(e => e.piani)) if (!piani || piani.includes(f.id)) for (const st of f.stanze) {
      const aperture = st.superfici.filter(s => ['porta', 'finestra', 'apertura'].includes(s.tipo));
      const pavimenti = st.superfici.filter(s => s.tipo === 'pavimento').map(s => bordo(s).map(([x, y]) => applica(s.trasformata, x, y, 0)));
      for (const s of st.superfici) {
        if (s.tipo === 'apertura') continue; // È un vuoto: si vede perché manca il muro.
        const b = s.tipo === 'muro' ? buchi(s, aperture) : [], su = ([x, y]) => applica(s.trasformata, x, y, 0);
        const linee = giro(bordo(s)).map(l => l.map(su));
        for (const h of b) linee.push(...giro([[h.x0, h.y0], [h.x1, h.y0], [h.x1, h.y1], [h.x0, h.y1]]).map(l => l.map(su)));
        const t = trapezi(bordo(s), b).flatMap(q => triangoli(q.map(su)));
        if (t.length) r.push({ id: s.id, tipo: s.tipo, ruolo: s.ruolo, nome: s.tipo, stanza: st.nome, stanzaID: st.id, piano: f.nome, pianoID: f.id, sorgente: s, interno: interno(s, pavimenti), triangoli: t, linee });
      }
      if (oggetti) for (const o of st.oggetti) r.push({ id: o.id, tipo: 'oggetto', nome: o.categoria, stanza: st.nome, stanzaID: st.id, piano: f.nome, pianoID: f.id, sorgente: o, ...scatola(o.trasformata, o.dimensioni) });
    }
    for (const s of p.scale ?? []) if (!piani || piani.includes(s.bassoID)) { const g = gradini(s); if (g) r.push({ id: s.id, tipo: 'scala', nome: 'scala schematica', stanza: '', piano: 'Scale', pianoID: null, sorgente: s, ...g }); }
    return r;
  };

  const COLORI = { pavimento: [0.78, 0.76, 0.72, 1], muro: [0.93, 0.93, 0.91, 1], porta: [0.78, 0.48, 0.12, 0.75], finestra: [0.18, 0.56, 0.82, 0.35], oggetto: [0.62, 0.68, 0.66, 1], scala: [0.54, 0.29, 0.74, 1] };
  const limiti = v => { const r = [[Infinity, Infinity, Infinity], [-Infinity, -Infinity, -Infinity]]; for (const p of v) for (let i = 0; i < 3; i++) { r[0][i] = Math.min(r[0][i], p[i]); r[1][i] = Math.max(r[1][i], p[i]); } return r; };

  // glTF binario: metri, Y in alto. Un nodo per piano, stanza e pezzo; nei dati aggiuntivi misure e provenienza.
  const glb = (p, v) => {
    const tipi = Object.keys(COLORI), nodi = [], reti = [], accessi = [], viste = [], dati = []; let n = 0;
    const cima = [], indice = new Map();
    const nodo = (chiave, nome, padre) => { if (!indice.has(chiave)) { indice.set(chiave, nodi.push({ name: nome, children: [] }) - 1); (padre == null ? cima : nodi[padre].children).push(indice.get(chiave)); } return indice.get(chiave); };
    for (const k of v) {
      const f = new Float32Array(k.triangoli.flat(2)), punti = Array.from({ length: f.length / 3 }, (_, i) => [f[i * 3], f[i * 3 + 1], f[i * 3 + 2]]), [min, max] = limiti(punti), s = k.sorgente;
      viste.push({ buffer: 0, byteOffset: n, byteLength: f.byteLength, target: 34962 }); dati.push(f); n += f.byteLength;
      accessi.push({ bufferView: viste.length - 1, componentType: 5126, count: punti.length, type: 'VEC3', min, max });
      reti.push({ name: k.nome, primitives: [{ attributes: { POSITION: accessi.length - 1 }, material: tipi.indexOf(k.tipo) }] });
      const piano = nodo(k.pianoID ?? 'scale', k.piano), padre = k.stanzaID ? nodo(k.stanzaID, k.stanza, piano) : piano;
      const extras = Object.fromEntries(Object.entries({ id: k.id, tipo: k.tipo, ruolo: k.ruolo, provenienza: s.provenienza, affidabilita: s.affidabilita, larghezza: s.larghezza, altezza: s.altezza, misuraAMano: s.aMano ? true : undefined, schematica: k.tipo === 'scala' ? true : undefined }).filter(([, x]) => x !== undefined));
      nodi[padre].children.push(nodi.push({ name: k.nome, mesh: reti.length - 1, extras }) - 1);
    }
    if (!v.length) throw new Error('Non c\'è nulla da esportare');
    const g = { asset: { version: '2.0', generator: 'Pianta', extras: { unita: 'metri', avviso: (p.dimostrativa ? 'Dati dimostrativi, non misurati. ' : '') + 'Muri senza spessore. Rilievo indicativo, non catastale.' } }, scene: 0, scenes: [{ name: p.nome, nodes: cima }], nodes: nodi,
      meshes: reti, accessors: accessi, bufferViews: viste, buffers: [{ byteLength: n }],
      materials: tipi.map(t => ({ name: t, doubleSided: true, pbrMetallicRoughness: { baseColorFactor: COLORI[t], metallicFactor: 0, roughnessFactor: 0.9 }, ...(COLORI[t][3] < 1 ? { alphaMode: 'BLEND' } : {}) })) };
    let j = new TextEncoder().encode(JSON.stringify(g)); if (j.length % 4) { const q = new Uint8Array(Math.ceil(j.length / 4) * 4).fill(32); q.set(j); j = q; }
    const file = new ArrayBuffer(12 + 8 + j.length + 8 + n), w = new DataView(file), b = new Uint8Array(file);
    [0x46546C67, 2, file.byteLength, j.length, 0x4E4F534A].forEach((x, i) => w.setUint32(i * 4, x, true)); b.set(j, 20);
    let o = 20 + j.length; w.setUint32(o, n, true); w.setUint32(o + 4, 0x004E4942, true); o += 8;
    for (const f of dati) { b.set(new Uint8Array(f.buffer), o); o += f.byteLength; }
    return file;
  };

  const obj = (p, v) => {
    if (!v.length) throw new Error('Non c\'è nulla da esportare');
    // Un nome non può andare a capo: diventerebbe un comando.
    const pulito = s => String(s).replace(/[\s\p{C}#]+/gu, '_') || '_', r = [`# Pianta - ${pulito(p.nome)}${p.dimostrativa ? ' - DATI DIMOSTRATIVI' : ''}`, '# Metri, Y in alto. Muri senza spessore. Rilievo indicativo, non catastale.']; let n = 1;
    v.forEach((k, i) => {
      r.push(`o ${pulito([k.piano, k.stanza, k.nome, i + 1].filter(Boolean).join('_'))}`);
      for (const t of k.triangoli) for (const q of t) r.push('v ' + q.map(c => +c.toFixed(5)).join(' '));
      for (const _ of k.triangoli) { r.push(`f ${n} ${n + 1} ${n + 2}`); n += 3; }
    });
    return r.join('\n') + '\n';
  };

  // Il primo pezzo colpito da un raggio, sotto l'altezza di taglio. Con `aperto` i muri visti da fuori non contano.
  const colpito = (v, o, d, taglio = Infinity, aperto = false) => {
    let r = null, vicino = Infinity;
    const x = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]], s = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2], m = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
    for (const k of v) if (!aperto || !k.interno || s(k.interno, d) <= 0) for (const [a, b, c] of k.triangoli) {
      const e = m(b, a), f = m(c, a), h = x(d, f), q = s(e, h); if (Math.abs(q) < 1e-12) continue;
      const w = m(o, a), u = s(w, h) / q, z = x(w, e), t = s(d, z) / q; if (u < 0 || t < 0 || u + t > 1) continue;
      const l = s(f, z) / q; if (l > 0.01 && l < vicino && o[1] + d[1] * l <= taglio) { vicino = l; r = k; }
    }
    return r;
  };
  return { pezzi, trapezi, glb, obj, colpito, limiti, COLORI };
})();
if (typeof module !== 'undefined') module.exports = Solido;
