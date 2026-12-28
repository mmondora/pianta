// Logica pura dello Studio: nessun accesso al DOM, provata con `node --test Studio/`.
const Logica = (() => {
  const INIZIO = '<script id="pianta-dati" type="application/json">', VERSIONI = '<script id="pianta-versioni" type="application/json">', FINE = '</scr' + 'ipt>';
  const applica = (m, [x, y, z]) => [0, 1, 2].map(i => m[i] * x + m[4 + i] * y + m[8 + i] * z + m[12 + i]);
  const stanze = p => p.edifici.flatMap(e => e.piani.flatMap(f => f.stanze));
  const contorno = s => {
    const w = s.larghezza / 2, h = s.altezza / 2;
    const l = s.contorno.length >= 3 ? s.contorno.map(p => [p.x, p.y, p.z]) : [[-w, -h, 0], [w, -h, 0], [w, h, 0], [-w, h, 0]];
    return l.map(p => applica(s.trasformata, p));
  };
  const base = s => [-1, 1].map(v => applica(s.trasformata, [v * s.larghezza / 2, -s.altezza / 2, 0]));
  const area = p => Math.abs(p.reduce((t, a, i) => { const b = p[(i + 1) % p.length]; return t + a[0] * b[2] - b[0] * a[2]; }, 0)) / 2;
  const areaPavimento = st => {
    const p = st.superfici.filter(s => s.tipo === 'pavimento');
    return p.length ? p.reduce((t, s) => t + area(contorno(s)), 0) : null;
  };
  const trova = (p, id) => stanze(p).flatMap(s => s.superfici).find(s => s.id === id);
  // Sposta lungo il muro (asse X locale) e in altezza. La base resta ferma quando cambia l'altezza.
  // Porte e finestre seguono il muro che le contiene. Restituisce false se non cambia nulla.
  const correggi = (p, id, { larghezza, altezza, lungo = 0, su = 0 }) => {
    const s = trova(p, id);
    if (!s) throw new Error('Superficie inesistente');
    if (!Number.isFinite(lungo) || !Number.isFinite(su)) throw new Error('Spostamento non valido');
    const mano = { ...s.aMano };
    // undefined: invariata. null: toglie la misura a mano e torna alla scansione, se è nota.
    const nuova = (nome, v) => {
      if (v === undefined || v === mano[nome]) return s[nome];
      if (v === null) { if (!(nome in mano)) return s[nome]; if (!s.scansione?.[nome]) throw new Error('La scansione non è nota: scrivi una misura'); delete mano[nome]; return s.scansione[nome]; }
      if (!(v > 0 && v < 1000)) throw new Error('Misura non valida');
      return mano[nome] = v;
    };
    const w = nuova('larghezza', larghezza), h = nuova('altezza', altezza);
    if (JSON.stringify(mano) === JSON.stringify(s.aMano ?? {}) && !lungo && !su) return false;
    if (w !== s.larghezza || h !== s.altezza) {
      if (!s.contorno.every(q => Math.abs(Math.abs(q.x) - s.larghezza / 2) < 0.001 && Math.abs(Math.abs(q.y) - s.altezza / 2) < 0.001))
        throw new Error('Questa superficie ha un contorno irregolare: le misure non sono modificabili qui');
      for (const q of s.contorno) { q.x *= w / s.larghezza; q.y *= h / s.altezza; }
    }
    const t = s.trasformata, sposta = (z, dx, dy) => { for (let i = 0; i < 3; i++) z.trasformata[12 + i] += t[i] * dx + t[4 + i] * dy; };
    if (lungo || su) {
      s.provenienza = 'dichiarato';
      for (const f of stanze(p).flatMap(r => r.superfici)) if (f.genitoreID === id) { sposta(f, lungo, su); f.provenienza = 'dichiarato'; }
    }
    sposta(s, lungo, su + (s.tipo === 'pavimento' ? 0 : (h - s.altezza) / 2));
    s.larghezza = w; s.altezza = h;
    if (Object.keys(mano).length) s.aMano = mano; else delete s.aMano;
    return true;
  };
  const blocco = (html, inizio, v) => {
    const a = html.indexOf(inizio), b = html.indexOf(FINE, a + inizio.length);
    if (a < 0 || b < 0) throw new Error('Modello non valido');
    return html.slice(0, a + inizio.length) + JSON.stringify(v, null, 2).replaceAll('<', '\\u003c') + html.slice(b);
  };
  // Le versioni contengono testi e misure di prima: si scrivono solo se richiesto, altrimenti si tolgono dal file.
  const inserisci = (html, p, versioni = []) => blocco(html.includes(VERSIONI) ? blocco(html, VERSIONI, versioni) : html, INIZIO, p);
  const versioni = html => {
    const a = html.indexOf(VERSIONI), b = html.indexOf(FINE, a + VERSIONI.length); if (a < 0 || b < 0) return [];
    try { const v = JSON.parse(html.slice(a + VERSIONI.length, b)); return Array.isArray(v) ? v.filter(k => k?.stato?.edifici) : []; } catch { return []; }
  };
  const estrai = html => {
    const a = html.indexOf(INIZIO), b = html.indexOf(FINE, a + INIZIO.length);
    if (a < 0 || b < 0) throw new Error('Dati assenti');
    return JSON.parse(html.slice(a + INIZIO.length, b));
  };
  // Come Scala.segno nell'app: linee in pianta [x, z] e freccia verso l'alto. Con un solo capo si vede solo l'attacco.
  const lungo = p => p.slice(1).reduce((t, b, i) => t + Math.hypot(b[0] - p[i][0], b[1] - p[i][1]), 0);
  const segnoScala = (s, piano, nome) => {
    const basso = piano === s.bassoID;
    if (!basso && piano !== s.altoID) return null;
    const xz = q => [q.x, q.z], medio = c => [(c.a.x + c.b.x) / 2, (c.a.z + c.b.z) / 2], largo = c => Math.hypot(c.b.x - c.a.x, c.b.z - c.a.z);
    const scritta = (basso ? 'sale: ' : 'scende: ') + nome + (s.gradini ? `, ${s.gradini} gradini` : '');
    let p, w, n, completa = false;
    if (s.partenza && s.arrivo) {
      p = [medio(s.partenza), ...s.partenza.giri.map(xz), ...s.arrivo.giri.map(xz).reverse(), medio(s.arrivo)];
      completa = lungo(p) > 0.2;
    }
    if (completa) { w = Math.min(largo(s.partenza), largo(s.arrivo)); n = s.gradini ? Math.max(s.gradini - 1, 1) : Math.max(2, Math.round(lungo(p) / 0.28)); }
    else {
      const c = basso ? s.partenza : s.arrivo;
      if (!c) return null;
      const m = medio(c), f = [m[0] + c.verso.x * 1.2, m[1] + c.verso.z * 1.2];
      p = basso ? [m, f] : [f, m]; w = largo(c); n = 4;
    }
    n = Math.min(n, 60);
    const linee = [], tutta = lungo(p); let fatta = 0;
    p.slice(1).forEach((b, i) => {
      const a = p[i], l = Math.hypot(b[0] - a[0], b[1] - a[1]);
      if (l > 0.05) {
        const x = (b[0] - a[0]) / l, z = (b[1] - a[1]) / l, m = w / 2, q = (t, k) => [a[0] + x * t - z * k, a[1] + z * t + x * k];
        linee.push([q(0, m), q(l, m)], [q(0, -m), q(l, -m)]);
        for (let k = 0; k <= n; k++) { const t = k * tutta / n - fatta; if (t >= (i ? m : -1e-6) && t <= (i === p.length - 2 ? l + 1e-6 : l - m)) linee.push([q(t, m), q(t, -m)]); }
      }
      fatta += l;
    });
    const f = p.at(-1), d = p.at(-2), l = Math.max(Math.hypot(f[0] - d[0], f[1] - d[1]), 1e-9), x = (f[0] - d[0]) / l * 0.2, z = (f[1] - d[1]) / l * 0.2;
    return { linee, freccia: p, punta: [[f[0] - x - z * 0.6, f[1] - z + x * 0.6], f, [f[0] - x + z * 0.6, f[1] - z - x * 0.6]], scritta, completa };
  };
  // Gradi di cui girare la pianta in senso orario perché il nord stia in alto: come Orientamento.gira nell'app.
  const gira = gradi => { const a = gradi * Math.PI / 180, c = Math.cos(a), s = Math.sin(a); return ([x, z]) => gradi ? [x * c - z * s, x * s + z * c] : [x, z]; };
  // Una bozza può venire da un'esportazione precedente: il nord è sempre quello del file aperto, o nessuno se il file non lo contiene.
  const conNordDi = (bozza, file) => {
    const b = structuredClone(bozza), o = new Map(file.edifici.flatMap(e => e.piani).map(f => [f.id, f.orientamento]));
    for (const f of b.edifici.flatMap(e => e.piani)) if (o.get(f.id)) f.orientamento = structuredClone(o.get(f.id)); else delete f.orientamento;
    return b;
  };
  const FONTI = { bussola: 'bussola', bandierine: 'bandierine GPS', aMano: 'indicazione a mano' };
  const nord = o => o ? ['Nord in alto: ' + (FONTI[o.fonte] ?? 'fonte non nota') + (o.suo ? '' : ' di un altro piano'), o.errore == null ? '' : `errore stimato ± ${Math.ceil(o.errore)}°`, o.avviso].filter(Boolean).join(', ') : '';
  class Cronologia {
    constructor(p) { this.passi = [structuredClone(p)]; this.i = 0; }
    get stato() { return this.passi[this.i]; }
    modifica(f) { const n = structuredClone(this.stato); if (f(n) === false) return; this.passi.splice(this.i + 1); this.passi.push(n); this.i++; }
    annulla() { if (this.i) this.i--; }
    ripeti() { if (this.i < this.passi.length - 1) this.i++; }
  }
  // Una riga per stanza e una per superficie, da aprire in un foglio di calcolo italiano.
  const csv = p => {
    // Un testo che comincia come una formula verrebbe eseguito.
    const testo = t => { t = String(t ?? ''); if (/^[=+\-@\t\r]/.test(t)) t = "'" + t; return /[";\n\r]/.test(t) ? '"' + t.replaceAll('"', '""') + '"' : t; };
    const n = v => v == null ? '' : v.toFixed(3).replace('.', ','), fonte = (s, k) => s.aMano?.[k] ? 'a mano' : s.scansione?.[k] ? 'scansione' : 'non misurata';
    const r = [['Piano', 'Stanza', 'Elemento', 'Ruolo', 'Larghezza (m)', 'Fonte larghezza', 'Altezza o profondità (m)', 'Fonte altezza', 'Area lorda (m²)', 'Affidabilità']];
    for (const f of p.edifici.flatMap(e => e.piani)) for (const st of f.stanze) {
      const a = areaPavimento(st); r.push([f.nome, st.nome, 'stanza', '', '', '', '', '', n(a), '']);
      for (const s of st.superfici) r.push([f.nome, st.nome, s.tipo, s.ruolo, n(s.larghezza), fonte(s, 'larghezza'), n(s.altezza), fonte(s, 'altezza'), n(s.contorno.length >= 3 ? areaPiana(s.contorno) : s.larghezza * s.altezza), s.affidabilita]);
    }
    return '\ufeff' + r.map(c => c.map(testo).join(';')).join('\r\n') + '\r\n';
  };
  const areaPiana = c => Math.abs(c.reduce((t, a, i) => { const b = c[(i + 1) % c.length]; return t + a.x * b.y - b.x * a.y; }, 0)) / 2;
  return { csv, stanze, contorno, base, area, areaPavimento, trova, correggi, inserisci, versioni, estrai, segnoScala, gira, nord, conNordDi, Cronologia };
})();
if (typeof module !== 'undefined') module.exports = Logica;
