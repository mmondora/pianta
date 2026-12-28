// Scheda «Diorama» per Home Assistant. Qui non c'è nessun dato della casa: forme, nomi ed entità arrivano dalla configurazione della plancia,
// che Home Assistant dà solo a chi ha fatto l'accesso. Questo file invece sta in /local e lo può leggere chiunque.
const S = 25, H = 2.6, TAGLIO = 0.85, PIANO = 66, NS = 'http://www.w3.org/2000/svg'
const COLORI = ['#8fd3ff', '#ffe08a', '#ffc27a', '#ffaa66', '#ff8a5c'], VUOTA = '#f7f9fc'
const esc = t => String(t ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c])
const num = (v, d = 1) => Number(v).toLocaleString('it-IT', { minimumFractionDigits: d, maximumFractionDigits: d })
export const iso = ([x, y], z = 0) => [(x - y) * 0.866 * S, (x + y) * 0.5 * S - z * S]
const punti = (p, z) => p.map(q => iso(q, z).map(v => v.toFixed(1)).join()).join(' ')
/// L'altezza del tetto sopra un punto, dal pavimento del piano che copre; null dove il tetto non arriva.
export const sulTetto = (facce, [x, y]) => {
  let v = null
  for (const f of facce) {
    const [a, b, c] = f, u = [0, 1, 2].map(k => b[k] - a[k]), w = [0, 1, 2].map(k => c[k] - a[k]), d = u[0] * w[1] - u[1] * w[0]; if (Math.abs(d) < 1e-6) continue
    const xs = f.map(p => p[0]), ys = f.map(p => p[1]); if (x < Math.min(...xs) - 0.01 || x > Math.max(...xs) + 0.01 || y < Math.min(...ys) - 0.01 || y > Math.max(...ys) + 0.01) continue
    const s = ((x - a[0]) * w[1] - (y - a[1]) * w[0]) / d, t = (u[0] * (y - a[1]) - u[1] * (x - a[0])) / d, z = a[2] + s * u[2] + t * w[2]; v = v == null ? z : Math.min(v, z)
  }
  return v
}
/// Il punto più lontano dai bordi: lì il nome sta sopra la sua stanza anche se è a L.
export const interno = p => {
  const xs = p.map(q => q[0]), ys = p.map(q => q[1]), x0 = Math.min(...xs), y0 = Math.min(...ys), w = Math.max(...xs) - x0, h = Math.max(...ys) - y0
  let m = [-1, x0 + w / 2, y0 + h / 2]
  for (let i = 1; i < 24; i++) for (let j = 1; j < 24; j++) {
    const x = x0 + w * i / 24, y = y0 + h * j / 24; let d = 1e9, dentro = false
    p.forEach((b, k) => {
      const a = p.at(k - 1), vx = b[0] - a[0], vy = b[1] - a[1], t = Math.max(0, Math.min(1, ((x - a[0]) * vx + (y - a[1]) * vy) / (vx * vx + vy * vy || 1)))
      d = Math.min(d, Math.hypot(x - a[0] - t * vx, y - a[1] - t * vy))
      if ((a[1] > y) !== (b[1] > y) && x < vx * (y - a[1]) / vy + a[0]) dentro = !dentro
    })
    if (dentro && d > m[0]) m = [d, x, y]
  }
  return [m[1], m[2]]
}
/// Quota a schermo di ogni piano: vicini quelli chiusi, con spazio sopra quello aperto.
export const quote = (n, aperto, spazio) => Array.from({ length: n }, (_, i) => -i * PIANO - (aperto >= 0 && i > aperto ? spazio : 0))
export const tono = (t, soglie) => t == null ? null : t < soglie[0] ? 0 : t < soglie[1] ? 1 : t < soglie[2] ? 2 : t < soglie[3] ? 3 : 4
/// Il punto dopo un tocco di `d` gradi, fra 15 e 25 e dentro i limiti del termostato; null se il limite porterebbe nel verso opposto al tasto.
export const passo = (ora, d, a = {}) => { const v = Math.round(Math.min(25, a.max_temp ?? 25, Math.max(15, a.min_temp ?? 15, ora + d)) * 100) / 100; return d > 0 ? (v > ora ? v : null) : v < ora ? v : null }
const MODI = { heat: 'Riscalda', cool: 'Raffresca', heat_cool: 'Auto', auto: 'Auto', dry: 'Deumidifica', fan_only: 'Ventila' }
const AZIONI = { heating: 'Riscalda', preheating: 'Riscalda', cooling: 'Raffresca', drying: 'Deumidifica', fan: 'Ventila', defrosting: 'Sbrina' }
/// La misura da scrivere accanto a uno strumento e l'entità da cui viene: la prima che risponde. `leggi` dà lo stato di un'entità, o null; `scrivi` lo dice in italiano come fa Home Assistant.
// L'unità è quella dell'entità: un inverter può parlare in kW e un anemometro in m/s.
const GRADI = v => `${num(v)}°`, NUMERI = ['umidita', 'co2', 'rumore', 'vento', 'pioggia', 'potenza']
const quanto = s => { const u = s.attributes?.unit_of_measurement ?? '', v = Number(s.state); return `${num(v, ['W', 'ppm', '%', 'dB'].includes(u) || Math.abs(v) >= 100 ? 0 : 1)}${u === '%' ? '' : ' '}${u}`.trim() }
/// In attesa non è spento: una cassa pronta si può ancora spegnere.
const spento = s => ['off', 'standby'].includes(s.state)
export const misura = (e, leggi, scrivi = s => String(s.state)) => {
  const d = (testo, k) => ({ testo, entita: e[k] })
  for (const k of ['temperatura', 'clima', 'umidita', 'co2', 'rumore', 'vento', 'pioggia', 'luce', 'comando', 'ventola', 'audio', 'potenza', 'rete', 'altro']) {
    const s = e[k] && leggi(e[k]); if (!s) continue
    if (k === 'rete') return d(['home', 'on'].includes(s.state) ? 'in rete' : 'assente', k)
    if (k === 'altro') { const t = scrivi(s); return d(t.length > 16 ? t.slice(0, 15) + '…' : t, k) }
    if (k === 'clima' && Number.isFinite(Number(s.attributes?.current_temperature ?? NaN))) return d(GRADI(s.attributes.current_temperature), k)
    const n = s.state !== '' && Number.isFinite(Number(s.state))
    if (k === 'temperatura' || NUMERI.includes(k)) { if (n) return d(k === 'temperatura' ? GRADI(s.state) : quanto(s), k); continue }
    return d(spento(s) ? 'spento' : s.state === 'idle' ? 'in attesa' : 'acceso', k)
  }
  return null
}
/// Dove mettere cartellini larghi `w` e alti 20 sopra il loro punto senza che si coprano: il posto libero più vicino, salendo o spostandosi di lato. `pieni`: rettangoli già occupati [x1, y1, x2, y2].
export const disponi = (v, pieni = []) => {
  const presi = [...pieni], posti = Array(v.length), M = 3
  // Dal basso: chi sta sotto resta vicino al suo punto, gli altri salgono.
  for (const k of v.map((_, k) => k).sort((a, b) => v[b].y - v[a].y || v[a].x - v[b].x)) {
    const { x, y, w } = v[k], prove = []
    for (let su = 0; su < 40 + v.length; su++) for (const l of [0, -0.25, 0.25, -0.5, 0.5]) prove.push([su * 12 + Math.abs(l) * w * 0.6, x + l * w, y - 21 - su * 12])
    prove.sort((a, b) => a[0] - b[0])
    const [, px, py] = prove.find(([, a, b]) => presi.every(r => a + w / 2 + M <= r[0] || a - w / 2 - M >= r[2] || b + 10 + M <= r[1] || b - 10 - M >= r[3])) ?? prove[0]
    posti[k] = { x: px, y: py }; presi.push([px - w / 2, py - 10, px + w / 2, py + 10])
  }
  return posti
}
/// La parte di terreno che si vede, in metri: spostata verso chi guarda, così dietro la casa resta il panorama.
const SUA = { light: 'luce', switch: 'comando', fan: 'ventola', media_player: 'audio', climate: 'clima' }
/// I permessi che Home Assistant dichiara per accendere e spegnere: certe casse non si spengono, certe TV non si accendono da qui.
const PUO = { media_player: { on: 128, off: 256 }, climate: { on: 256, off: 128 }, fan: { on: 32, off: 16 } }
const puo = (e, s, verso) => { const b = PUO[e.split('.')[0]], f = s.attributes?.supported_features; return !b || f == null || (f & b[verso]) > 0 }
/// Accanto a un pulsante lo stato è quello di ciò che il pulsante comanda, non di una spia dello stesso apparecchio.
export const lette = ({ entita, comando }) => { if (!comando) return entita; const { luce, comando: c, ventola, audio, ...altre } = entita; return { ...altre, [SUA[comando.entita.split('.')[0]]]: comando.entita } }
/// Il tetto è un piano come gli altri (R47): sta sopra l'ultimo, senza stanze.
export const conTetto = d => { const piani = d.piani.filter(f => !f.copertura), t = d.tetto; return { ...d, piani: t?.facce?.length && piani.at(-1)?.indice === t.piano ? [...piani, { indice: t.piano + 1, nome: 'Tetto', copertura: true, stanze: [] }] : piani } }
/// Un periodo finisce con l'ultimo giorno misurato, non con oggi: se le misure si sono fermate si vede fino a quando.
export const PERIODI = { giorno: ['Giorno', 1], settimana: ['Settimana', 7], mese: ['Mese', 30], anno: ['Anno', 365] }
export const periodo = (ultimo, quale, adesso) => { const da = new Date(ultimo); da.setHours(0, 0, 0, 0); const oggi = new Date(adesso); oggi.setHours(0, 0, 0, 0); const a = new Date(da); da.setDate(da.getDate() - PERIODI[quale][1] + 1); return { da, a, fermi: oggi - a > 2.5 * 864e5 } }
/// Da nero, che non produce, ad azzurro, che produce quanto gli altri; senza misura è grigio.
export const tinta = (v, medio) => { if (v == null) return '#5b6474'; const q = medio > 0 ? Math.max(0, Math.min(1, v / medio)) : 0; return `rgb(${[[16, 111], [20, 163], [30, 242]].map(([a, b]) => Math.round(a + (b - a) * q)).join()})` }
const mediano = v => { const a = v.filter(x => x != null).sort((x, y) => x - y); return a.length ? a[a.length >> 1] : null }
const VERSI = ['nord', 'nord-est', 'est', 'sud-est', 'sud', 'sud-ovest', 'ovest', 'nord-ovest']
const TERRA = { x: 9, y: 9, r: 30 }
const FERMO = 600, SCADE = 15000

