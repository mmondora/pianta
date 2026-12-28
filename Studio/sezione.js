// Sezione verticale del modello: logica pura, senza DOM. Riceve i pezzi di Solido.pezzi e restituisce disegni piani, in metri.
// Muri senza spessore e nessun soffitto: la scansione non li misura. Scale e oggetti restano schematici (gradini calcolati, scatole d'ingombro).
//
// La linea A->B vale come retta infinita. Con verso = 1 si guarda a sinistra di chi va da A a B sulla pianta (X a destra, Z in basso):
// per A->B lungo +X si guarda verso -Z. Con verso = -1 si guarda dall'altra parte, come scambiando A e B.
// Nel disegno s cresce verso destra di chi guarda e parte da zero nel capo di sinistra (A con verso 1, B con verso -1).
const Sezione = (() => {
  const PIANO = 1e-3, LINEA = 1e-4; // Un millimetro: sotto, un pezzo sta sul piano. Un decimo: sotto, due punti coincidono.
  const lungo = ([a, b]) => Math.hypot(b[0] - a[0], b[1] - a[1]);
  const fra = (a, b, t) => a.map((x, i) => x + (b[i] - x) * t);
  const giro = p => p.map((a, i) => [a, p[(i + 1) % p.length]]);
  const minimo = v => v.reduce((a, b) => Math.min(a, b), Infinity), massimo = v => v.reduce((a, b) => Math.max(a, b), -Infinity);
  const metri = n => n.toFixed(2).replace('.', ',') + ' m';
  const areaSegnata = p => giro(p).reduce((t, [a, b]) => t + a[0] * b[1] - b[0] * a[1], 0) / 2;

  // Due segmenti allineati che si toccano diventano uno.
  const unione = (a, b) => {
    if (lungo(a) < lungo(b)) [a, b] = [b, a];
    const l = lungo(a), u = [(a[1][0] - a[0][0]) / l, (a[1][1] - a[0][1]) / l], t = p => (p[0] - a[0][0]) * u[0] + (p[1] - a[0][1]) * u[1];
    if (b.some(p => Math.abs((p[1] - a[0][1]) * u[0] - (p[0] - a[0][0]) * u[1]) > LINEA)) return null;
    const c = [...b].sort((p, q) => t(p) - t(q)); if (t(c[0]) > l + LINEA || t(c[1]) < -LINEA) return null;
    return [t(c[0]) < 0 ? c[0] : a[0], t(c[1]) > l ? c[1] : a[1]];
  };
  const fondi = segmenti => {
    const r = [];
    for (let n of segmenti) {
      if (lungo(n) < 1e-6) continue;
      for (let i = 0; i < r.length; i++) { const u = unione(r[i], n); if (u) { r.splice(i, 1); n = u; i = -1; } }
      r.push(n);
    }
    return r.filter(q => lungo(q) > PIANO);
  };

  // Poligono convesso dalla parte in cui f non è negativa.
  const ritaglia = (p, f) => giro(p).flatMap(([a, b]) => { const u = f(a), w = f(b); return [...(u >= 0 ? [a] : []), ...(u * w < 0 ? [fra(a, b, u / (u - w))] : [])]; });
  // Parte di un segmento in cui tutte le funzioni, lineari, sono positive.
  const tratto = ([a, b], funzioni) => {
    let da = 0, fino = 1;
    for (const f of funzioni) { const u = f(a), w = f(b); if (u <= 0 && w <= 0) return null; if (u < 0) da = Math.max(da, u / (u - w)); else if (w < 0) fino = Math.min(fino, u / (u - w)); }
    return fino > da ? [da, fino] : null;
  };
  // Distanza con segno dai lati di un poligono convesso, positiva all'interno.
  const lati = p => { const g = Math.sign(areaSegnata(p)); return giro(p).filter(l => lungo(l) > 1e-9).map(([a, b]) => { const l = lungo([a, b]); return q => g * ((b[0] - a[0]) * (q[1] - a[1]) - (b[1] - a[1]) * (q[0] - a[0])) / l; }); };
  // Profondità di una faccia piana in un punto del disegno.
  const fondo = p => {
    const n = [0, 0, 0]; for (const [a, b] of giro(p)) for (let i = 0; i < 3; i++) { const j = (i + 1) % 3, k = (i + 2) % 3; n[i] += (a[j] - b[j]) * (a[k] + b[k]); }
    return q => p[0][2] - (n[0] * (q[0] - p[0][0]) + n[1] * (q[1] - p[0][1])) / n[2];
  };
  const scatola = p => [minimo(p.map(q => q[0])), massimo(p.map(q => q[0])), minimo(p.map(q => q[1])), massimo(p.map(q => q[1]))];
  const separate = (a, b) => a[0] >= b[1] || b[0] >= a[1] || a[2] >= b[3] || b[2] >= a[3];
  // Una faccia vista di taglio è una linea: non si disegna.
  const piena = p => { if (p.length < 3) return false; const [a, b, c, d] = scatola(p); return Math.abs(areaSegnata(p)) > LINEA * Math.hypot(b - a, d - c); };

  // I triangoli arrivano a coppie da un quadrilatero: rimessi insieme non mostrano la diagonale.
  const quadrilateri = t => {
    const uguali = (a, b) => a.every((x, i) => Math.abs(x - b[i]) < 1e-9), r = [];
    for (let i = 0; i < t.length; i++) { const a = t[i], b = t[i + 1]; if (b && uguali(a[0], b[0]) && uguali(a[2], b[1])) { r.push([...a, b[2]]); i++; } else r.push(a); }
    return r;
  };
  // Le linee di un pezzo senza le parti coperte dalle sue stesse facce più vicine.
  const scoperte = (linee, facce) => {
    const f = facce.map(k => { const z = fondo(k.p); return { b: k.b, f: [...lati(k.p).map(l => q => l(q) - LINEA), q => q[2] - z(q) - PIANO] }; });
    return linee.flatMap(l => {
      let r = [[0, 1]]; const b = scatola(l);
      for (const k of f) { if (b[0] > k.b[1] || b[1] < k.b[0] || b[2] > k.b[3] || b[3] < k.b[2]) continue; const t = tratto(l, k.f); if (t) r = r.flatMap(([x, y]) => [[x, Math.min(y, t[0])], [Math.max(x, t[1]), y]].filter(q => q[1] - q[0] > 1e-9)); }
      return r.map(([x, y]) => [fra(...l, x), fra(...l, y)]);
    });
  };

  // Dal più lontano al più vicino. La sola distanza sbaglia con muri obliqui o lunghi: dove due pezzi si coprono decide chi sta davanti in quel punto.
  const pittore = v => {
    v.sort((a, b) => b.distanza - a.distanza);
    const dopo = v.map(() => []), prima = v.map(() => 0);
    for (let i = 0; i < v.length; i++) for (let j = i + 1; j < v.length; j++) {
      if (separate(v[i].b, v[j].b)) continue; let d = 0;
      for (const f of v[i].f) if (!separate(f.b, v[j].b)) for (const g of v[j].f) {
        if (separate(f.b, g.b)) continue;
        let c = f.p; for (const l of g.lati ??= lati(g.p)) { c = ritaglia(c, l); if (c.length < 3) break; }
        const area = c.length < 3 ? 0 : Math.abs(areaSegnata(c)); if (area < 1e-6) continue;
        const m = [0, 1].map(k => c.reduce((t, q) => t + q[k], 0) / c.length); d += area * ((f.fondo ??= fondo(f.p))(m) - (g.fondo ??= fondo(g.p))(m));
      }
      if (d > 1e-6) { dopo[i].push(j); prima[j]++; } else if (d < -1e-6) { dopo[j].push(i); prima[i]++; }
    }
    const r = [], restano = v.map((_, i) => i);
    while (restano.length) { // Se tre pezzi si coprono in cerchio, si riparte dal più lontano.
      const k = Math.max(0, restano.findIndex(i => prima[i] <= 0)), [i] = restano.splice(k, 1); r.push(v[i]); for (const j of dopo[i]) prima[j]--;
    }
    return r;
  };

  const incrocio = t => {
    const r = t.filter(q => q[2] === 0); if (r.length === 3) return [];
    for (const [a, b] of giro(t)) if (a[2] * b[2] < 0) r.push(fra(a, b, a[2] / (a[2] - b[2])));
    return r.length === 2 ? [r.map(q => [q[0], q[1]])] : [];
  };

  // Tratti di pavimento contigui, stanza per stanza. Un gradino separa i tratti; y è la quota media lungo il taglio.
  const tratti = tagliati => {
    const per = new Map(); for (const k of tagliati) if (k.tipo === 'pavimento') per.set(k.stanzaID, [...(per.get(k.stanzaID) ?? []), k]);
    return [...per.values()].flatMap(ks => {
      const r = [];
      for (const [a, b] of ks.flatMap(k => k.segmenti).map(q => [...q].sort((a, b) => a[0] - b[0])).sort((a, b) => a[0][0] - b[0][0])) {
        const u = r.at(-1), l = b[0] - a[0], y = (a[1] + b[1]) / 2;
        if (u && a[0] <= u.a + 0.01 && Math.abs(a[1] - u.fine) <= 0.02) { u.peso += l; u.somma += l * y; if (b[0] > u.a) { u.a = b[0]; u.fine = b[1]; } }
        else r.push({ da: a[0], a: b[0], fine: b[1], peso: l, somma: l * y });
      }
      return r.filter(t => t.peso > PIANO).map(t => ({ id: ks[0].stanzaID, nome: ks[0].stanza, piano: ks[0].piano, pianoID: ks[0].pianoID, da: t.da, a: t.a, y: t.somma / t.peso }));
    });
  };
  // Zero è il pavimento più basso fra quelli tagliati.
  const quoteDi = stanze => {
    const r = []; for (const t of [...stanze].sort((a, b) => a.y - b.y)) { const u = r.at(-1), l = t.a - t.da; if (u && t.y - u.primo <= 0.02) { u.peso += l; u.somma += l * t.y; } else r.push({ primo: t.y, peso: l, somma: l * t.y }); }
    const y = r.map(g => g.somma / g.peso); return y.map((q, i) => ({ y: q, testo: (i ? '+' : '') + metri(q - y[0]) }));
  };

  // Un'altezza per stanza: il muro tagliato più alto, o uno misurato a mano se è alto altrettanto entro 5 cm.
  const altezzeDi = (muri, stanze) => {
    const per = new Map();
    for (const { k, segmenti, contorno } of muri) {
      // L'intero muro sul piano di taglio, anche dove c'è un vuoto: la base può essere quella di una porta.
      const q = giro(contorno).flatMap(([a, b]) => a[2] === 0 ? [a] : a[2] * b[2] < 0 ? [fra(a, b, a[2] / (a[2] - b[2]))] : []); if (q.length < 2) continue;
      const base = minimo(q.map(p => p[1])), cima = segmenti.flat().reduce((a, b) => b[1] > a[1] ? b : a); if (cima[1] < massimo(q.map(p => p[1])) - 0.01) continue;
      const lontano = t => Math.max(t.da - cima[0], cima[0] - t.a, 0), sotto = stanze.filter(t => t.id === k.stanzaID).sort((a, b) => lontano(a) - lontano(b))[0];
      // La misura è quella del muro. Se la sua base è staccata dal pavimento conta il pavimento, e il valore è ricavato: nessuno l'ha misurato.
      const da = !sotto || Math.abs(base - sotto.y) <= 0.1 ? base : sotto.y, h = cima[1] - da, s = k.sorgente; if (h < 0.01) continue;
      const fonte = da !== base ? 'non misurata' : s.aMano?.altezza && Math.abs(h - s.altezza) <= 0.01 ? 'a mano' : s.scansione?.altezza ? 'scansione' : 'non misurata';
      per.set(k.stanzaID, [...(per.get(k.stanzaID) ?? []), { s: cima[0], da, a: cima[1], testo: metri(h), fonte }]);
    }
    return [...per.values()].map(m => { const alto = massimo(m.map(x => x.a - x.da)); return m.filter(x => x.a - x.da > alto - 0.05).sort((a, b) => (b.fonte === 'a mano') - (a.fonte === 'a mano') || (b.a - b.da) - (a.a - a.da) || a.s - b.s)[0]; });
  };

  // `p` resta per uniformità con Solido.glb e Solido.obj: tutto ciò che serve è nei pezzi.
  const taglia = (p, v, A, B, { verso = 1, profondita = Infinity } = {}) => {
    const r = { tagliati: [], vista: [], stanze: [], quote: [], altezze: [], limiti: null }, fine = profondita ?? Infinity;
    const L = Math.hypot(B[0] - A[0], B[1] - A[1]); if (!(L > 1e-6 && L < Infinity)) return r;
    if (verso < 0) [A, B] = [B, A];
    const u = [(B[0] - A[0]) / L, (B[1] - A[1]) / L];
    // Lungo la linea, quota, distanza oltre il piano nella direzione in cui si guarda.
    const porta = ([x, y, z]) => { const a = x - A[0], b = z - A[1], d = a * u[1] - b * u[0]; return [a * u[0] + b * u[1], y, Math.abs(d) < 1e-6 ? 0 : d]; };
    const vista = [], muri = [];
    for (const k of v) {
      let t = k.triangoli.map(q => q.map(porta)), linee = k.linee.map(l => l.map(porta)); const tutti = t.flat(); if (!tutti.length || !tutti.flat().every(Number.isFinite)) continue;
      const vicino = minimo(tutti.map(q => q[2])), lontano = massimo(tutti.map(q => q[2])), sulPiano = vicino >= -PIANO && lontano <= PIANO;
      if (!sulPiano && lontano <= PIANO) continue; // Alle spalle di chi guarda.
      if (sulPiano) { const posa = q => [q[0], q[1], 0]; t = t.map(q => q.map(posa)); linee = linee.map(l => l.map(posa)); }
      // Tagliato vuol dire attraversato: chi tocca soltanto il piano, o ci sta sopra, si vede oltre.
      else if (vicino < -PIANO) {
        const segmenti = fondi(t.flatMap(incrocio));
        if (segmenti.length) {
          r.tagliati.push({ id: k.id, tipo: k.tipo, ruolo: k.ruolo, stanza: k.stanza, stanzaID: k.stanzaID ?? null, piano: k.piano, pianoID: k.pianoID, segmenti });
          if (k.tipo === 'muro') { const s = k.sorgente, m = s.trasformata, w = s.larghezza / 2, h = s.altezza / 2, c = s.contorno?.length >= 3 ? s.contorno.map(q => [q.x, q.y]) : [[-w, -h], [w, -h], [w, h], [-w, h]];
            muri.push({ k, segmenti, contorno: c.map(([x, y]) => porta([0, 1, 2].map(i => m[i] * x + m[4 + i] * y + m[12 + i]))) }); }
        }
      }
      if (vicino > fine) continue;
      const f = quadrilateri(t).map(q => ritaglia(ritaglia(q, a => a[2]), a => fine - a[2])).filter(piena).map(q => ({ p: q, b: scatola(q), d: q.reduce((x, a) => x + a[2], 0) / q.length })).sort((a, b) => b.d - a.d);
      if (!f.length) continue;
      let l = linee.flatMap(x => { if (x.every(q => q[2] === 0)) return [x]; const e = tratto(x, [q => q[2], q => fine - q[2]]); return e ? [[fra(...x, e[0]), fra(...x, e[1])]] : []; });
      if (k.tipo === 'oggetto' || k.tipo === 'scala') l = scoperte(l, f); // Gli altri sono piani: non si coprono da soli.
      vista.push({ k, f, b: scatola(f.flatMap(x => x.p)), distanza: Math.max(0, minimo(f.flatMap(x => x.p.map(q => q[2])))), linee: fondi(l.map(x => x.map(q => [q[0], q[1]]))) });
    }
    r.vista = pittore(vista).map(({ k, f, distanza, linee }) => ({ id: k.id, tipo: k.tipo, ruolo: k.ruolo, distanza, facce: f.map(x => x.p.map(q => [q[0], q[1]])), linee }));
    r.stanze = tratti(r.tagliati); r.quote = quoteDi(r.stanze); r.altezze = altezzeDi(muri, r.stanze);
    const punti = [...r.tagliati.flatMap(k => k.segmenti.flat()), ...r.vista.flatMap(k => k.facce.flat())];
    if (punti.length) { const [s0, s1, y0, y1] = scatola(punti); r.limiti = { s0, s1, y0, y1 }; }
    return r;
  };

  // La linea proposta: nel pavimento più grande, lungo i muri prevalenti (o di traverso), a 15 cm almeno dai muri paralleli.
  const predefinita = (p, v, traverso = false) => {
    if (!v.length) return null;
    const area = k => k.triangoli.reduce((t, [a, b, c]) => t + Math.abs((b[0] - a[0]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[0] - a[0])) / 2, 0);
    const pavimento = v.filter(k => k.tipo === 'pavimento').map(k => [k, area(k)]).sort((a, b) => b[1] - a[1])[0]?.[0];
    const muri = v.filter(k => k.tipo === 'muro').map(k => { const m = k.sorgente.trasformata; return { k, l: k.sorgente.larghezza * Math.hypot(m[0], m[2]), a: Math.atan2(m[2], m[0]) }; });
    // Differenza fra due direzioni, che valgono uguali se opposte.
    const scarto = (a, b) => { const d = (a - b) % Math.PI; return d > Math.PI / 2 ? d - Math.PI : d < -Math.PI / 2 ? d + Math.PI : d; }, STRETTO = Math.PI / 36;
    let angolo = pavimento ? Math.atan2(pavimento.sorgente.trasformata[2], pavimento.sorgente.trasformata[0]) : 0, meglio = 0;
    for (const m of muri) { const simili = muri.filter(n => Math.abs(scarto(n.a, m.a)) < STRETTO), l = simili.reduce((t, n) => t + n.l, 0); if (l > meglio + 1e-6) { meglio = l; angolo = m.a + simili.reduce((t, n) => t + n.l * scarto(n.a, m.a), 0) / l; } }
    if (traverso) angolo += Math.PI / 2;
    let u = [Math.cos(angolo), Math.sin(angolo)]; if (u[0] < -1e-9 || Math.abs(u[0]) <= 1e-9 && u[1] < 0) u = u.map(x => -x);
    const n = [-u[1], u[0]], su = (d, q) => q[0] * d[0] + q[2] * d[1], estremi = (d, k) => { const x = k.flatMap(j => j.triangoli.flat()).map(q => su(d, q)); return [minimo(x), massimo(x)]; };
    const [da, a] = estremi(u, v), [basso, alto] = estremi(n, pavimento ? [pavimento] : v), paralleli = muri.filter(m => Math.abs(scarto(m.a, angolo)) < 2 * STRETTO).map(m => estremi(n, [m.k]));
    const spazio = c => paralleli.reduce((t, [x, y]) => Math.min(t, Math.max(x - c, c - y, 0)), Infinity), centro = (basso + alto) / 2;
    let c = centro;
    for (let i = 1; spazio(c) < 0.15 && centro + i * 0.05 < alto; i++) for (const q of [centro + i * 0.05, centro - i * 0.05]) if (spazio(q) > spazio(c)) c = q;
    const punto = t => [u[0] * t + n[0] * c, u[1] * t + n[1] * c];
    return a - da > 1e-6 ? { A: punto(da), B: punto(a) } : null;
  };
  return { taglia, predefinita };
})();
if (typeof module !== 'undefined') module.exports = Sezione;