// ───────── Il cielo di adesso: sole, ombre, nuvole, vento, stazione, energia ─────────
// Tutto nasce da `sun.sun` e da ciò che la plancia dichiara in `meteo` e `energia`; senza `sun.sun` la casa si disegna come prima. Nomi di entità e posizioni stanno solo nella configurazione.
const RAD = Math.PI / 180, STEP = PIANO / S
const liscio = (a, b, x) => { const t = Math.max(0, Math.min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
const hex = c => [1, 3, 5].map(i => parseInt(c.substr(i, 2), 16))
const css = n => '#' + n.map(x => ('0' + Math.max(0, Math.min(255, Math.round(x))).toString(16)).slice(-2)).join('')
const per = (c, k) => css(hex(c).map((n, i) => n * k[i]))
const mescola = (a, b, t) => { const q = hex(b); return css(hex(a).map((n, i) => n + (q[i] - n) * t)) }
const caso = i => { const q = Math.sin(i * 127.1 + 311.7) * 43758.5453; return q - Math.floor(q) }
const lung = (x, y, z = 0) => Math.sqrt(x * x + y * y + z * z) || 1
const scal = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
const XY = (x, y) => ({ x, y })
const linea = v => v.map(q => q.x.toFixed(1) + ',' + q.y.toFixed(1)).join(' ')
const nord = d => d.nord ?? 0
/// Angolo, in gradi in senso orario dall'alto, con cui sullo schermo punta una direzione (0 = nord della carta).
export const angoloNord = g => { const a = g * RAD, p = [Math.sin(a), -Math.cos(a)], q = iso(p); return Math.atan2(q[1], q[0]) * 180 / Math.PI + 90 }
/// La luce del giorno: quanto è giorno, quanto picchia il sole, quanto è basso (luce calda), da che parte arriva e quanta ne prende una faccia rivolta verso `n`.
export const giorno = (c, nordGradi) => {
  const el = c.sole.el, cop = Math.max(c.nuvole, c.nebbia ? 1 : 0), day = liscio(-7, 7, el), basso = 1 - liscio(3, 18, el)
  const su = liscio(-0.5, 4, el) * (1 - 0.92 * Math.pow(cop, 2.2)), a = (c.sole.az + nordGradi) * RAD, dir = [Math.sin(a), -Math.cos(a)], k = Math.cos(el * RAD)
  const v = [dir[0] * k, dir[1] * k, Math.sin(el * RAD)], spento = 1 - 0.14 * c.nuvole * day
  const amb = [(0.27 + 0.43 * day) * spento, (0.31 + 0.42 * day) * spento, (0.44 + 0.34 * day) * (1 - 0.1 * c.nuvole * day)], caldo = [0.44, 0.42 - 0.13 * basso, 0.36 - 0.24 * basso]
  return { day, su, basso, dir, v, cop, on: n => { const q = Math.min(1, Math.max(0, scal(n, v)) * su * 1.25); return amb.map((x, i) => x + caldo[i] * q) } }
}
const normale = f => {
  const a = f[0], p = [0, 1, 2].map(i => f[1][i] - a[i]), q = [0, 1, 2].map(i => f[2][i] - a[i])
  const n = [1, 2, 0].map((i, k) => { const j = [2, 0, 1][k]; return p[i] * q[j] - p[j] * q[i] }), l = lung(...n) * (n[2] < 0 ? -1 : 1)
  return n.map(x => x / l)
}
/// Il lato di un muro che si vede.
const normaleMuro = w => { const dx = w[2] - w[0], dy = w[3] - w[1], l = lung(dx, dy) * (dy - dx < 0 ? -1 : 1); return [dy / l, -dx / l, 0] }
const dentro = (s, x, y) => { let si = false; s.forEach((b, i) => { const a = s.at(i - 1); if ((a[1] > y) !== (b[1] > y) && x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0]) si = !si }); return si }
/// A quale stanza appartiene ogni finestra di un piano: quella con un lato più vicino.
export const stanzeDelleFinestre = f => f.finestre.map(w => {
  const x = (w[0] + w[2]) / 2, y = (w[1] + w[3]) / 2; let meglio = null, lontano = Infinity
  for (const r of f.stanze) for (const s of r.contorni) s.forEach((b, i) => {
    const a = s.at(i - 1), vx = b[0] - a[0], vy = b[1] - a[1], t = Math.max(0, Math.min(1, ((x - a[0]) * vx + (y - a[1]) * vy) / (vx * vx + vy * vy || 1))), q = (x - a[0] - t * vx) ** 2 + (y - a[1] - t * vy) ** 2
    if (q < lontano - 1e-9) { lontano = q; meglio = r.id }
  })
  return meglio
})
/// Ciò che la casa e le case vicine buttano a terra: ogni solido lasciato cadere lungo la luce, in un solo tracciato così le ombre non si sommano.
export const ombre = (d, L, el, at, terra, tettoPiano) => {
  if (L.su < 0.02 || el < 1) return ''
  const k = 1 / Math.tan(Math.max(el, 5) * RAD), out = [], tetto = d.tetto
  const cade = (p, z) => at(terra, [p[0] - L.dir[0] * z * k, p[1] - L.dir[1] * z * k], -0.24)
  const poligono = q => { const giro = q.reduce((s, b, i) => { const c = q[(i + 1) % q.length]; return s + b.x * c.y - c.x * b.y }, 0); out.push('M' + (giro < 0 ? q.slice().reverse() : q).map(b => b.x.toFixed(0) + ' ' + b.y.toFixed(0)).join('L') + 'Z') }
  const solido = (s, lo, hi) => { poligono(s.map(p => cade(p, hi))); s.forEach((a, i) => { const b = s[(i + 1) % s.length]; poligono([cade(a, lo), cade(b, lo), cade(b, hi), cade(a, hi)]) }) }
  d.piani.forEach((f, i) => { if (!f.copertura && i >= terra) for (const r of f.stanze) if (!r.allAperto) for (const s of r.contorni) solido(s, (i - terra) * STEP, (i - terra) * STEP + (tetto && i === tettoPiano ? 0.9 : H)) })
  if (tetto) for (const f of tetto.facce) {
    const z = (tettoPiano - terra) * STEP
    poligono(f.map(p => cade(p, z + p[2]))); f.forEach((a, i) => { const b = f[(i + 1) % f.length]; poligono([cade(a, z), cade(b, z), cade(b, z + b[2]), cade(a, z + a[2])]) })
  }
  return `<path class="ombra" d="${out.join('')}" fill="#0c1430" fill-opacity="${(0.5 * L.su).toFixed(2)}"/>`
}
/// Il sole che entra dalle finestre del piano aperto.
export const raggi = (d, f, L, el, at, aperto) => {
  if (!f || L.su < 0.02 || el < 2) return ''
  const k = 1 / Math.tan(el * RAD), stanze = stanzeDelleFinestre(f), [dx, dy] = L.dir
  return f.finestre.map((w, n) => {
    const r = f.stanze.find(x => x.id === stanze[n]); if (!r) return ''
    const s = r.contorni.reduce((a, b) => b.length && Math.abs(b.reduce((t, p, i) => { const q = b[(i + 1) % b.length]; return t + p[0] * q[1] - q[0] * p[1] }, 0)) > Math.abs(a.reduce((t, p, i) => { const q = a[(i + 1) % a.length]; return t + p[0] * q[1] - q[0] * p[1] }, 0)) ? b : a)
    const x = (w[0] + w[2]) / 2, y = (w[1] + w[3]) / 2, l = lung(w[2] - w[0], w[3] - w[1]), nx = (w[3] - w[1]) / l, ny = -(w[2] - w[0]) / l, fuori = dentro(s, x + nx * 0.4, y + ny * 0.4) ? -1 : 1
    if ((nx * dx + ny * dy) * fuori < 0.08) return ''
    const p = (px, py, z) => at(aperto, [px - dx * z * k, py - dy * z * k])
    return `<clipPath id="rg${n}"><polygon points="${linea(s.map(q => at(aperto, q)))}"/></clipPath><polygon clip-path="url(#rg${n})" points="${linea([p(w[0], w[1], 0.5), p(w[2], w[3], 0.5), p(w[2], w[3], 2.1), p(w[0], w[1], 2.1)])}" fill="${L.basso > 0.5 ? '#ffb14a' : '#fff0a8'}" fill-opacity="${(0.75 * L.su).toFixed(2)}"/>`
  }).join('')
}
const BASE = { prato: '#8fae78', bosco: '#5f8752', verde: '#86aa6c', giardino: '#6fa350', acqua: '#6ea7cf', cordolo: '#b9b3a6', strada: '#e9e5da', gronda: '#6d4a3b', tegola: '#6d3a28', cimaV: '#b5a99e', lineaV: '#8f8277' }
const NEVE = '#f4f4f4', MURO = '#f4f5f8'
/// I colori della casa con questa luce, e che cosa si disegna sotto, dentro, dietro e davanti.
export const luceDi = (d, c, tettoPiano) => {
  const L = giorno(c, nord(d)), piatto = L.on([0, 0, 1]), neve = c.cade === 'snow', terre = {}
  for (const [k, v] of Object.entries(BASE)) terre[k] = per(neve && !/acqua|gronda/.test(k) ? mescola(v, NEVE, 0.72) : v, piatto.map(x => x * (/gronda|tegola/.test(k) ? 1 : 0.8)))
  terre.viciniS = per('#a39f98', L.on([0, 1, 0])); terre.viciniD = per('#a39f98', L.on([1, 0, 0]))
  const pn = d.tetto && c.pannelli ? normale(d.tetto.facce[Math.max(0, c.pannelli.faccia ?? 0)] ?? d.tetto.facce[0]) : [0, 0, 1], luccica = Math.max(0, scal(pn, L.v)) * L.su
  return {
    L, terre, piatto, neve, soletta: per('#9aa8c0', piatto), tetto: per('#f4f6fa', piatto), linea: per('#8b98af', piatto),
    muro: w => per(MURO, L.on(normaleMuro(w))), falda: f => per(neve ? mescola('#c4785a', NEVE, 0.95) : '#c4785a', L.on(normale(f)).map(x => x * (neve ? 1.35 : 1))),
    pannello: per('#27427a', L.on(pn).map(x => x * (0.55 + 0.75 * luccica))),
    stanza: (col, acceso) => per(col, piatto.map(x => Math.min(1, acceso && L.day < 0.35 ? 0.95 : x + 0.08))),
    vetro: (w, acceso) => !acceso ? { fill: per('#5b9fe6', L.on(normaleMuro(w)).map(x => Math.pow(x, 1.6))), alone: false } : L.day < 0.6 ? { fill: '#ffd772', alone: true } : { fill: '#ffe9ad', alone: false },
  }
}
/// Dove sta il sole nel cielo del disegno, come simbolo: la mattina a destra, la sera a sinistra, più alto quando lo è davvero; null = è sotto l'orizzonte.
/// `box`: dove sta la casa nello spazio del disegno (centro `cx`, larghezza `hw`) e dove comincia e quanto è alto (`alto`, `hv`).
export const soleXY = (c, box, t = c.sole.giorno) => t == null ? null : XY(Math.round(box.cx + box.hw * 0.58 * (1 - 2 * t)), Math.round(box.alto + box.hv * (235 - (125 + 0.9 * Math.min(67, c.sole.mezzogiorno)) * Math.sin(Math.PI * t)) / 1080))
const percorso = v => v.length ? 'M' + v.map(q => q.x.toFixed(1) + ' ' + q.y.toFixed(1)).join('L') : ''
/// Il filo che dal palo della rete scende all'angolo sinistro della casa. `palo` e `at` stanno nello spazio del disegno.
export const filo = (d, at, palo, piano) => {
  const punti = d.piani[piano].stanze.flatMap(r => r.contorni.flat()); if (!punti.length) return []
  const sx = punti.reduce((a, p) => p[0] - p[1] < a[0] - a[1] ? p : a), a = XY(palo.x + 26, palo.top + 20), b = at(piano, sx, 0.7), m = XY((a.x + b.x) / 2, (a.y + b.y) / 2 + 34), out = []
  for (let i = 0; i <= 16; i++) { const s = i / 16, q = 1 - s; out.push(XY(q * q * a.x + 2 * s * q * m.x + s * s * b.x, q * q * a.y + 2 * s * q * m.y + s * s * b.y)) }
  return out
}
/// Il sole dietro la casa e, col tetto aperto, il suo cammino sopra di essa.
export const soleSvg = (c, L, conTetto, box) => {
  const p = soleXY(c, box); if (!p) return ''
  const colore = L.basso > 0.6 ? '#ff9d3c' : '#ffd23f', k = (box.hv / 1080) * 1.25; let o = ''
  if (conTetto) { const arco = []; for (let i = 0; i <= 24; i++) arco.push(soleXY(c, box, i / 24)); o += `<path d="${percorso(arco)}" stroke="#ffe08a" stroke-opacity="0.45" stroke-width="2.5" stroke-dasharray="2 9" stroke-linecap="round"/>` }
  return o + `<g class="sole" transform="translate(${p.x} ${p.y}) scale(${k.toFixed(3)})" fill="${colore}">${[[78, 0.1], [58, 0.16], [44, 0.28]].map(q => `<circle r="${q[0]}" fill-opacity="${(q[1] * (1 - 0.75 * L.cop)).toFixed(2)}"/>`).join('')}<circle r="33"${L.cop > 0.75 ? ' fill="#e9dcae"' : ''} fill-opacity="${(1 - 0.55 * Math.pow(L.cop, 4)).toFixed(2)}"/>${L.cop > 0.3 ? `<g fill="${L.cop > 0.7 ? '#a3acbd' : '#eef2f8'}" fill-opacity="0.94" transform="translate(-8 12)"><circle cx="-26" cy="8" r="20"/><circle cx="2" cy="-4" r="27"/><circle cx="30" cy="8" r="19"/><rect x="-40" y="8" width="86" height="20" rx="10"/></g>` : ''}</g>`
}
/// Un palo della rete, simbolico, a sinistra della casa, con il suo filo. Misure nello spazio del disegno.
export const paloSvg = (L, filoV, palo) => {
  const col = L.day < 0.4 ? '#7d6a58' : per('#a5805c', L.on([0.6, 0.6, 0.3])), { x, y, top: t } = palo
  return `<g class="palo" stroke-linecap="round" stroke="${col}"><path d="M${x} ${y}V${t}" stroke-width="8"/><path d="M${x - 28} ${t + 18}L${x + 28} ${t + 12}M${x - 20} ${t + 40}L${x + 20} ${t + 35}" stroke-width="5"/><path d="${percorso(filoV)}" stroke="${L.day > 0.4 ? '#1b2030' : '#8f9ab5'}" stroke-width="3"/></g>` + [[-24, 11], [20, 6], [-15, 32], [15, 28]].map(q => `<circle cx="${x + q[0]}" cy="${t + q[1]}" r="4.5" fill="#dfe6f2"/>`).join('')
}
/// Il cielo sopra l'orizzonte della foto, e il velo sul panorama: ora, nuvole, pioggia, neve, nebbia. Senza il profilo delle montagne il cielo sfuma sopra di esse.
export const cieloSvg = (c, nordGradi, orizzonte) => {
  const L = giorno(c, nordGradi), n = 1 - L.day, sopra = Math.max(0, Math.min(1, c.nuvole * 1.15 - 0.2)), rosso = L.basso * L.day * (1 - sopra), neve = c.cade === 'snow' ? 1 : 0
  const alto = mescola(mescola('#2c6cb4', '#6b7789', sopra), mescola('#070b1c', '#10141f', sopra), n), basso = mescola(mescola(mescola('#9cc6ea', '#a4adba', sopra), '#f0a263', rosso * 0.85), mescola('#1a2547', '#232936', sopra), n)
  const velo = mescola(mescola('#c3ccd8', '#e4e8ee', neve), '#1c2333', n), grigio = mescola('#76808f', '#2c3446', n)
  const fermo = (o, col, a) => `<stop offset="${o}" stop-color="${col}" stop-opacity="${a}"/>`, hor = orizzonte?.length > 3 ? orizzonte : null
  const taglio = hor ? `d="M-8-8V${hor[0][1]}L${hor.map(p => p.join(' ')).join('L')}H1928V-8Z"` : 'd="M-8-8H1928V400H-8Z"'
  let o = `<defs><linearGradient id="skc" x1="0" y1="0" x2="0" y2="1">${hor ? fermo(0, alto, 1) + fermo(1, basso, 1) : fermo(0, alto, 1) + fermo(0.55, basso, 1) + fermo(1, basso, 0)}</linearGradient><linearGradient id="skv" x1="0" y1="0" x2="0" y2="1">${fermo(0, velo, 0) + fermo(0.45, velo, 1) + fermo(1, velo, 0.15)}</linearGradient></defs><rect x="-8" y="-8" width="1936" height="1096" fill="${mescola(mescola('#0d1420', '#2a3340', sopra), '#060914', n)}" fill-opacity="${(0.3 + 0.24 * sopra + (0.56 - 0.24 * sopra) * n).toFixed(2)}"/><path ${taglio} fill="url(#skc)"/>`
  const stelle = Math.max(0, 1 - c.nuvole * 1.3) * (n - 0.5) * 1.6
  if (stelle > 0.05) for (let i = 0; i < 70; i++) o += `<circle cx="${Math.round(caso(i) * 1920)}" cy="${Math.round(caso(i + 500) * 215)}" r="${(1 + (i % 3) * 0.6).toFixed(1)}" fill="#fff" fill-opacity="${stelle.toFixed(2)}"/>`
  if (sopra > 0.55 && hor) o += `<path ${taglio} fill="${grigio}" fill-opacity="${((sopra - 0.55) * 1.1).toFixed(2)}"/>`
  const foschia = c.nebbia ? 0.85 : sopra > 0.8 ? 0.3 : 0
  if (foschia) o += `<rect x="-8" y="150" width="1936" height="${c.nebbia ? 800 : 300}" fill="url(#skv)" fill-opacity="${foschia}"/>`
  return o
}
/// Le nuvole: una striscia lunga che finisce com'è cominciata, così scorre per sempre.
export const STRISCIA = 2100
const NUBI = [[180, 130, 1.1], [620, 86, 0.8], [1010, 175, 1.25], [1420, 80, 1], [1730, 145, 1.2], [380, 210, 0.9], [850, 60, 1.1], [1240, 215, 0.9], [60, 60, 0.9], [1600, 210, 1]]
export const nuvoleG = (c, nordGradi) => {
  if (c.nuvole < 0.1) return ''
  const L = giorno(c, nordGradi), n = 1 - L.day, sopra = Math.max(0, Math.min(1, c.nuvole * 1.15 - 0.2)), rosso = L.basso * L.day * (1 - sopra)
  const col = mescola(mescola('#ffffff', '#828c9c', sopra), '#2c3446', n * 0.92), bordo = mescola(col, rosso > 0.2 ? '#f3a071' : mescola('#c9d6e8', '#6e7889', sopra), 0.45 * L.day)
  let o = ''
  NUBI.slice(0, Math.round(2 + c.nuvole * 8)).forEach(q => [0, STRISCIA, 2 * STRISCIA].forEach(x => { o += `<g opacity="0.9" fill="${col}" transform="translate(${q[0] + x} ${q[1]}) scale(${(q[2] * (0.85 + 0.75 * c.nuvole)).toFixed(2)})"><ellipse cx="4" cy="24" rx="150" ry="20" fill="${bordo}"/><circle cx="-66" cy="4" r="34"/><circle cx="-14" cy="-16" r="48"/><circle cx="48" cy="-4" r="40"/><circle cx="96" cy="10" r="24"/><ellipse cx="4" cy="18" rx="128" ry="17"/></g>` }))
  return o
}
/// Dove va il vento sullo schermo: gradi in senso orario dall'alto; `x` = quanto verso destra.
export const ventoVerso = (c, nordGradi) => { const deg = angoloNord(nordGradi + (c.vento ? c.vento.da : 0) + 180); return { deg, x: Math.sin(deg * RAD), kmh: c.vento ? c.vento.kmh : 0 } }
/// Pioggia o neve: un foglio di tre parti uguali che scivola in basso di una.
export const FOGLIO = { w: 2620, parte: 540 }
export const cadeSvg = tipo => {
  let o = ''
  for (let i = 0; i < 180; i++) { const k = i % 60, x = Math.round(caso(k + 900) * FOGLIO.w), y = Math.round(caso(k + 1700) * FOGLIO.parte) + Math.floor(i / 60) * FOGLIO.parte; o += tipo === 'snow' ? `<circle cx="${x}" cy="${y}" r="${(3 + (k % 3) * 1.6).toFixed(1)}"/>` : `M${x} ${y}v44` }
  return `<svg width="${FOGLIO.w}" height="${3 * FOGLIO.parte}" fill="none">${tipo === 'snow' ? `<g fill="#fff" fill-opacity="0.85">${o}</g>` : `<path d="${o}" stroke="#dbe8f8" stroke-opacity="0.5" stroke-width="2.5" stroke-linecap="round"/>`}</svg>`
}
/// Le raffiche che si vedono: di più e più veloci col vento, nessuna sotto i 4 km/h.
export const raffiche = kmh => {
  const out = [], ms = Math.round(5200 / (0.5 + kmh / 18))
  for (let i = 0; kmh >= 4 && i < Math.min(8, Math.round(2 + kmh / 6)); i++) out.push({ x: Math.round(420 + caso(i * 7 + 1) * 780), y: Math.round(150 + caso(i * 13 + 3) * 660), ms, at: -Math.round(caso(i + 40) * ms) })
  return out
}
/// La stazione meteo nel prato: banderuola, termometro, pluviometro.
export const stazioneSvg = (c, nordGradi, o) => {
  const L = giorno(c, nordGradi), t = c.stazione.temp, { x, y: base, top } = o, h = t == null ? 0 : Math.max(0.06, Math.min(1, (t + 10) / 45)), caldo = t == null ? '#9aa6c0' : t < 3 ? '#5cc3ff' : t < 18 ? '#ffd23f' : '#ff7a45'
  const pieno = c.stazione.mm ? Math.max(0.06, Math.min(1, c.stazione.mm / 25)) : 0, asta = L.day > 0.4 ? '#e8edf6' : '#9aa6c0'
  return `<ellipse cx="${x}" cy="${base}" rx="46" ry="13" fill="#000" fill-opacity="0.28"/><path d="M${x} ${base}V${top}" stroke="${asta}" stroke-width="8" stroke-linecap="round"/><path d="M${x - 30} ${top + 52}H${x}M${x} ${top + 128}h24" stroke="${asta}" stroke-width="6"/>` +
    (c.vento ? `<path class="banderuola" transform="translate(${x - 34} ${top + 52}) rotate(${angoloNord(nordGradi + c.vento.da).toFixed(0)})" d="M0-24L9-6L3-6L3 14L10 24H-10L-3 14L-3-6L-9-6Z" fill="#ffcf5a" stroke="#10151f" stroke-width="1.5"/>` : '') +
    `<g transform="translate(${x - 9} ${top + 72})"><rect width="18" height="66" rx="9" fill="#fff" stroke="#39445c" stroke-width="2"/><rect x="6" y="${(54 - 48 * h).toFixed(0)}" width="6" height="${(50 * h + 4).toFixed(0)}" rx="3" fill="${caldo}"/><circle cx="9" cy="57" r="6.5" fill="${caldo}"/></g>` +
    `<g transform="translate(${x + 24} ${top + 112})"><path d="M0 0H26L23 46H3Z" fill="#dcebfb" fill-opacity="0.5" stroke="#fff" stroke-width="2.5"/>${pieno ? `<path d="M${(3 - 3 * pieno).toFixed(1)} ${(46 - 44 * pieno).toFixed(1)}H${(23 + 3 * pieno).toFixed(1)}L23 46H3Z" fill="#2f86f6"/>` : ''}</g>`
}
/// I flussi di energia: quanti punti, quanto veloci. Sotto `attivo` kW il flusso è fermo.
export const particelle = (kw, cfg = { attivo: 0.05, perPunto: 0.2, max: 12, minS: 1.2, maxS: 6 }) => {
  if (kw == null || kw < cfg.attivo) return { attivo: false, n: 0, ms: 0 }
  return { attivo: true, n: Math.max(1, Math.min(cfg.max, Math.round(kw / cfg.perPunto))), ms: Math.round(Math.max(cfg.minS, Math.min(cfg.maxS, 6 / kw)) * 1000) }
}
/// Da dove a dove corre l'energia sul disegno: il sole sui pannelli e il filo su ogni piano, chi la prende solo sul tetto.
export const vieEnergia = (d, c, at, aperto, tettoPiano, palo, box) => {
  const filoV = filo(d, at, palo, tettoPiano >= 0 ? tettoPiano : d.piani.reduce((m, f, i) => f.stanze.length && !f.copertura ? i : m, 0)), t = d.tetto, tetto = t && aperto > tettoPiano, out = { vie: {}, gocce: [], etichette: {} }
  if (!filoV.length) return out
  const fine = filoV.at(-1), indietro = filoV.slice().reverse(), meta = filoV[8], sole = soleXY(c, box)
  out.vie.rete = indietro; out.etichette.rete = XY(meta.x + (tetto ? 14 : 80), meta.y - 46)
  const P = c.pannelli?.moduli ?? []; if (!t || !P.length) return out
  const mid = p => at(tettoPiano + 1, [0, 1].map(k => p.reduce((s, q) => s + q[k], 0) / p.length), p.reduce((s, q) => s + q[2], 0) / p.length), da = mid(P.flatMap(m => m.p))
  if (aperto === tettoPiano) { if (sole) out.gocce = [[sole, fine]]; return out }
  if (sole) out.gocce = [0.12, 0.37, 0.62, 0.87].map(k => [sole, mid(P[Math.min(P.length - 1, Math.floor(P.length * k))].p)])
  if (!tetto) { out.vie.sole = [da, fine]; return out }
  const casa = XY(fine.x + 105, fine.y + 140), auto = XY(fine.x + 262, fine.y + 262), punti = d.piani[tettoPiano].stanze.flatMap(r => r.contorni.flat()), lonta = at(tettoPiano, punti.reduce((a, p) => p[0] - p[1] > a[0] - a[1] ? p : a), 0.8), su = XY(lonta.x - 5, lonta.y - 92)
  out.vie = { rete: [casa, ...indietro], sole: [da, casa], auto: [casa, auto], altra: [lonta, su] }
  out.etichette = { sole: da, rete: out.etichette.rete, casa, auto, altra: su }
  return out
}
/// Il percorso come lista di punti con le lunghezze, e il punto a una certa frazione: velocità costante qualunque sia la curva.
export const traccia = pts => { const cum = [0]; for (let i = 1; i < pts.length; i++) cum.push(cum[i - 1] + Math.hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)); return { pts, cum } }
export const puntoA = (t, f) => {
  const tot = t.cum.at(-1), d = Math.max(0, Math.min(1, f)) * tot; let i = 1; while (i < t.cum.length - 1 && t.cum[i] < d) i++
  const a = t.pts[i - 1], b = t.pts[i], seg = t.cum[i] - t.cum[i - 1], k = seg === 0 ? 0 : (d - t.cum[i - 1]) / seg
  return XY(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k)
}
export const avanzamento = (ms, durata, i, n, indietro) => { if (durata <= 0 || n <= 0) return 0; const p = (ms / durata + i / n) % 1, f = p < 0 ? p + 1 : p; return indietro ? 1 - f : f }

// ───────── Che cielo fa: dalle entità del meteo dichiarate nella plancia ─────────
/// La condizione di Home Assistant in uno dei cinque cieli; una condizione sconosciuta è null, mai una pioggia inventata.
export const tipoCielo = c => ({ sunny: 'sole', 'clear-night': 'sole', partlycloudy: 'parzialmente', windy: 'parzialmente', 'windy-variant': 'parzialmente', cloudy: 'nuvoloso', fog: 'nuvoloso', lightning: 'nuvoloso', exceptional: 'nuvoloso', rainy: 'pioggia', pouring: 'pioggia', 'lightning-rainy': 'pioggia', hail: 'pioggia', snowy: 'neve', 'snowy-rainy': 'neve' })[c] ?? null
/// Quanto cielo è coperto quando nessuno dà un numero.
export const copertura = (cond, pct) => {
  const k = tipoCielo(cond), n = typeof pct === 'number' && Number.isFinite(pct) ? Math.max(0, Math.min(1, pct / 100)) : null
  if (k === 'pioggia' || k === 'neve') return Math.max(0.8, n ?? 0)
  if (k === 'nuvoloso' && cond !== 'fog') return Math.max(0.85, n ?? 0)
  return n ?? (k ? { sole: 0, parzialmente: 0.4, nuvoloso: 0.95 }[k] : 0.4)
}
export const nomeCielo = (cond, pct) => {
  const k = tipoCielo(cond), c = copertura(cond, pct)
  if (cond === 'fog') return 'Nebbia'
  if (cond?.startsWith('lightning')) return 'Temporale'
  if (k === 'neve') return 'Neve'
  if (k === 'pioggia') return 'Pioggia'
  return c < 0.15 ? 'Sereno' : c < 0.55 ? 'Poco nuvoloso' : c < 0.85 ? 'Nuvoloso a tratti' : 'Nuvoloso'
}
/// La prima ora delle prossime dodici con un altro cielo: «dalle 14 sereno».
export const prossimoCielo = (adesso, nome, ore) => {
  const h = ore.find(x => x.at > adesso && x.at <= adesso + 12 * 36e5 && nomeCielo(x.condition, x.clouds) !== nome); if (!h) return null
  const ora = new Date(h.at).getHours(); return `${ora === 1 ? 'dall’1' : `dalle ${ora}`} ${nomeCielo(h.condition, h.clouds).toLowerCase()}`
}
const ROSA = ['N', 'NE', 'E', 'SE', 'S', 'SO', 'O', 'NO'], PUNTI = ['n', 'ne', 'e', 'se', 's', 'sw', 'w', 'nw']
/// Il kW di un sensore, qualunque sia la sua unità; null se non risponde.
export const inKw = s => { if (!s) return null; const v = Number(s.state); if (!Number.isFinite(v) || s.state === '') return null; const u = s.attributes?.unit_of_measurement; return u === 'W' ? v / 1000 : u === 'kW' || !u ? v : u === 'MW' ? v * 1000 : null }
/// Il cielo di adesso, tutto arrotondato a ciò che si vede: una lettura che si sposta di un soffio non fa ridisegnare la casa. `leggi(id)` dà lo stato di un'entità o null.
export const cieloDi = (leggi, m = {}, adesso = new Date(), ore = []) => {
  const sole = leggi('sun.sun'), el = Number(sole?.attributes.elevation), az = Number(sole?.attributes.azimuth)
  if (!sole || !Number.isFinite(el) || !Number.isFinite(az)) return null
  // Di giorno il prossimo tramonto è quello di oggi e la prossima alba quella di domani.
  const tra = Date.parse(sole.attributes.next_setting), alba = Date.parse(sole.attributes.next_rising) - 864e5, lungo = (tra - alba) / 36e5, su = sole.state === 'above_horizon' && lungo > 0 && lungo < 24
  const giorno = su ? Math.round(Math.max(0, Math.min(1, (adesso.getTime() - alba) / (tra - alba))) * 100) / 100 : null, mezzo = su ? Math.max(0, Math.min(90, Math.round(20 + ((lungo - 8.6) * 47) / 7.1))) : 0
  const w = m.condizione ? leggi(m.condizione) : null, cond = w?.state ?? '', pct = w?.attributes.cloud_coverage, n = id => { const v = id && leggi(id); const x = v && v.state !== '' ? Number(v.state) : NaN; return Number.isFinite(x) ? x : null }
  const temp = n(m.temperatura), um = n(m.umidita), mm = n(m.pioggia_oggi), hpa = n(m.pressione), bagnato = (n(m.pioggia_ora) ?? 0) > 0, tipo = tipoCielo(cond)
  const cade = tipo === 'neve' ? 'snow' : tipo === 'pioggia' || bagnato ? 'rain' : null
  const nome = !w ? (cade ? 'Pioggia' : m.condizione ? 'Meteo non disponibile' : '') : cade === 'rain' && tipo !== 'pioggia' ? 'Pioggia' : nomeCielo(cond, pct)
  const nuvole = Math.round((cade ? Math.max(0.8, copertura(cond, pct)) : w ? copertura(cond, pct) : 0.3) * 20) / 20
  // Il vento: l'anemometro, altrimenti quello che la casa si aspetta (e lo dice).
  const punto = PUNTI.indexOf(leggi(m.vento_dir)?.state ?? ''), proprio = n(m.vento), prev = n(m.vento_prev), rot = Number(leggi(m.vento_prev_dir)?.attributes?.gradi), misurato = proprio != null
  const kmh = proprio ?? prev, da = misurato ? (punto >= 0 ? punto * 45 : null) : Number.isFinite(rot) ? ((rot % 360) + 360) % 360 : null, pre = misurato ? 'Vento' : 'Vento prev.'
  const f = (v, d) => v.toLocaleString('it-IT', { minimumFractionDigits: d, maximumFractionDigits: d })
  const vento = kmh == null ? 'Vento —' : kmh < 1 ? `${pre} calmo` : `${pre} ${f(kmh, 0)} km/h${da == null ? '' : ` ${ROSA[Math.round(da / 45) % 8]}`}`
  return {
    sole: { el: Math.round(el), az: Math.round(az) % 360, giorno, mezzogiorno: mezzo },
    testo: temp == null || !w ? nome : `${nome} ${f(temp, 0)}°`, prossimo: w ? prossimoCielo(adesso.getTime(), nome, ore) : null,
    nuvole, cade, nebbia: cond === 'fog', vento: kmh == null ? null : { kmh: Math.round(Math.max(0, kmh)), da: da == null ? 0 : Math.round(da / 5) * 5 },
    stazione: {
      vento, prev: !misurato, aria: `${temp == null ? '—' : `${f(temp, 1)}°`} · ${um == null ? '—' : `${f(um, 0)}%`} UR`, pressione: hpa == null ? '— hPa' : `${f(Math.round(hpa), 0)} hPa`,
      pioggia: `Pioggia ${mm == null ? '—' : f(mm, mm % 1 ? 1 : 0)} mm oggi`, temp: temp == null ? null : Math.round(temp), mm: mm == null ? null : Math.round(mm),
    },
  }
}

class PiantaDiorama extends HTMLElement {
  attese = new Map(); mandati = new Map(); quale = 'settimana'; sole = {}; ore = []; vie = []
  setConfig(c) {
    if (!c.diorama?.piani?.length) throw new Error('Manca il diorama')
    // Un piano può non avere ancora stanze, o una stanza non avere contorno.
    const vuoti = { avvisi: [], finestre: [], muri: [], porte: [], rampe: [] }
    c = { ...c, diorama: { ...c.diorama, piani: conTetto(c.diorama).piani.map(f => ({ ...vuoti, ...f, stanze: (f.stanze ?? []).map(s => ({ ...s, contorni: (s.contorni ?? []).filter(p => p.length > 2) })).filter(s => s.contorni.length) })) } }
    // Con pannelli diversi le misure di prima non valgono più.
    if (JSON.stringify(c.pannelli) !== JSON.stringify(this.c?.pannelli)) { this.sole = {}; this.ultimo = this.oggi = this.chiesto = this.modulo = null; this.muto = false }
    if (this.c?.meteo?.condizione !== c.meteo?.condizione) { this.disdici?.(); this.disdici = null; this.prev = null; this.ore = [] }
    this.c = { soglie: [18.5, 19, 20, 20.5], stanze: {}, accesi: [], finestre: [], strumenti: [], ...c }
    this.firma = null
    const con = i => c.diorama.piani[i].stanze.find(s => this.c.stanze[s.id]?.temperatura)
    // Dopo un nuovo rilievo il piano o la stanza scelti possono non esserci più.
    if (this.piano >= c.diorama.piani.length) this.piano = undefined
    if (this.stanza && !c.diorama.piani[this.piano]?.stanze.some(s => s.id === this.stanza)) this.stanza = undefined
    const primo = this.c.diorama.piani.findIndex(f => f.indice === 0)
    this.piano ??= primo < 0 ? c.diorama.piani.filter(f => !f.copertura).length - 1 : primo
    this.stanza ??= this.piano < 0 ? null : (con(this.piano) ?? c.diorama.piani[this.piano].stanze[0])?.id ?? null
    this.giu = null
    if (this._h) this.disegna()
  }
  set hass(h) { this._h = h; this.conferma(); this.leggiSole(); this.seguiPrevisioni(); const f = this.legge(); if (f !== this.firma) { this.firma = f; this.disegna() } }
  connectedCallback() { if (this.vie.length) this.avviaPunti(); this.oss = new ResizeObserver(() => { const s = this.clientWidth > 0 && this.clientWidth < 760; if (s !== this.stretto) { this.stretto = s; if (this._h) this.disegna() } }); this.oss.observe(this); for (const t of ['pointerup', 'pointercancel']) window.addEventListener(t, this.su, true) }
  disconnectedCallback() { this.fermaPunti(); this.disdici?.(); this.disdici = null; this.prev = null; this.oss?.disconnect(); for (const t of ['pointerup', 'pointercancel']) window.removeEventListener(t, this.su, true); this.lascia() }
  // Fra la pressione e il clic il disegno aspetta: se il tasto premuto venisse sostituito, il clic andrebbe perso.
  preme(e) { if (e.button) return; this.giu = e.pointerId; clearTimeout(this.molla); this.molla = setTimeout(() => this.lascia(), 10000) }
  su = e => { if (e.pointerId !== this.giu) return; clearTimeout(this.molla); if (e.type === 'pointercancel') this.lascia(); else this.molla = setTimeout(() => this.lascia(), 400) }
  lascia() { clearTimeout(this.molla); this.giu = null; if (this.rimandato) this.disegna() }
  getCardSize() { return 12 }
  getGridOptions() { return { columns: 'full' } }
  legge() {
    const e = [...Object.values(this.c.stanze).flatMap(s => [s.temperatura, s.umidita, s.clima, s.alone, ...(s.luci ?? [])]), ...this.c.accesi.map(a => a.entita), ...this.c.finestre.map(a => a.entita), ...this.c.strumenti.flatMap(s => [...Object.values(s.entita), s.comando?.entita]), this.c.pannelli?.potenza, this.c.esterna, 'sun.sun'].filter(Boolean)
    e.push(...Object.values(this.c.meteo ?? {}))
    // Il cielo e l'energia entrano nella firma già arrotondati: una lettura che si sposta di un soffio non ridisegna la casa.
    return e.map(x => { const s = this._h.states[x]; return s ? s.state + ['temperature', 'current_temperature', 'target_temp_low', 'target_temp_high', 'min_temp', 'max_temp', 'hvac_action'].map(a => s.attributes[a] ?? '').join() : '-' }).join('|') + '#' + JSON.stringify([this.cieloAdesso(), this.energiaOra()])
  }
  /// Il cielo di adesso, o null se `sun.sun` non risponde: allora la casa si disegna come prima.
  cieloAdesso() { return this._h ? cieloDi(e => this.stato(e) ?? null, this.c.meteo, new Date(), this.ore) : null }
  /// I kW di ciò che la plancia dichiara in `energia`, a un decimale.
  energiaOra() {
    const e = this.c.energia; if (!e) return null
    const k = id => { const v = inKw(this.stato(id)); return v == null ? null : Math.round(v * 10) / 10 }
    return { sole: k(e.sole), rete: k(e.rete), casa: k(e.casa), altra: k(e.altra), auto: k(e.auto) }
  }
  /// Le previsioni orarie: una sottoscrizione sola, in sola lettura, che si chiude con la scheda.
  seguiPrevisioni() {
    const id = this.c?.meteo?.condizione, h = this._h
    if (!id || this.prev || !h?.connection?.subscribeMessage) return
    this.prev = h.connection.subscribeMessage(ev => { this.ore = (ev.forecast ?? []).map(x => ({ at: Date.parse(x.datetime), condition: x.condition ?? '', clouds: x.cloud_coverage })).filter(x => Number.isFinite(x.at)); this.firma = null; if (this._h) this.disegna() }, { type: 'weather/subscribe_forecast', forecast_type: 'hourly', entity_id: id }).then(u => { this.disdici = u }, () => {})
  }
  stato(e) { const s = e && this._h.states[e]; return s && !['unavailable', 'unknown'].includes(s.state) ? s : null }
  valori(id) {
    const k = this.c.stanze[id] ?? {}, cl = this.stato(k.clima), t = this.stato(k.temperatura), u = this.stato(k.umidita)
    const n = v => v == null || v === '' || !Number.isFinite(Number(v)) ? null : Number(v), luci = (k.luci ?? []).map(e => ({ e, s: this.stato(e) }))
    return { k, t: n(t?.state) ?? (k.temperatura ? null : n(cl?.attributes.current_temperature)), u: n(u?.state), cl, luci, accesa: luci.some(l => l.s?.state === 'on'), alone: this.stato(k.alone)?.state === 'on' }
  }
  nome(s) { return this.c.stanze[s.id]?.nome ?? s.nome }
  livello(f, i, y) {
    const luce = this.luce
    if (f.copertura) return `<g class="liv" ${i === this.piano ? '' : `data-p="${i}"`} transform="translate(0 ${y})">${this.tetto()}${this.moduli(i === this.piano)}</g>`
    // Finestre illuminate solo se in quel piano una luce è davvero accesa.
    const illuminato = f.stanze.some(s => this.valori(s.id).accesa)
    const aperto = i === this.piano, alto = aperto ? TAGLIO : H, fondo = [], sopra = [], nomi = []
    for (const s of f.stanze) for (const c of s.contorni) fondo.push(`<polygon points="${punti(c, -0.22)}" fill="${luce?.soletta ?? '#8d9bb3'}" stroke="${luce?.soletta ?? '#8d9bb3'}" stroke-width="7" stroke-linejoin="round"/>`)
    for (const s of f.stanze) {
      const v = this.valori(s.id), q = tono(v.t, this.c.soglie), base = q == null ? (s.allAperto ? '#dfeed6' : VUOTA) : COLORI[q], col = luce ? luce.stanza(base, v.accesa) : base
      const scelta = s.id === this.stanza, forme = s.contorni.map(c => `<polygon class="st${scelta ? ' on' : ''}" points="${punti(c)}" fill="${col}"/>`).join('')
      fondo.push(aperto ? `<g class="sta" data-s="${esc(s.id)}" tabindex="0" role="button" aria-pressed="${scelta}" aria-label="${esc(this.nome(s))}${v.t == null ? '' : ` ${num(v.t)}°`}">${forme}</g>` : forme)
      const p = this.centro(s)
      if (aperto && v.accesa) fondo.push(`<circle cx="${p[0]}" cy="${p[1]}" r="60" fill="url(#ambra)" pointer-events="none"/>`)
      if (aperto && v.alone) fondo.push(`<circle cx="${p[0]}" cy="${p[1]}" r="60" fill="url(#blu)" pointer-events="none"/>`)
      if (aperto && (s.mq > 8 || this.c.stanze[s.id])) nomi.push(`<text x="${p[0]}" y="${p[1] + 5}">${esc(this.nome(s))}${v.t == null ? '' : ` <tspan>${num(v.t)}°</tspan>`}</text>`)
    }
    if (aperto) for (const r of f.rampe) { const [a, b, c, d] = r; for (let k = 0; k < 10; k++) { const m = (p, q) => [p[0] + (q[0] - p[0]) * k / 9, p[1] + (q[1] - p[1]) * k / 9]; fondo.push(`<polyline points="${punti([m(a, d), m(b, c)])}" stroke="#6b7890" stroke-width="1.6"/>`) } }
    // Sotto un tetto i muri arrivano alla falda, e un muro che passa sotto il colmo ha la punta.
    const falde = !aperto && this.c.diorama.tetto?.piano === f.indice ? this.c.diorama.tetto.facce : null
    const sagoma = l => { const p = [0, 0.25, 0.5, 0.75, 1].concat(falde.flatMap(g => g.flatMap(q => [0, 1].map(k => l[k] === l[k + 2] ? 0 : (q[k] - l[k]) / (l[k + 2] - l[k]))).filter(t => t > 0 && t < 1))).sort((a, b) => a - b).map(t => [l[0] + (l[2] - l[0]) * t, l[1] + (l[3] - l[1]) * t]); return `<polygon points="${punti([p[0], p.at(-1)])} ${p.reverse().map(q => iso(q, sulTetto(falde, q) ?? H).map(v => v.toFixed(1)).join()).join(' ')}" fill="${luce ? luce.muro(l) : Math.abs(l[0] - l[2]) < Math.abs(l[1] - l[3]) ? '#e4e8f0' : '#cfd6e3'}" stroke="${luce?.linea ?? '#8b98af'}" stroke-width=".7"/>` }
    const lato = (l, da, a, riempi, opaco, tratto = '') => { const p = [l[0], l[1]], q = [l[2], l[3]]; return `<polygon points="${punti([p, q], da)} ${punti([q, p], a)}" fill="${riempi}" fill-opacity="${opaco}" ${tratto}/>` }
    // Un muro lungo y guarda a destra, uno lungo x a sinistra: due toni danno il volume.
    for (const l of f.muri) if (falde) sopra.push([l[0] + l[1] + l[2] + l[3], sagoma(l)]); else { const ombra = luce ? luce.muro(l) : Math.abs(l[0] - l[2]) < Math.abs(l[1] - l[3]) ? '#e4e8f0' : '#cfd6e3'; sopra.push([l[0] + l[1] + l[2] + l[3], lato(l, 0, alto, ombra, aperto ? 0.42 : 1, 'stroke="#8b98af" stroke-width=".7"') + (aperto ? `<polyline points="${punti([[l[0], l[1]], [l[2], l[3]]], alto)}" stroke="#fff" stroke-width="3" stroke-linecap="round"/>` : '')]) }
    // Una finestra vicino alla gronda si ferma sotto la falda.
    const cima = l => falde ? Math.min(2.1, ...[[l[0], l[1]], [l[2], l[3]]].map(q => (sulTetto(falde, q) ?? H) - 0.1)) : 2.1
    // Con il cielo di adesso una finestra è accesa solo se lo è la luce della sua stanza, e di sera spicca.
    const delle = luce ? stanzeDelleFinestre(f) : null
    f.finestre.forEach((l, n) => { if (aperto || cima(l) > 0.4) sopra.push([l[0] + l[1] + l[2] + l[3] + 0.02, lato(l, aperto ? 0.3 : Math.min(0.9, cima(l) - 0.6), aperto ? alto : cima(l), luce ? luce.vetro(l, delle[n] != null && this.valori(delle[n]).accesa).fill : illuminato ? '#ffd772' : this.notte ? '#2b3a55' : '#4c8fd6', 0.85)]) })
    for (const l of f.porte) sopra.push([l[0] + l[1] + l[2] + l[3] + 0.02, lato(l, 0, aperto ? alto : cima(l), '#a8733f', aperto ? 0.5 : 0.9)])
    sopra.sort((a, b) => a[0] - b[0])
    const tetto = aperto || falde ? '' : f.stanze.flatMap(s => s.contorni).map(c => `<polygon points="${punti(c, H)}" fill="${luce?.tetto ?? '#eef1f6'}" stroke="${luce?.tetto ?? '#eef1f6'}" stroke-width="5" stroke-linejoin="round"/>`).join('')
    return `<g class="liv" ${aperto ? '' : `data-p="${i}"`}${!aperto && this.c.dintorni && i < this.terra ? ' opacity=".55"' : ''} transform="translate(0 ${y})">${fondo.join('')}<g pointer-events="none">${sopra.map(x => x[1]).join('')}</g>${tetto}<g class="nomi">${nomi.join('')}</g></g>`
  }
  /// Il terreno attorno alla casa, come sulla mappa: verde, acqua, strade e giardino; sfuma verso il panorama.
  terreno(y) {
    const m = this.c.dintorni; if (!m) return ''
    const T = (k, d) => this.luce?.terre[k] ?? d
    const pt = p => p.map(q => q.join()).join(' '), linea = (v, col, piu = 0) => v.map(s => s.w ? `<polyline points="${pt(s.p)}" stroke="${col}" stroke-width="${s.w + piu}"/>` : piu ? '' : `<polygon points="${pt(s.p)}" fill="${col}"/>`).join('')
    // Si disegna in metri: la prospettiva parallela è una sola matrice.
    return `<g class="terra" transform="translate(0 ${y}) matrix(${[0.866, 0.5, -0.866, 0.5].map(v => v * S).join(' ')} 0 0)" pointer-events="none" stroke-linecap="round" stroke-linejoin="round" mask="url(#sfuma)"><circle cx="${TERRA.x}" cy="${TERRA.y}" r="${TERRA.r}" fill="${T('prato', '#8fae78')}"/>${m.verde.map(v => `<polygon points="${pt(v.p)}" fill="${v.bosco ? T('bosco', '#5f8752') : T('verde', '#86aa6c')}"/>`).join('')}${linea(m.acqua, T('acqua', '#6ea7cf'))}${linea(m.strade, T('cordolo', '#b9b3a6'), 0.8)}${linea(m.strade, T('strada', '#e9e5da'))}${m.confini.map(c => c.tipo === 'giardino' ? `<polygon points="${pt(c.p)}" fill="${T('giardino', '#6fa350')}"/>` : `<polygon points="${pt(c.p)}" stroke="#fff" stroke-width=".18" stroke-dasharray=".7 .5"/>`).join('')}</g>`
  }
  /// Le case vicine: volumi semplici, senza finestre né tetto, perché non si conoscono. Di quelle davanti resta la pianta a terra: in piedi coprirebbero la casa.
  vicine(y) {
    const m = this.c.dintorni; if (!m) return ''
    const v = m.case.map(c => { const q = [0, 1].map(k => c.p.reduce((s, p) => s + p[k], 0) / c.p.length); return { ...c, q, d: q[0] + q[1] } }).filter(c => Math.hypot(c.q[0] - TERRA.x, c.q[1] - TERRA.y) < TERRA.r * 0.85).sort((a, b) => a.d - b.d)
    return `<g class="vicine" transform="translate(0 ${y})" pointer-events="none">${v.map(({ p, h, d }) => {
      if (d > 0) h = 0.3
      const giro = Math.sign(p.reduce((t, a, i) => { const b = p[(i + 1) % p.length]; return t + a[0] * b[1] - b[0] * a[1] }, 0)) || 1
      // Si vedono solo le facciate rivolte verso chi guarda, cioè verso x e y crescenti.
      const muri = p.map((a, i) => [a, p[(i + 1) % p.length]]).filter(([a, b]) => ((b[1] - a[1]) - (b[0] - a[0])) * giro > 0).map(([a, b]) => `<polygon points="${punti([a, b])} ${punti([b, a], h)}" fill="${Math.abs(a[0] - b[0]) < Math.abs(a[1] - b[1]) ? this.luce?.terre.viciniD ?? '#d9d6cf' : this.luce?.terre.viciniS ?? '#c3c0ba'}"/>`).join('')
      return `${muri}<polygon points="${punti(p, h)}" fill="${this.luce?.terre.cimaV ?? '#b5a99e'}" stroke="${this.luce?.terre.lineaV ?? '#8f8277'}" stroke-width=".8"/>`
    }).join('')}</g>`
  }
  /// Le falde del tetto, dalle misure dell'ultimo piano; le righe seguono la pendenza.
  tetto() {
    const t = this.c.diorama.tetto
    return t.facce.map(p => ({ p, d: p.reduce((s, q) => s + q[0] + q[1], 0) / p.length })).sort((a, b) => a.d - b.d).map(({ p }) => {
      const su = q => iso(q, q[2]), pt = p.map(q => su(q).map(v => v.toFixed(1)).join()).join(' '), giu = p.map(q => su([q[0], q[1], q[2] - 0.18]).map(v => v.toFixed(1)).join()).join(' ')
      // Il lato in piano è la gronda o il colmo; le righe vanno da uno all'altro.
      const k = Math.abs(p[0][2] - p[1][2]) < Math.abs(p[1][2] - p[2][2]) ? 0 : 1, [a, b, c, d] = [0, 1, 2, 3].map(i => su(p[(i + k) % 4])), n = Math.round(Math.hypot(p[k][0] - p[k + 1][0], p[k][1] - p[k + 1][1]) / 0.6), tra = (u, v, i) => u.map((w, j) => (w + (v[j] - w) * i / n).toFixed(1)).join()
      const righe = Array.from({ length: Math.max(0, n - 1) }, (_, i) => `M${tra(a, b, i + 1)}L${tra(d, c, i + 1)}`).join('')
      // Verso chi guarda è in luce, dall'altra parte in ombra.
      const alto = p.reduce((m, q) => q[2] > m[2] ? q : m), basso = p.reduce((m, q) => q[2] < m[2] ? q : m), luce = basso[0] + basso[1] > alto[0] + alto[1]
      return `<polygon points="${giu}" fill="#6d4a3b"/><polygon points="${pt}" fill="${this.luce ? this.luce.falda(p) : luce ? '#b4694c' : '#94533b'}" stroke="#6d4a3b" stroke-width="1.2" stroke-linejoin="round"/><path d="${righe}" stroke="#6d3a28" stroke-opacity=".35" stroke-width="1"/>`
    }).join('')
  }
  /// I pannelli sulla loro falda, colorati secondo ciò che hanno prodotto nel periodo scelto. Si toccano quando il tetto è aperto.
  moduli(aperto) {
    const m = this.c.pannelli?.moduli ?? [], { valori, medio } = this.prodotto()
    return `<g class="mod" aria-hidden="true">${m.map(({ nome, p }) => `<polygon ${aperto ? `data-m="${esc(nome)}" class="${nome === this.modulo ? 'on' : ''}"` : ''} points="${p.map(q => iso(q, q[2]).map(v => v.toFixed(1)).join()).join(' ')}" fill="${valori[nome] == null && this.luce ? this.luce.pannello : tinta(valori[nome], medio)}"/>`).join('')}</g>`
  }
  prodotto() { const v = this.sole[this.quale]?.valori ?? {}; return { valori: v, medio: mediano(Object.values(v)) } }
  /// L'energia dei pannelli sta nelle statistiche di Home Assistant, non negli stati: si chiede ogni dieci minuti e quando si cambia periodo.
  async leggiSole(subito) {
    const c = this.c?.pannelli, h = this._h, m = c?.moduli.filter(x => x.serie) ?? [], mezzanotte = new Date(); mezzanotte.setHours(0, 0, 0, 0)
    // Con un giorno nuovo si rilegge subito.
    if (!c || !h?.callWS || this.chiede || (!subito && this.chiesto > +mezzanotte && Date.now() - this.chiesto < 6e5)) return
    this.chiede = true; if (!subito) this.chiesto = Date.now(); const quale = this.quale; let nuovo = {}
    const leggi = (serie, da, period) => h.callWS({ type: 'recorder/statistics_during_period', start_time: da.toISOString(), period, statistic_ids: serie, types: ['change'], units: { energy: 'kWh' } })
    try {
      if (c.energia && !subito) { const r = (await leggi([c.energia], mezzanotte, '5minute'))[c.energia]; nuovo.oggi = r?.length ? { giorno: +mezzanotte, kwh: r.reduce((t, x) => t + (x.change ?? 0), 0) } : null }
      if (m.length) {
        let ultimo = subito ? this.ultimo : 0
        // Un pannello può essersi fermato e gli altri no: l'ultima misura si cerca in tutti, prima da vicino.
        for (const giorni of [14, 400]) if (!ultimo) { const da = new Date(mezzanotte); da.setDate(da.getDate() - giorni); ultimo = Math.max(0, ...Object.values(await leggi(m.map(x => x.serie), da, 'day')).flat().map(x => x.start)) }
        nuovo.ultimo = ultimo
        if (ultimo) {
          const t = periodo(ultimo, quale, Date.now()), r = await leggi(m.map(x => x.serie), t.da, 'day'), primo = Math.min(...Object.values(r).flat().map(x => x.start))
          // Le misure possono cominciare a metà del periodo.
          if (primo > +t.da && Number.isFinite(primo)) t.da = new Date(primo)
          // I periodi letti prima si rifanno quando servono. Chi non ha misure nel periodo non ha prodotto zero: non si sa.
          nuovo.sole = { ...(subito ? this.sole : {}), [quale]: { ...t, valori: Object.fromEntries(m.filter(x => r[x.serie]?.some(y => y.change != null)).map(x => [x.nome, r[x.serie].reduce((s, y) => s + (y.change ?? 0), 0)])) } }
        } else nuovo.sole = {}
      }
      nuovo.muto = false
    } catch { nuovo = { muto: true } }
    this.chiede = false
    if (this.c.pannelli !== c) return this.leggiSole()
    // Dopo un errore si riprova fra un minuto, non fra dieci.
    if (nuovo.muto) this.chiesto = Date.now() - 54e4
    Object.assign(this, nuovo); this.disegna(); if (!nuovo.muto && this.quale !== quale && !this.sole[this.quale]) this.leggiSole(true)
  }
  /// Il riquadro del tetto: quanto produce, e i pannelli visti di fronte come nel portale dell'impianto.
  riquadroTetto() {
    const c = this.c.pannelli, t = this.c.diorama.tetto, falde = `${t.pendenze.length > 1 ? 'Falde inclinate' : 'Falda inclinata'} di ${[...new Set(t.pendenze.map(g => `${num(g, 0)}°`))].join(' e ')}`
    if (!c) return `<div class="t"><small>Selezionato</small><h2>Tetto</h2><p>${falde}. Nessun pannello indicato.</p></div>`
    const w = this.stato(c.potenza), { valori, medio } = this.prodotto(), s = this.sole[this.quale], g = d => d.toLocaleDateString('it-IT', { day: 'numeric', month: 'long' }), tot = Object.values(valori).reduce((a, b) => a + b, 0), kwh = v => num(v, v < 10 ? 1 : 0)
    const [L, A] = c.falda, S1 = 100, scelto = c.moduli.find(m => m.nome === this.modulo), v = scelto && valori[scelto.nome], q = medio > 0 && v != null ? Math.round((v / medio - 1) * 100) : null
    const pianta = `<svg class="tegole" viewBox="0 0 ${L * S1} ${A * S1}">${c.moduli.map(m => { const [x, y, l, h] = m.r.map(k => k * S1), k = valori[m.nome]; return `<g data-m="${esc(m.nome)}" class="${m.nome === this.modulo ? 'on' : ''}" tabindex="0" role="button" aria-pressed="${m.nome === this.modulo}" aria-label="Pannello ${esc(m.nome)}: ${k == null ? 'nessuna misura' : `${kwh(k)} kWh`}"><rect x="${x.toFixed(0)}" y="${y.toFixed(0)}" width="${l.toFixed(0)}" height="${h.toFixed(0)}" rx="4" fill="${tinta(k, medio)}"/><text x="${(x + l / 2).toFixed(0)}" y="${(y + h / 2 + (h > l ? 6 : 0)).toFixed(0)}">${k == null ? '–' : kwh(k)}</text><text class="nm" x="${(x + l / 2).toFixed(0)}" y="${(y + h - 10).toFixed(0)}">${esc(m.nome)}</text></g>` }).join('')}</svg>`
    const dice = scelto ? `<b>Pannello ${esc(scelto.nome)}</b>: ${v == null ? 'nessuna misura' : `${num(v)} kWh${q == null ? '' : q ? `, ${Math.abs(q)}% ${q > 0 ? 'più' : 'meno'} degli altri` : ', come gli altri'}`}` : s ? `Tutti i pannelli: ${num(tot, 0)} kWh. Tocca un pannello.` : ''
    const quando = s ? `${+s.da === +s.a ? g(s.a) : `${g(s.da)} – ${g(s.a)}`}, in kWh${s.fermi ? '. Le misure dei singoli pannelli si fermano lì' : ''}` : this.chiede ? 'Leggo le misure…' : this.muto ? 'Le misure dei pannelli non rispondono.' : 'Nessuna misura dei singoli pannelli.'
    return `<div class="t"><small>Selezionato · ${falde.toLowerCase()}</small><h2>Tetto</h2>${w ? `<div class="g">${esc(quanto(w))}<small>adesso</small></div>` : '<p>L\'inverter non risponde</p>'}${this.oggi?.giorno === new Date().setHours(0, 0, 0, 0) ? `<small>${num(this.oggi.kwh)} kWh oggi</small>` : ''}</div>
      <div class="t"><h3>${c.moduli.length} pannelli verso ${VERSI[Math.round(c.verso / 45) % 8]}</h3><div class="chi" role="group" aria-label="Periodo">${Object.entries(PERIODI).map(([k, [n]]) => `<button data-q="${k}" aria-pressed="${k === this.quale}">${n}</button>`).join('')}</div><p class="${s?.fermi ? 'fermi' : ''}">${quando}</p>${pianta}<p aria-live="polite">${dice}</p></div>`
  }
  /// Il punto in cui si scrive il nome di una stanza.
  centro(s) { return iso(interno(s.contorni.reduce((a, b) => this.area(b) > this.area(a) ? b : a))) }
  /// Gli strumenti di un piano con ciò che segnano: servono al disegno e all'elenco.
  letti(i) {
    return this.c.strumenti.filter(s => s.piano === i).map(s => { const r = misura(lette(s), e => this.stato(e), v => this._h.formatEntityState?.(v) ?? String(v.state)); return { s, m: r?.testo ?? null, e: r?.entita ?? Object.values(s.entita)[0] ?? '' } })
  }
  /// I cartellini del piano aperto: dicono sempre di chi parlano, e nessuno ne copre un altro né il nome di una stanza.
  cartelli(i) {
    const corto = (t, n) => t.length > n ? t.slice(0, n - 1).trimEnd() + '…' : t
    const v = this.letti(i).map(({ s, m, e }) => {
      const [x, y] = iso([s.x, s.y], s.h), numero = m != null && /^-?\d/.test(m), rete = Object.keys(s.entita).join() === 'rete', n = corto(s.nome, 16)
      // Chi è solo in rete ha il nome e basta: se manca è grigio.
      const t = m == null ? `${n} ?` : this.stretto && numero ? m : rete ? n : `${n} ${m}`
      return { s, m, e, t, x, y, y0: iso([s.x, s.y])[1], w: 16 + t.length * 7, largo: 16 + Math.max(t.length, n.length + (rete ? 2 : 8)) * 7 }
    })
    const nomi = this.c.diorama.piani[i].stanze.filter(s => s.mq > 8 || this.c.stanze[s.id]).map(s => { const p = this.centro(s), [lettera, gradi, h] = this.stretto ? [11.5, 63, 13] : [8, 44, 9], w = this.nome(s).length * lettera + (this.c.stanze[s.id]?.temperatura || this.valori(s.id).t != null ? gradi : 0); return [p[0] - w / 2, p[1] - h, p[0] + w / 2, p[1] + h] })
    // Il posto si calcola sul testo più lungo che può comparire: quando cambia un valore il disegno non si muove.
    const posti = disponi(v.map(c => ({ ...c, w: c.largo })), [...nomi, ...v.map(c => [c.x - 7, c.y - 7, c.x + 7, c.y + 7])]); return v.map((c, k) => ({ ...c, posto: posti[k] }))
  }
  /// Gli strumenti che l'utente ha messo in casa: un'asta dal pavimento, un punto alla loro altezza, il nome e la misura. Toccandoli si apre la loro scheda.
  strumenti(v) {
    const n = k => k.toFixed(1), aste = v.map(c => `<path d="M${n(c.x)} ${n(c.y0)}V${n(c.y)}L${n(Math.min(c.posto.x + c.w / 2 - 8, Math.max(c.posto.x - c.w / 2 + 8, c.x)))} ${n(c.posto.y + 10)}"/>`).join('')
    return `<g class="aste" pointer-events="none">${aste}</g>` + v.map(c => `<g class="str${c.m == null || c.m === 'assente' ? ' muto' : ''}" data-e="${esc(c.e)}" data-id="${esc(c.s.id)}" tabindex="0" role="button" aria-label="${esc(c.s.nome)}: ${esc(c.m ?? 'non risponde')}"><title>${esc(c.s.nome)}: ${esc(c.m ?? 'non risponde')}</title><circle cx="${n(c.x)}" cy="${n(c.y)}" r="6"/><rect x="${n(c.posto.x - c.w / 2)}" y="${n(c.posto.y - 10)}" width="${c.w}" height="20" rx="10"/><text x="${n(c.posto.x)}" y="${n(c.posto.y + 4)}">${esc(c.t)}</text></g>`).join('')
  }
  area(c) { return Math.abs(c.reduce((t, a, i) => { const b = c[(i + 1) % c.length]; return t + a[0] * b[1] - b[0] * a[1] }, 0)) / 2 }
  disegna() {
    if (this.giu != null) { this.rimandato = true; return }
    this.rimandato = false
    const { diorama: d, soglie } = this.c
    this.notte = this._h.states['sun.sun']?.state === 'below_horizon'
    // Il cielo di adesso e la luce che ne viene: senza `sun.sun` restano null e tutto si disegna come prima.
    const cielo = this.cielo = this.cieloAdesso(), tp = d.piani.findIndex(f => f.copertura) - 1, luce = this.luce = cielo ? luceDi(d, { ...cielo, pannelli: this.c.pannelli }, tp) : null
    // Un piano senza stanze non ha misure sue: prende quelle della casa, mai minimi e massimi di niente.
    const grezzi = d.piani.map(f => f.copertura ? d.tetto.facce.flat().map(p => iso(p, p[2])) : f.stanze.flatMap(s => s.contorni.flat()).map(p => iso(p))), casa = grezzi.flat(), tutti = grezzi.map((p, i) => d.piani[i].copertura ? p.map(([x, y]) => [x, y + H * S]) : p.length ? p : casa.length ? casa : [[-150, -90], [150, 90]]), xs = tutti.flat().map(p => p[0])
    // Uno strumento in giardino sta fuori dalle stanze: anche lui deve entrare nel disegno, con il suo cartellino.
    const cartelli = this.piano >= 0 ? this.cartelli(this.piano) : []
    for (const { posto: p, largo: w, y0 } of cartelli) { tutti[this.piano] = [...tutti[this.piano], [p.x - w / 2, p.y - 10 + H * S], [p.x + w / 2, y0]]; xs.push(p.x - w / 2, p.x + w / 2) }
    // Il tetto poggia sull'ultimo piano, non un piano più su: per alzarlo serve tutto lo spazio.
    const sopra = this.piano >= 0 ? grezzi.slice(this.piano + 1).flatMap((v, k) => d.piani[this.piano + 1 + k].copertura && k === 0 ? v.map(([x, y]) => [x, y + PIANO]) : v) : [], qui = grezzi[this.piano] ?? []
    const cx = (Math.min(...xs) + Math.max(...xs)) / 2, cima = sopra.length && qui.length ? Math.max(...sopra.map(p => p[1])) - Math.min(...qui.map(p => p[1])) : 0
    const q = quote(d.piani.length, this.piano, Math.max(0, Math.round(cima - PIANO + 14))).map((v, i) => d.piani[i].copertura ? v + PIANO : v)
    const alto = Math.min(...tutti.map((p, i) => Math.min(...p.map(v => v[1])) + q[i])) - H * S - 20, basso = Math.max(...tutti.map((p, i) => Math.max(...p.map(v => v[1])) + q[i])) + 30
    const w = Math.max(...xs) - Math.min(...xs) + (this.stretto ? 50 : 380), x0 = cx - w / 2 - (this.stretto ? 0 : 95), terra = d.piani.findIndex(f => f.indice === Math.min(0, ...d.piani.filter(g => !/cantin|interrat|seminterrat|sotterran/i.test(g.nome)).map(g => g.indice)))
    this.terra = terra
    const [px, py] = [xs, tutti[Math.max(0, terra)].map(p => p[1])].map(v => (Math.min(...v) + Math.max(...v)) / 2)
    const at = (g, p, z = 0) => { const [x, y] = iso(p, z); return XY(x, y + q[g]) }
    const suolo = q[Math.max(0, terra)] + 6, prato = `<ellipse cx="${px}" cy="${py + q[Math.max(0, terra)] + 6}" rx="${w * 0.4}" ry="${w * 0.22}" fill="url(#prato)" pointer-events="none"/>`
    const gradi = f => { if (f.copertura) { const w = this.stato(this.c.pannelli?.potenza); return w ? quanto(w) : '' } const t = f.stanze.map(s => this.valori(s.id).t).filter(v => v != null); return t.length ? `${num(Math.min(...t))}°${t.length > 1 ? `–${num(Math.max(...t))}°` : ''}` : '' }
    const nomePiano = f => esc(this.c.piani?.[f.indice] ?? f.nome)
    const pulsanti = this.stretto ? `<div class="piani">${d.piani.map((f, i) => `<button class="${i === this.piano ? 'on' : ''}" data-p="${i}" aria-pressed="${i === this.piano}"><b>${nomePiano(f)}</b><span>${esc(gradi(f) || f.avvisi[0] || '')}</span></button>`).reverse().join('')}</div>` : ''
    const etichette = this.stretto ? '' : d.piani.map((f, i) => {
      const y = q[i] - (f.copertura ? PIANO : 0) + Math.max(...tutti[f.copertura ? i - 1 : i].map(p => p[1])) / 6 - 14, media = gradi(f)
      return `<g class="et${i === this.piano ? ' on' : ''}" data-p="${i}" tabindex="0" role="button" aria-pressed="${i === this.piano}" transform="translate(${x0 + 8} ${y})"><rect width="172" height="${f.avvisi.length ? 56 : 42}" rx="18"/><text x="14" y="26">${nomePiano(f)}</text><text class="gr" x="160" y="26" text-anchor="end">${media}</text>${f.avvisi.length ? `<text class="av" x="14" y="45">${esc(f.avvisi[0])}</text>` : ''}</g>`
    }).join('')
    const n = d.nord == null ? '' : (() => { const a = (d.nord - 90) * Math.PI / 180, v = [Math.cos(a), Math.sin(a)], p = iso(v), l = Math.hypot(...p), g = Math.atan2(p[1], p[0]) * 180 / Math.PI + 90; return `<g transform="translate(${x0 + w - 48} ${alto + 50})"><circle r="30" fill="#fff" fill-opacity=".85"/><path transform="rotate(${g.toFixed(1)})" d="M0-20L8 9L0 4L-8 9Z" fill="#d9372b"/><text class="n" x="${(p[0] / l * 42).toFixed(0)}" y="${(p[1] / l * 42 + 5).toFixed(0)}">N</text></g>` })()
    // Il sole, il palo, la stazione e l'energia: nello spazio del disegno, a sinistra della casa dove le etichette dei piani lasciano un margine.
    let scenaCielo = '', energiaSvg = ''; this.vie = []
    if (luce) {
      const hw = Math.max(...xs) - Math.min(...xs), box = { cx, hw, alto, hv: basso - alto }, base = py + q[Math.max(0, terra)] + 6, aperto = this.piano
      const palo = { x: x0 + 232, y: base + 34, top: base - 130 }, fondo = tp >= 0 ? tp : d.piani.reduce((m, f, i) => f.stanze.length && !f.copertura ? i : m, 0)
      const cc = { ...cielo, pannelli: this.c.pannelli }, soloSole = this.stretto
      scenaCielo = soleSvg(cc, luce.L, tp >= 0 && aperto === tp + 1, box)
      if (!soloSole) {
        scenaCielo += paloSvg(luce.L, filo(d, at, palo, fondo), palo)
      }
      if (!soloSole && this.c.meteo) {
        const sx = Math.max(x0 + 200, cx - hw * 0.52), sy = basso - 38, k = 0.72, riga = (t, i) => `<text class="stz" x="${(sx + 52 * k).toFixed(0)}" y="${(sy - 130 * k + i * 17).toFixed(0)}">${esc(t)}</text>`
        scenaCielo += `<g class="stazione" aria-hidden="true"><g transform="translate(${sx} ${sy}) scale(${k})">${stazioneSvg(cielo, nord(d), { x: 0, y: 0, top: -186 })}</g>${[cielo.stazione.vento, cielo.stazione.aria, cielo.stazione.pressione, cielo.stazione.pioggia].map(riga).join('')}</g>`
      }
      const en = this.energiaOra()
      if (en && !soloSole) {
        const dir = en.rete == null ? 'unknown' : en.rete < -0.05 ? 'export' : en.rete > 0.05 ? 'import' : 'idle', dove = vieEnergia(d, cc, at, aperto, tp, palo, box)
        const flussi = {
          rete: { ...particelle(dir === 'import' ? en.rete : dir === 'export' ? -en.rete : dir === 'idle' ? 0 : null), indietro: dir === 'import', colore: dir === 'import' ? '#ff7a45' : '#4d9bff' },
          sole: { ...particelle(en.sole != null && en.sole < 0.02 ? 0 : en.sole), indietro: false, colore: '#f5a623' },
          auto: { ...particelle(en.auto), indietro: false, colore: '#e8ecff' }, altra: { ...particelle(en.altra), indietro: false, colore: '#a98bff' },
        }
        const sulTetto = tp >= 0 && aperto === tp + 1, strade = Object.entries(dove.vie).filter(([id]) => flussi[id]), corse = []
        for (const [id, v] of strade) { const f = flussi[id]; if (f.attivo) corse.push({ id, traccia: traccia(v), n: Math.min(6, f.n), ms: f.ms, indietro: f.indietro, colore: f.colore }) }
        if (flussi.sole.attivo) dove.gocce.forEach(v => corse.push({ id: 'goccia', traccia: traccia(v), n: Math.max(1, Math.min(3, Math.ceil(flussi.sole.n / 4))) * (dove.gocce.length > 1 ? 1 : 2), ms: flussi.sole.ms, indietro: false, colore: '#ffd23f', goccia: true }))
        this.vie = corse
        const pillola = (pt, testo, colore) => { const w = Math.round(testo.length * 7.4 + 22); return `<g class="en"><rect x="${(pt.x - w / 2).toFixed(0)}" y="${(pt.y - 12).toFixed(0)}" width="${w}" height="24" rx="12" fill="${colore}"/><text x="${pt.x.toFixed(0)}" y="${(pt.y + 4.5).toFixed(0)}">${esc(testo)}</text></g>` }
        const kw = v => `${num(v, 1)} kW`, tag = []
        const et = dove.etichette
        if (et.rete) tag.push(pillola(et.rete, dir === 'unknown' ? 'Contatore rete: nessun dato' : dir === 'idle' ? 'Rete ferma' : `${dir === 'export' ? 'Alla rete' : 'Dalla rete'} ${kw(Math.abs(en.rete))}`, dir === 'import' ? '#b0410f' : dir === 'export' ? '#1f5fbf' : '#4a5568'))
        if (sulTetto && en.casa != null && et.casa) tag.push(pillola(et.casa, `Casa ${kw(en.casa)}`, '#10151f'))
        if (sulTetto && en.altra != null && et.altra) tag.push(pillola(et.altra, `Altra unità ${kw(en.altra)}`, '#5b3fb8'))
        if (sulTetto && en.auto != null && et.auto) tag.push(pillola(et.auto, `Auto ${kw(en.auto)}`, '#4a5568'))
        energiaSvg = `<g class="vie" fill="none" stroke-linecap="round" aria-hidden="true">${strade.filter(([id]) => flussi[id].attivo || sulTetto).map(([id, v]) => `<path d="${percorso(v)}" stroke="${flussi[id].attivo ? flussi[id].colore : '#e8ecff'}" stroke-opacity="${flussi[id].attivo ? 0.8 : 0.3}" stroke-width="${flussi[id].attivo ? 4 : 2}"${flussi[id].attivo ? '' : ' stroke-dasharray="3 9"'}/>`).join('')}</g><g class="punti" aria-hidden="true">${corse.flatMap(r => Array.from({ length: r.n }, () => `<circle r="6" fill="${r.colore}" stroke="#fff" stroke-width="2.5" transform="translate(-99 -99)"/>`)).join('')}</g><g aria-hidden="true">${tag.join('')}</g>`
      }
    }
    // La struttura resta e cambia solo ciò che è diverso: così si conservano scorrimento, fuoco e panorama.
    const r = this.shadowRoot ?? this.struttura(), a = r.activeElement, visto = a?.matches(':focus-visible'), dove = a?.closest('.scena,.sc,.el') ?? r, metti = (sel, t) => { const e = r.querySelector(sel); if (e.testo !== t) e.innerHTML = e.testo = t }
    r.querySelector('ha-card').className = `${this.notte ? 'notte ' : ''}${this.stretto ? 'stretto' : ''}`
    if (this.sfondo !== this.c.panorama) { this.sfondo = this.c.panorama; r.querySelector('.cielo').style.backgroundImage = this.sfondo ? `url("${encodeURI(this.sfondo)}")` : '' }
    metti('.scena', `<div class="leg">${[`<${num(soglie[0])}°`, `<${num(soglie[1], 0)}°`, `<${num(soglie[2], 0)}°`, `<${num(soglie[3])}°`, `≥${num(soglie[3])}°`].map((t, i) => `<i style="background:${COLORI[i]}">${esc(t)}</i>`).join('')}</div>${pulsanti}
      <svg viewBox="${x0.toFixed(0)} ${alto.toFixed(0)} ${w.toFixed(0)} ${(basso - alto).toFixed(0)}" fill="none"><defs><radialGradient id="ambra"><stop stop-color="#ffb300" stop-opacity=".9"/><stop offset="1" stop-color="#ffb300" stop-opacity="0"/></radialGradient><radialGradient id="blu"><stop stop-color="#3b82f6" stop-opacity=".75"/><stop offset="1" stop-color="#3b82f6" stop-opacity="0"/></radialGradient><radialGradient id="svanisce"><stop offset=".62" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>${this.c.dintorni ? `<mask id="sfuma" maskUnits="userSpaceOnUse" x="${TERRA.x - TERRA.r}" y="${TERRA.y - TERRA.r}" width="${2 * TERRA.r}" height="${2 * TERRA.r}"><circle cx="${TERRA.x}" cy="${TERRA.y}" r="${TERRA.r}" fill="url(#svanisce)"/></mask>` : ''}${this.c.dintorni ? `<mask id="sfumaOmbra" maskUnits="userSpaceOnUse" x="-4000" y="-4000" width="8000" height="8000"><ellipse cx="0" cy="${(suolo + (TERRA.x + TERRA.y) * 0.5 * S).toFixed(0)}" rx="${(TERRA.r * 0.866 * S * Math.SQRT2).toFixed(0)}" ry="${(TERRA.r * 0.5 * S * Math.SQRT2).toFixed(0)}" fill="url(#svanisce)"/></mask>` : ''}<radialGradient id="prato"><stop offset=".55" stop-color="#6f9a5b" stop-opacity=".9"/><stop offset="1" stop-color="#6f9a5b" stop-opacity="0"/></radialGradient></defs>
      ${this.terreno(suolo)}${luce && cielo.sole.el > 1 ? `<g${this.c.dintorni ? ' mask="url(#sfumaOmbra)"' : ''}>${ombre(d, luce.L, cielo.sole.el, at, Math.max(0, terra), tp)}</g>` : ''}${this.vicine(suolo)}${scenaCielo}${d.piani.map((f, i) => (i === terra && !this.c.dintorni ? prato : '') + this.livello(f, i, q[i])).join('')}${cartelli.length ? `<g transform="translate(0 ${q[this.piano]})">${this.strumenti(cartelli)}</g>` : ''}${energiaSvg}${etichette}${n}</svg>${cielo?.testo ? `<div class="tempo"><b>${esc(cielo.testo)}</b>${cielo.prossimo ? `<span>${esc(cielo.prossimo)}</span>` : ''}</div>` : ''}<small>${esc(this.c.crediti ?? '')}</small>`)
    metti('.sc', this.scelta())
    metti('.el', this.elenco())
    const k = a && !a.isConnected && ['id', ...COMANDI].find(k => k in a.dataset)
    if (k) dove.querySelector(`:is(button,[tabindex])${'fa' in a.dataset ? '[data-fa]' : ':not([data-fa])'}[data-${k}="${CSS.escape(a.dataset[k])}"]`)?.focus({ preventScroll: true, focusVisible: visto })
    this.stratiCielo(cielo, d)
    if (this.vie.length) this.avviaPunti(); else this.fermaPunti()
  }
  /// Gli strati del cielo stanno fuori da ciò che si ridisegna a ogni lettura: si rifanno solo quando il cielo è davvero cambiato, così nuvole e pioggia non ripartono da capo.
  stratiCielo(c, d) {
    const r = this.shadowRoot, chiave = JSON.stringify([c && [c.sole.el, c.nuvole, c.cade, c.nebbia, c.vento], nord(d), this.c.orizzonte?.panorama])
    r.querySelector('ha-card').classList.toggle('vivo', !!c)
    if (chiave === this.chiaveCielo) return
    this.chiaveCielo = chiave
    const aria = r.querySelector('.aria'), cade = r.querySelector('.cade')
    if (!c) { aria.innerHTML = cade.innerHTML = ''; return }
    const w = ventoVerso(c, nord(d)), lean = Math.atan(w.x * Math.min(0.6, w.kmh / (c.cade === 'snow' ? 22 : 45))) * 180 / Math.PI, nubi = nuvoleG(c, nord(d))
    aria.innerHTML = cieloSvg(c, nord(d), this.c.orizzonte?.linea) + (nubi ? `<g class="nubi${w.kmh ? ' va' : ''}" style="animation-duration:${Math.round(1750000 / Math.max(1, w.kmh))}ms;animation-direction:${w.x < 0 ? 'normal' : 'reverse'}">${nubi}</g>` : '')
    cade.innerHTML = (c.cade ? `<div class="pioggia ${c.cade}"><div style="transform:skewX(${lean.toFixed(1)}deg)"><i style="width:${FOGLIO.w}px">${cadeSvg(c.cade)}</i></div></div>` : '') +
      raffiche(w.kmh).map(g => `<div class="raff" style="left:${(g.x / 19.2).toFixed(1)}%;top:${(g.y / 10.8).toFixed(1)}%;transform:rotate(${(w.deg - 90).toFixed(0)}deg)"><svg width="220" height="30" viewBox="0 0 220 30" style="animation-duration:${g.ms}ms;animation-delay:${g.at}ms"><path d="M4 15Q110 34 216 12" fill="none" stroke="#fff" stroke-width="3" stroke-linecap="round"/></svg></div>`).join('')
  }
  /// I puntini dell'energia: un solo giro di orologio, a 30 fotogrammi al secondo, che sposta solo `transform`.
  avviaPunti() {
    if (this.fotogramma || matchMedia('(prefers-reduced-motion: reduce)').matches) return
    let ultimo = 0
    const passo = t => {
      this.fotogramma = requestAnimationFrame(passo); if (t - ultimo < 33) return; ultimo = t
      const g = this.shadowRoot?.querySelector('.punti'); if (!g) return
      let k = 0
      this.vie.forEach((r, j) => { for (let i = 0; i < r.n; i++, k++) { const el = g.children[k]; if (!el) return; const p = puntoA(r.traccia, avanzamento(t + (r.goccia ? j * 700 : 0), r.ms, i, r.n, r.indietro)); el.setAttribute('transform', `translate(${p.x.toFixed(1)} ${p.y.toFixed(1)})`) } })
    }
    this.fotogramma = requestAnimationFrame(passo)
  }
  fermaPunti() { cancelAnimationFrame(this.fotogramma); this.fotogramma = 0 }
  struttura() {
    const r = this.attachShadow({ mode: 'open' }), comando = e => e.target.closest?.(COMANDI.map(k => `[data-${k}]`).join())
    r.innerHTML = `<style>${STILE}</style><ha-card><div class="cielo"><svg class="aria" viewBox="0 0 1920 1080" preserveAspectRatio="xMidYMin slice" aria-hidden="true"></svg></div><div class="scena"></div><div class="cade" aria-hidden="true"></div><p class="annuncio" aria-live="polite"></p><div class="lato"><div class="sc"></div><form class="t di"><h3>Di' alla casa</h3><div class="chi" role="group" aria-label="A chi"></div><div class="riga"><input type="text" maxlength="300" autocomplete="off" enterkeyhint="send" aria-label="Istruzione"><button class="invia">Invia</button></div><p class="dice" aria-live="polite"></p></form><div class="el"></div></div></ha-card>`
    // Il modulo sta fuori da ciò che si ridisegna: un sensore che cambia non deve cancellare ciò che si sta scrivendo.
    const f = r.querySelector('.di'), campo = f.querySelector('input'), scegli = chi => { for (const b of f.querySelectorAll('[data-chi]')) b.setAttribute('aria-pressed', b.dataset.chi === chi); campo.placeholder = chi === 'assistente' ? 'Che temperatura c\'è in casa?' : 'Accendi la luce dell\'ufficio' }
    if (this.c.assistente) { f.querySelector('.chi').innerHTML = '<button type="button" data-chi="ha">Fai <small>Home Assistant</small></button><button type="button" data-chi="assistente">Chiedi <small>Assistente</small></button>'; f.querySelector('.chi').addEventListener('click', e => { const b = e.target.closest('[data-chi]'); if (b) scegli(b.dataset.chi) }) }
    scegli('ha'); f.addEventListener('submit', e => { e.preventDefault(); this.invia(f) })
    // Scrivendo, le lettere non devono far scattare le scorciatoie di Home Assistant.
    for (const t of ['keydown', 'keyup', 'keypress']) f.addEventListener(t, e => e.stopPropagation())
    r.addEventListener('pointerdown', e => this.preme(e))
    r.addEventListener('click', e => { clearTimeout(this.molla); this.giu = null; const c = comando(e); if (c) this.esegui(c.dataset); if (this.rimandato) this.disegna() })
    // Invio e spazio agiscono subito, anche sui pulsanti; tenuti premuti ripetono solo i gradi.
    r.addEventListener('keydown', e => { const c = (e.key === 'Enter' || e.key === ' ') && comando(e); if (!c) return; e.preventDefault(); if (!e.repeat || 'gradi' in c.dataset) this.esegui(c.dataset) })
    r.addEventListener('keyup', e => { if (e.key === ' ' && comando(e)) e.preventDefault() })
    return r
  }
  esegui(x) {
    const v = this.valori(this.stanza)
    if ('fa' in x) this.comanda(x.id, x.fa)
    else if ('gradi' in x) this.gradi(v, Number(x.gradi))
    // Vale ciò che il pulsante mostrava quando è stato premuto.
    else if ('luce' in x) { for (const l of v.luci) if (l.s && (l.s.state === 'on') === (x.luce === 'on')) this._h.callService('homeassistant', x.luce === 'on' ? 'turn_off' : 'turn_on', { entity_id: l.e }) }
    else if ('e' in x) { if (x.e) this.dispatchEvent(new CustomEvent('hass-more-info', { bubbles: true, composed: true, detail: { entityId: x.e } })) }
    else if ('m' in x) { this.modulo = x.m === this.modulo ? null : x.m; this.disegna() }
    else if ('q' in x) { this.quale = x.q; this.disegna(); if (!this.sole[x.q]) this.leggiSole(true) }
    else if ('s' in x) { this.stanza = x.s; this.disegna() }
    else { this.piano = +x.p === this.piano ? -1 : +x.p; const l = this.c.diorama.piani[this.piano]?.stanze ?? []; this.stanza = (l.find(s => this.valori(s.id).t != null) ?? l[0])?.id; this.disegna() }
  }
  /// Accende o spegne uno strumento. Ciò che può interrompere un lavoro o costare chiede un secondo tocco entro 5 secondi.
  comanda(id, verso) {
    const s = this.c.strumenti.find(s => s.id === id), c = s?.comando, m = this.mandati.get(id); if (!c || m?.stato === 'attesa') return
    const segna = (stato, dopo) => {
      clearTimeout(this.mandati.get(id)?.timer); const v = { stato, verso, da: performance.now() }
      // Un comando accettato che non cambia niente non è riuscito.
      v.timer = setTimeout(() => { if (this.mandati.get(id) !== v) return; if (stato === 'attesa') return segna('errore', 5000); this.mandati.delete(id); this.disegna() }, dopo)
      this.mandati.set(id, v); this.disegna(); if (stato !== 'attesa') this.shadowRoot.querySelector('.annuncio').textContent = `${s.nome}: ${this.scritta(v, verso)}`; return v
    }
    if (c.livello !== 'subito' && !(m?.stato === 'conferma' && m.verso === verso)) return segna('conferma', 5000)
    // Un doppio tocco involontario non è una conferma.
    if (c.livello !== 'subito' && performance.now() - m.da < 400) return
    const v = segna('attesa', SCADE)
    Promise.resolve().then(() => this._h.callService('homeassistant', verso === 'on' ? 'turn_on' : 'turn_off', { entity_id: c.entita })).catch(() => { if (this.mandati.get(id) === v) segna('errore', 5000) })
  }
  scritta(m, verso) { const t = verso === 'on' ? 'Accendi' : 'Spegni'; return m?.stato === 'attesa' ? 'In corso…' : m?.stato === 'errore' ? 'Non riuscito' : m?.stato === 'conferma' && m.verso === verso ? `${t}? Tocca ancora` : t }
  /// Il pulsante di uno strumento: dice che cosa succede toccandolo, non lo stato.
  tasto(s) {
    const st = s.comando && this.stato(s.comando.entita); if (!st || ['unavailable', 'unknown'].includes(st.state)) return ''
    const verso = spento(st) ? 'on' : 'off'; if (!puo(s.comando.entita, st, verso)) return ''
    const m = this.mandati.get(s.id), testo = this.scritta(m, verso)
    return `<button class="fa${m?.stato === 'conferma' ? ' sicuro' : ''}" data-fa="${verso}" data-id="${esc(s.id)}" aria-label="${testo} ${esc(s.nome)}">${testo}</button>`
  }
  /// Un'istruzione scritta. Home Assistant la esegue, Assistente risponde: ognuno con le sue regole, qui non se ne aggiungono.
  async chiedi(testo, chi) {
    if (chi === 'assistente') {
      const { servizio, prefisso = '', dati = {} } = this.c.assistente, [d, s] = servizio.split('.')
      const r = (await this._h.callService(d, s, { ...dati, utterance: `${prefisso} ${testo}`.trim() }, undefined, false, true))?.response, c = typeof r?.content === 'string' ? JSON.parse(r.content) : r?.content
      if (!c?.handled || !c.text) throw new Error('nessuna risposta')
      return { capito: true, detto: c.text + (c.proposal ? ' Assistente lo farebbe, ma di qui non si conferma: scrivilo a Home Assistant.' : '') }
    }
    const r = await this._h.callWS({ type: 'conversation/process', text: testo, language: 'it', conversation_id: this.discorso ?? null }); this.discorso = r.conversation_id
    // «Non ho capito» arriva come una risposta qualunque.
    const errore = r.response?.response_type === 'error', detto = r.response?.speech?.plain?.speech || (errore ? 'Non riuscito.' : 'Fatto.'), muto = /\b(unavailable|unknown)\b/i.test(detto)
    return { capito: !errore && !muto, detto: muto ? 'Quel dispositivo adesso non risponde.' : detto }
  }
  async invia(f) {
    const campo = f.querySelector('input'), testo = campo.value.trim(), dice = f.querySelector('.dice'), tasto = f.querySelector('.invia'), chi = f.querySelector('[data-chi][aria-pressed=true]')?.dataset.chi ?? 'ha'
    if (!testo || tasto.disabled) return
    tasto.disabled = true; dice.textContent = chi === 'assistente' ? 'Assistente ci pensa…' : '…'
    // Se non risponde o non capisce, ciò che era scritto resta: si può correggere. Resta anche ciò che si scrive mentre si aspetta.
    try { const r = await this.chiedi(testo, chi); dice.textContent = r.detto; if (r.capito && campo.value.trim() === testo) campo.value = '' } catch { dice.textContent = chi === 'assistente' ? 'Assistente non risponde.' : 'Home Assistant non risponde.' } finally { tasto.disabled = false }
  }
  /// Il punto chiesto e non ancora confermato vale più di quello che il termostato riferisce.
  punto(e, cl) { return this.attese.get(e)?.v ?? cl?.attributes.temperature ?? null }
  gradi({ k, cl }, d) {
    const e = k.clima, ora = this.punto(e, cl), v = cl && cl.state !== 'off' && ora != null ? passo(Number(ora), d, cl.attributes) : null
    if (v == null) return
    const a = this.attese.get(e) ?? {}; clearTimeout(a.timer); a.v = v; a.timer = setTimeout(() => this.manda(e, a), FERMO); this.attese.set(e, a); this.disegna()
  }
  manda(e, a) {
    const cl = this.stato(e), basta = () => { clearTimeout(a.timer); if (this.attese.get(e) === a) { this.attese.delete(e); this.disegna() } }
    // Spento nel frattempo, o tornato al valore di partenza senza altri comandi in viaggio: non c'è niente da mandare.
    if (!cl || cl.state === 'off' || (a.inviato == null && a.v === Number(cl.attributes.temperature))) return basta()
    const v = a.inviato = a.v, scade = a.timer = setTimeout(basta, SCADE)
    // Un errore annulla l'attesa solo se nel frattempo non ci sono stati altri tocchi.
    Promise.resolve().then(() => this._h.callService('climate', 'set_temperature', { entity_id: e, temperature: v })).catch(() => { if (a.timer === scade) basta() })
  }
  conferma() {
    for (const [id, m] of this.mandati) if (m.stato !== 'conferma') { const st = this.stato(this.c.strumenti.find(s => s.id === id)?.comando?.entita); if (st && !spento(st) === (m.verso === 'on')) { clearTimeout(m.timer); this.mandati.delete(id); this.firma = null } }
    for (const [e, a] of this.attese) if (a.inviato === a.v && Number(this.stato(e)?.attributes.temperature) === a.v) { clearTimeout(a.timer); this.attese.delete(e) } }
  scelta() {
    const f = this.c.diorama.piani[this.piano], s = f?.stanze.find(x => x.id === this.stanza); if (f?.copertura) return this.riquadroTetto()
    if (f && !f.stanze.length) return `<div class="t"><h3>${esc(this.c.piani?.[f.indice] ?? f.nome)}</h3><p>Nessuna stanza rilevata in questo piano.</p></div>`
    if (!s) return '<div class="t"><h3>La casa adesso</h3><p>Tocca un piano per aprirlo, poi una stanza.</p></div>'
    const v = this.valori(s.id), k = v.k, muta = (k.temperatura || k.clima) && v.t == null
    const luce = v.luci.length ? `<button data-luce="${v.accesa ? 'on' : 'off'}" aria-disabled="${!v.luci.some(l => l.s)}" class="${v.accesa ? 'acc' : ''}"><b>Luce</b><span>${v.luci.some(l => l.s) ? (v.accesa ? 'Accesa' : 'Spenta') : 'Non risponde'}</span></button>` : ''
    const at = v.cl?.attributes ?? {}, m = this.punto(k.clima, v.cl), tasto = (d, segno, nome) => `<button data-gradi="${d}" aria-label="${nome}" aria-disabled="${passo(Number(m), d, at) == null}">${segno}</button>`
    const regola = () => m != null ? `<span class="pm">${tasto(-0.5, '−', 'Abbassa')}${num(m)}°${tasto(0.5, '+', 'Alza')}</span>` : `<span>${at.target_temp_low != null && at.target_temp_high != null ? `${num(at.target_temp_low)}°–${num(at.target_temp_high)}°` : MODI[v.cl.state] ?? 'Acceso'}</span>`
    const clima = k.clima ? `<div class="r"><b>${esc(k.climaNome ?? 'Riscaldamento')}</b>${!v.cl ? '<span>Non risponde</span>' : v.cl.state === 'off' ? '<span>Spento</span>' : regola()}</div>` : ''
    return `<div class="t"><small>${esc(this.c.piani?.[f.indice] ?? f.nome)} · selezionata</small><h2>${esc(this.nome(s))}</h2>${v.t != null ? `<div class="g">${num(v.t)}°${v.u == null ? '' : `<small>${num(v.u, 0)}% umidità</small>`}</div>` : `<p>${muta ? 'Il sensore non risponde' : 'Nessun sensore in questa stanza'}</p>`}<small>${num(s.mq)} m²${s.provvisoria ? ' · posizione provvisoria' : ''}</small>${luce}${clima}</div>`
  }
  elenco() {
    const est = this.stato(this.c.esterna), apri = this.c.finestre.filter(f => this.stato(f.entita)?.state === 'on'), noti = this.c.finestre.some(f => this.stato(f.entita))
    const acc = this.c.accesi.map(a => ({ a, s: this.stato(a.entita) })).filter(x => x.s && x.s.state !== 'off' && !(x.a.entita.startsWith('climate.') && ['idle', 'off'].includes(x.s.attributes.hvac_action)))
    const qui = this.piano >= 0 ? this.letti(this.piano).sort((a, b) => a.s.nome.localeCompare(b.s.nome, 'it')) : []
    return `<div class="t"><h3>Finestre</h3>${apri.map(f => `<div class="r"><b>${esc(f.nome)}</b><span class="ok">Apri ora</span></div>`).join('') || `<p>${noti ? 'Tieni chiuso' : 'Nessun consiglio disponibile'}</p>`}${est ? `<small>Fuori ${num(est.state)}°</small>` : ''}</div>
      <div class="t"><h3>Acceso adesso</h3>${acc.map(({ a, s }) => `<div class="r"><b>${esc(a.nome)}</b><span>${esc(a.entita.startsWith('climate.') ? AZIONI[s.attributes.hvac_action] ?? MODI[s.state] ?? 'Acceso' : a.stato ?? 'Acceso')}</span></div>`).join('') || '<p>Niente di acceso</p>'}</div>${qui.length ? `<div class="t"><h3>Strumenti di questo piano</h3>${qui.map(({ s, m, e }) => `<div class="voce"><button data-e="${esc(e)}" data-id="${esc(s.id)}"><b>${esc(s.nome)}</b><span>${esc(m ?? 'non risponde')}</span></button>${this.tasto(s)}</div>`).join('')}</div>` : ''}`
  }
}
const COMANDI = ['fa', 'gradi', 'luce', 'e', 'm', 'q', 's', 'p']
const STILE = `:host{display:block;font-family:var(--ha-font-family-body,Roboto,-apple-system,sans-serif)}ha-card{position:relative;overflow:hidden;display:grid;grid-template-columns:minmax(0,1fr) 340px;gap:14px;padding:14px;color:#10151f;background:#9db8d8;border-radius:22px}
.cielo{position:absolute;inset:0;background-size:cover;background-position:50% 30%}.notte .cielo{filter:brightness(.34) saturate(.7) hue-rotate(12deg)}
.scena{position:relative;min-width:0}.notte .terra,.notte .vicine{filter:brightness(.5)}.vivo .cielo{filter:none;background-position:50% 0}.vivo .terra,.vivo .vicine{filter:none}.annuncio{position:absolute;width:1px;height:1px;margin:0;overflow:hidden;clip-path:inset(50%)}svg{overflow:visible;display:block;width:100%;height:calc(100vh - 110px);min-height:420px;filter:drop-shadow(0 14px 16px #0005)}.cielo svg.aria{position:absolute;inset:0;height:100%;min-height:0;filter:none;overflow:hidden}.cade{position:absolute;inset:0;overflow:hidden;pointer-events:none}.cade svg{height:auto;min-height:0;filter:none}.pioggia div{position:absolute;left:0;top:0;width:100%;height:100%}.pioggia i{position:absolute;left:-350px;top:-540px;height:1620px;animation:cade .5s linear infinite}.pioggia.snow i{animation-duration:6s}.raff{position:absolute;width:220px;height:30px}.raff svg{opacity:0;animation:raffica 5s linear infinite}.nubi.va{animation:deriva 1s linear infinite}.coppe.va{animation:gira 1s linear infinite;transform-box:fill-box;transform-origin:center}
@keyframes deriva{to{transform:translateX(-2100px)}}@keyframes cade{to{transform:translateY(540px)}}@keyframes raffica{0%{opacity:0;transform:translateX(-250px)}50%{opacity:.55}100%{opacity:0;transform:translateX(250px)}}@keyframes gira{to{transform:rotate(360deg)}}@media(prefers-reduced-motion:reduce){.nubi.va,.pioggia i,.raff svg,.coppe.va{animation:none}}
.tempo{position:absolute;left:0;top:34px;z-index:1;padding:6px 14px;border-radius:16px;background:#141928d6;color:#fff;font:700 14px sans-serif}.tempo span{display:block;font-weight:400;font-size:12.5px;color:#c3cade}.stretto .tempo{position:relative;top:0;left:0;display:inline-block;margin:4px 0}.stz{font:700 12px sans-serif;fill:#fff;paint-order:stroke;stroke:#10151f;stroke-width:3px;stroke-linejoin:round}.en text{font:800 13px sans-serif;fill:#fff;text-anchor:middle}
.scena>small{position:absolute;right:4px;bottom:0;font-size:10px;color:#fff;text-shadow:0 0 3px #000;opacity:.85}.leg{position:absolute;left:0;top:0;display:flex;gap:4px;z-index:1}.leg i{font:700 12px sans-serif;padding:5px 9px;border-radius:12px}
.st{stroke:#fff;stroke-width:2;stroke-linejoin:round;cursor:pointer}.st.on{stroke:#d9772b;stroke-width:5}.liv[data-p],.et{cursor:pointer}.sta:focus{outline:none}.sta:focus-visible .st{stroke:#10151f;stroke-width:6}.sc,.el{display:contents}
.mod polygon{stroke:#dfe6f2;stroke-width:.8;stroke-linejoin:round}.mod [data-m]{cursor:pointer}.mod .on{stroke:#ffc13a;stroke-width:3}.t .tegole{height:auto;min-height:0;filter:none;background:#dcdfe5;border-radius:8px;margin-top:8px}.tegole g{cursor:pointer}.tegole g:focus{outline:none}.tegole .on rect{stroke:#d9772b;stroke-width:9}.tegole g:focus-visible rect{stroke:#10151f;stroke-width:9}.tegole text{font:700 40px sans-serif;fill:#fff;text-anchor:middle;pointer-events:none}.tegole .nm{font:400 27px sans-serif}.t .fermi{color:#8a4b00;font-weight:700}.lato .chi{flex-wrap:wrap}.t>.chi button{border:0;border-radius:12px;font:700 13px sans-serif;padding:0 6px}
.nomi{pointer-events:none}.nomi text{font:700 14px sans-serif;fill:#10151f;text-anchor:middle;paint-order:stroke;stroke:#fff;stroke-width:4px;stroke-linejoin:round}.nomi tspan{font-weight:400}
.str{cursor:pointer}.aste path{stroke:#10151f;stroke-width:1.5;stroke-dasharray:3 2}.str circle{fill:#0b7a8f;stroke:#fff;stroke-width:2}.str rect{fill:#0b7a8f}.str text{font:700 12px sans-serif;fill:#fff;text-anchor:middle}.muto circle,.muto rect{fill:#6b7890}.str:focus{outline:none}.str:focus-visible rect{stroke:#10151f;stroke-width:3}
.et rect{fill:#fff;fill-opacity:.82}.et.on rect{fill:#d9772b;fill-opacity:1}.et text{font:700 14px sans-serif;fill:#10151f}.et.on text{fill:#fff}.et .gr{font-weight:400}.et .av{font:400 11px sans-serif}.et:focus{outline:none}.et:focus-visible rect{stroke:#10151f;stroke-width:3}.n{font:800 14px sans-serif;fill:#fff;text-anchor:middle;paint-order:stroke;stroke:#a3211a;stroke-width:3px}
.lato{position:relative;display:flex;flex-direction:column;gap:12px;overflow:auto;max-height:calc(100vh - 110px)}.t{background:#ffffffe0;border-radius:20px;padding:16px 18px}.t small,.t p{color:#4a5568;font-size:14px}.t p{margin:6px 0}h2,h3{margin:2px 0 6px}
.g{font-size:52px;font-weight:800;line-height:1.1}.g small{font-size:16px;margin-left:10px}.r,.t>button,.voce>button:first-child{display:flex;justify-content:space-between;align-items:center;width:100%;box-sizing:border-box;min-height:46px;background:#fff;border:0;border-radius:14px;padding:8px 14px;margin-top:8px;font:15px sans-serif;color:inherit}
button{cursor:pointer}button[aria-disabled=true]{cursor:default;opacity:.5}.acc{background:#ffc13a!important}.ok{color:#0b7a3b;font-weight:700}.pm{display:flex;align-items:center;gap:10px;font-weight:700}.pm button{width:44px;height:44px;border:0;border-radius:22px;background:#e8ecf3;font-size:22px;color:inherit}
.stretto{grid-template-columns:minmax(0,1fr);padding:8px}.stretto svg{height:auto;min-height:0;max-height:70vh}.stretto .lato{max-height:none}.stretto .leg{position:static;flex-wrap:wrap}.stretto .scena>small{position:static;display:block;text-align:right}.stretto .nomi text{font-size:20px}
.piani{display:grid;grid-template-columns:repeat(auto-fit,minmax(76px,1fr));gap:6px;margin:8px 0}.piani button{min-height:52px;border:0;border-radius:14px;background:#ffffffe0;color:#10151f;font:13px inherit;font-family:inherit;padding:6px 4px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px}.piani span{font-size:11px}.piani .on{background:#b85a14;color:#fff}
.voce{display:flex;gap:6px;align-items:stretch}.voce>button:first-child{flex:1;min-width:0;gap:8px;text-align:left}.fa,.di button{margin-top:8px;border:0;border-radius:14px;padding:8px 12px;min-height:46px;background:#0b7a8f;color:#fff;font:700 14px sans-serif}.fa.sicuro{background:#b3261e}.riga{display:flex;gap:6px}.di input{flex:1;min-width:0;margin-top:8px;border:1px solid #8b98af;border-radius:14px;padding:0 12px;min-height:46px;box-sizing:border-box;font:16px sans-serif;background:#fff;color:#10151f}.chi{display:flex;gap:6px}.chi button{flex:1;min-height:40px;margin-top:0;background:#e8ecf3;color:#10151f}.chi small{display:block;color:inherit!important;font-weight:400;font-size:12px!important}.chi button[aria-pressed=true]{background:#d9772b;color:#fff}.di .dice{color:#10151f;font-size:15px}.di .dice:empty{display:none}.di button:disabled{opacity:.5}`
if (!customElements.get('pianta-diorama')) customElements.define('pianta-diorama', PiantaDiorama)
