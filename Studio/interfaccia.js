const ORIGINALE = '<!DOCTYPE html>\n' + document.documentElement.outerHTML;
const $ = id => document.getElementById(id), NS = 'http://www.w3.org/2000/svg';
const NOMI = { muro: 'Muro', porta: 'Porta', finestra: 'Finestra', apertura: 'Apertura', pavimento: 'Pavimento' };
const m = v => v.toLocaleString('it-IT', { minimumFractionDigits: 2, maximumFractionDigits: 2 }) + ' m';
const el = (t, props = {}, ...figli) => { const e = Object.assign(document.createElement(t), props); e.append(...figli); return e; };
const svg = (t, a, testo) => { const e = document.createElementNS(NS, t); for (const k in a) e.setAttribute(k, a[k]); if (testo) e.textContent = testo; return e; };
let storia, scelta = null, pianoID = null, salvato = null, firma = '', chiave = '';
let vista = null, in3d = false, telecamera = 'orbita', mostrati = '';
// `scelta` è l'elemento principale, `altre` quelle aggiunte. `linea` è il taglio della sezione, `scarto` di quanto è spostato.
let altre = [], strumento = 'scegli', mossa = null, inSezione = false, linea = null, scarto = 0, verso = 1, primo = null;
let versioni = [], versioniSalve = versioni, confronto = null;
const livelli = { pavimenti: true, muri: true, varchi: true, oggetti: true, scale: true, misure: true, nomi: true, note: true };
// Un'apertura è un vuoto nel muro: segue i muri.
const LIVELLO = { pavimento: 'pavimenti', muro: 'muri', apertura: 'muri', porta: 'varchi', finestra: 'varchi', oggetto: 'oggetti', scala: 'scale' }, visto = tipo => livelli[LIVELLO[tipo]];
const MOLTI = { muro: 'muri', porta: 'porte', finestra: 'finestre', apertura: 'aperture', pavimento: 'pavimenti' };
const selezione = () => scelta ? [scelta, ...altre] : [], seleziona = ids => { [scelta = null, ...altre] = ids; };
const pianoOra = () => storia.stato.edifici.flatMap(e => e.piani).find(f => f.id === pianoID), gradiOra = () => pianoOra()?.orientamento?.gradi ?? 0;

function esegui(f) {
  try { storia.modifica(f); $('stato').textContent = ''; } catch (e) { $('stato').textContent = e.message; }
  disegna();
}
function scarica(testo, nome, tipo) {
  const a = el('a', { href: URL.createObjectURL(new Blob([testo], { type: tipo })), download: nome });
  a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 120000);
}
const nomeFile = () => storia.stato.nome.replace(/[^\p{L}\p{N}]+/gu, '-') || 'rilievo';

function disegna() {
  const p = storia.stato, piani = p.edifici.flatMap(e => e.piani);
  if (!piani.some(f => f.id === pianoID)) pianoID = piani[0]?.id;
  const piano = piani.find(f => f.id === pianoID);
  $('titolo').textContent = p.nome; $('demo').hidden = !p.dimostrativa;
  $('piani').replaceChildren(...piani.map(f => el('option', { value: f.id, textContent: f.nome, selected: f.id === pianoID })));
  $('annulla').disabled = !storia.i; $('ripeti').disabled = storia.i === storia.passi.length - 1;
  comandi(); if (inSezione) sezione(p); else pianta(p, piano); solido(p, piano); elenco(p, piano); dettagli(p); elencoVersioni(); segnala();
}
// Misure scritte ma non applicate, o testo ancora in digitazione.
const misureInSospeso = () => [...$('dettagli').querySelectorAll('input')].some(i => i.validity.badInput || i.dataset.toccato || i.value !== i.defaultValue);
const inSospeso = () => misureInSospeso() || [...document.querySelectorAll('#stanze input,#note textarea')].some(c => c.value !== c.dataset.salvato);
const tuttoSalvo = () => storia.stato === salvato && versioni === versioniSalve && !inSospeso();
function segnala() { $('dasalvare').hidden = tuttoSalvo(); }
// Una bozza ormai salvata si toglie, ma solo se l'ha scritta questa pagina: può essercene una di un'altra scheda.
const mie = new Set();
function bozza() {
  if (!storia) return;
  const tieni = (k, serve, v) => { try { if (serve) { localStorage.setItem(k, JSON.stringify(v)); mie.add(k); } else if (mie.delete(k)) localStorage.removeItem(k); } catch {} };
  tieni(chiave, storia.stato !== salvato, storia.stato); tieni(chiave + '-versioni', versioni !== versioniSalve, versioni);
}
function esporta(f) {
  if (misureInSospeso()) { $('stato').textContent = 'Ci sono misure scritte ma non applicate: premi Applica o Scarta.'; return; }
  const avviso = f(); $('stato').textContent = 'Copia inviata ai download: controlla che il file ci sia prima di chiudere.' + (typeof avviso === 'string' ? ' ' + avviso : '');
}
// Cambiare elemento o piano sostituisce i campi: prima si decide che cosa fare delle misure scritte.
function libero() {
  if (!misureInSospeso()) return true;
  $('stato').textContent = 'Ci sono misure scritte ma non applicate: premi Applica o Scarta.'; return false;
}
function scegli(id, aggiungi = strumento === 'piu') {
  if (aggiungi) { if (!id || !libero()) return; const s = selezione(); seleziona(s.includes(id) ? s.filter(k => k !== id) : [...s, id]); disegna(); }
  else if ((id !== scelta || altre.length) && libero()) { seleziona(id ? [id] : []); disegna(); }
}
const tocca = id => e => { if (strumento === 'scegli' || strumento === 'piu') scegli(id, strumento === 'piu' || e.shiftKey || e.metaKey || e.ctrlKey); };
const AIUTI = { scegli: 'Tocca un elemento per correggerlo. Con Maiusc se ne aggiungono altri.', piu: 'Tocca gli elementi da aggiungere o togliere.', sposta: 'Trascina un muro, una porta o una finestra. Con la tastiera: frecce 1 cm, Maiusc 10 cm.', taglio: 'Tocca i due punti fra cui passa la sezione.' };
const AIUTO_SEZIONE = 'Sezione verticale: in nero ciò che è tagliato, in chiaro ciò che sta oltre. Il soffitto non è rilevato e i muri non hanno spessore.';
function comandi() {
  for (const b of document.querySelectorAll('[data-strumento]')) { b.setAttribute('aria-pressed', b.dataset.strumento === strumento); b.hidden = b.dataset.strumento === 'sposta' && (in3d || inSezione); }
  $('calamita').parentElement.hidden = strumento !== 'sposta' || in3d || inSezione; $('comandi-sezione').hidden = !inSezione; $('aiuto2d').hidden = in3d;
  $('aiuto2d').textContent = inSezione ? AIUTO_SEZIONE : AIUTI[strumento];
  $('vista-2d').setAttribute('aria-pressed', !in3d && !inSezione); $('vista-3d').setAttribute('aria-pressed', in3d); $('vista-sezione').setAttribute('aria-pressed', inSezione);
  $('pianta').classList.toggle('sposta', strumento === 'sposta' && !inSezione); $('pianta').classList.toggle('taglia', strumento === 'taglio');
  $('pianta').setAttribute('role', strumento === 'sposta' && !inSezione ? 'application' : 'img'); $('pianta').setAttribute('aria-label', inSezione ? 'Sezione della casa' : 'Pianta del piano'); $('taglio-livello').parentElement.hidden = !linea || in3d || inSezione;
}

// Durante uno spostamento l'inquadratura resta ferma e si vedono le linee della calamita.
function pianta(p, piano, trascino = null) {
  const g = $('pianta'); g.replaceChildren();
  const gradi = piano?.orientamento?.gradi ?? 0, G = Logica.gira(gradi), Q = q => G([q[0], q[2]]);
  $('nord').textContent = Logica.nord(piano?.orientamento); $('nord').hidden = !piano?.orientamento || in3d;
  const fermo = trascino && g.viewBox.baseVal, scelte = selezione();
  const punti = (piano?.stanze ?? []).flatMap(s => s.superfici.flatMap(Logica.contorno)).map(Q);
  const nomi = Object.fromEntries(p.edifici.flatMap(e => e.piani).map(f => [f.id, f.nome]));
  const scale = piano ? (p.scale ?? []).map(s => Logica.segnoScala(s, piano.id, nomi[s.bassoID === piano.id ? s.altoID : s.bassoID] ?? 'altro piano')).filter(Boolean) : [];
  if (!punti.length) { g.removeAttribute('viewBox'); return; }
  punti.push(...scale.flatMap(s => [...s.linee.flat(), ...s.freccia]).map(G));
  const xs = punti.map(q => q[0]), zs = punti.map(q => q[1]), b = 0.7;
  const x0 = fermo ? fermo.x : Math.min(...xs) - b, z0 = fermo ? fermo.y : Math.min(...zs) - b, largo = fermo ? fermo.width : Math.max(...xs) - x0 + b, alto = fermo ? fermo.height : Math.max(...zs) - z0 + b;
  if (!fermo) g.setAttribute('viewBox', `${x0} ${z0} ${largo} ${alto}`);
  const prese = [], ordine = ['pavimento', 'muro', 'apertura', 'porta', 'finestra'];
  const tutte = piano.stanze.flatMap(s => s.superfici).sort((a, c) => ordine.indexOf(a.tipo) - ordine.indexOf(c.tipo));
  // Un muro è sottile: sotto c'è una fascia invisibile più comoda da toccare.
  if (livelli.muri) for (const s of tutte.filter(s => s.tipo === 'muro')) { const [a, c] = Logica.base(s).map(Q), e = svg('line', { x1: a[0], y1: a[1], x2: c[0], y2: c[1], class: 'presa', 'data-id': s.id }); e.onclick = tocca(s.id); prese.push(e); }
  for (const s of tutte) {
    if (s.tipo !== 'pavimento' && prese.length) g.append(...prese.splice(0));
    // Nascondendo una porta resta il suo vuoto, non un muro intero.
    const vuoto = !visto(s.tipo) && LIVELLO[s.tipo] === 'varchi' && livelli.muri; if (!visto(s.tipo) && !vuoto) continue;
    const [a, c] = Logica.base(s).map(Q);
    const e = s.tipo === 'pavimento'
      ? svg('polygon', { points: Logica.contorno(s).map(q => Q(q).join()).join(' ') })
      : svg('line', { x1: a[0], y1: a[1], x2: c[0], y2: c[1] });
    if (vuoto) { e.setAttribute('class', 'apertura'); g.append(e); continue; }
    e.setAttribute('class', s.tipo + (s.ruolo ? ' ' + s.ruolo : '') + (scelte.includes(s.id) ? ' scelto' : '')); e.dataset.id = s.id;
    e.append(svg('title', {}, `${NOMI[s.tipo]}${s.ruolo ? ' ' + s.ruolo : ''} ${m(s.larghezza)} × ${m(s.altezza)}`));
    e.onclick = tocca(s.id);
    g.append(e);
    if (livelli.misure && s.tipo === 'muro') {
      let r = Math.atan2(c[1] - a[1], c[0] - a[0]) * 180 / Math.PI; if (r > 90.001) r -= 180; else if (r <= -89.999) r += 180;
      const x = (a[0] + c[0]) / 2, y = (a[1] + c[1]) / 2;
      g.append(svg('text', { x, y: y - 0.12, transform: `rotate(${r} ${x} ${y})`, class: 'quota' }, m(s.larghezza) + (s.aMano?.larghezza ? ' *' : s.scansione?.larghezza ? '' : ' ?')));
    }
  }
  for (const st of piano.stanze) {
    if (livelli.oggetti) for (const o of st.oggetti) {
      const t = o.trasformata, w = o.dimensioni.x, d = o.dimensioni.z;
      const r = svg('rect', { x: -w / 2, y: -d / 2, width: w, height: d, class: 'oggetto', transform: `rotate(${gradi}) matrix(${t[0]} ${t[2]} ${t[8]} ${t[10]} ${t[12]} ${t[14]})` });
      r.append(svg('title', {}, o.categoria)); g.append(r);
    }
    const q = st.superfici.filter(s => s.tipo === 'pavimento').flatMap(Logica.contorno).map(Q), ar = Logica.areaPavimento(st);
    if (q.length && livelli.nomi) {
      const x = q.reduce((t, v) => t + v[0], 0) / q.length, y = q.reduce((t, v) => t + v[1], 0) / q.length;
      g.append(svg('text', { x, y: y - 0.1, class: 'nome' }, st.nome));
      if (livelli.misure) g.append(svg('text', { x, y: y + 0.18, class: 'quota' }, ar.toLocaleString('it-IT', { maximumFractionDigits: 1 }) + ' m²'));
    }
  }
  if (livelli.scale) for (const s of scale) {
    const traccia = (l, classe) => g.append(svg('polyline', { points: l.map(q => G(q).join()).join(' '), class: classe })), f = G(s.freccia[0]);
    s.linee.forEach(l => traccia(l, 'scala' + (s.completa ? '' : ' parziale'))); traccia(s.freccia, 'scala freccia'); traccia(s.punta, 'scala freccia');
    g.append(svg('text', { x: f[0], y: f[1] + 0.3, class: 'quota' }, s.scritta));
  }
  const qui = new Set(piano.stanze.map(s => s.id));
  if (livelli.note) for (const n of p.note) {
    const s = n.superficieID && Logica.trova(p, n.superficieID);
    const o = s ? G([s.trasformata[12], s.trasformata[14]]) : n.posizione && G([n.posizione.x, n.posizione.z]);
    if (!o || !qui.has(n.stanzaID)) continue;
    const c = svg('circle', { cx: o[0], cy: o[1], r: 0.1, class: 'nota' }); c.append(svg('title', {}, n.testo)); g.append(c);
  }
  if (linea && livelli.taglio) {
    // La retta del taglio, da un bordo all'altro, con le frecce verso ciò che si guarda.
    const { A, B } = lineaOra(), a = G(A), c = G(B), l = Math.hypot(c[0] - a[0], c[1] - a[1]) || 1, u = [(c[0] - a[0]) / l, (c[1] - a[1]) / l], n = [u[1] * verso, -u[0] * verso];
    const t = [[0, x0 + 0.3, x0 + largo - 0.3], [1, z0 + 0.3, z0 + alto - 0.3], [0, x0 + 0.2 - n[0] * 0.5, x0 + largo - 0.2 - n[0] * 0.5], [1, z0 + 0.3 - n[1] * 0.5, z0 + alto - 0.2 - n[1] * 0.5]].flatMap(([i, da, fino]) => Math.abs(u[i]) < 1e-9 ? [] : [[(da - a[i]) / u[i], (fino - a[i]) / u[i]].sort((x, y) => x - y)]), da = Math.max(...t.map(k => k[0])), fino = Math.min(...t.map(k => k[1]));
    if (fino > da) {
      const e = [da, fino].map(k => [a[0] + u[0] * k, a[1] + u[1] * k]); g.append(svg('line', { x1: e[0][0], y1: e[0][1], x2: e[1][0], y2: e[1][1], class: 'linea-taglio' }));
      e.forEach((q, i) => g.append(svg('path', { d: `M${q[0]} ${q[1]}l${n[0] * 0.3} ${n[1] * 0.3}`, class: 'linea-taglio punta' }), svg('text', { x: q[0] + n[0] * 0.5, y: q[1] + n[1] * 0.5 + 0.08, class: 'nome' }, 'A' + (i ? "'" : ''))));
    }
  }
  if (primo) { const q = G(primo); g.append(svg('circle', { cx: q[0], cy: q[1], r: 0.08, class: 'guida-punto' })); }
  for (const l of trascino?.guide ?? []) { const [a, c] = l.map(G); g.append(svg('line', { x1: a[0], y1: a[1], x2: c[0], y2: c[1], class: 'guida' })); }
  if (trascino?.punto) { const q = G(trascino.punto); g.append(svg('circle', { cx: q[0], cy: q[1], r: 0.12, class: 'guida-punto' })); }
  if (piano.orientamento) {
    // Nell'angolo in alto a destra, nel margine lasciato attorno alla pianta.
    const x = x0 + largo - 0.25, y = z0 + 0.1;
    g.append(svg('path', { d: `M${x} ${y + 0.3}V${y}m-.07 .1l.07 -.1l.07 .1`, class: 'freccianord' }), svg('text', { x, y: y + 0.48, class: 'nome', id: 'segnonord' }, 'N'));
  }
}
const lineaOra = () => { const l = Math.hypot(linea.B[0] - linea.A[0], linea.B[1] - linea.A[1]) || 1, n = [-(linea.B[1] - linea.A[1]) / l * scarto, (linea.B[0] - linea.A[0]) / l * scarto]; return { A: [linea.A[0] + n[0], linea.A[1] + n[1]], B: [linea.B[0] + n[0], linea.B[1] + n[1]] }; };
const pianiSezione = p => $('sezione-tutti').checked ? p.edifici.flatMap(e => e.piani).map(f => f.id) : [pianoID];
function sezione(p) {
  const g = $('pianta'); g.replaceChildren(); $('nord').hidden = true; $('aiuto2d').textContent = AIUTO_SEZIONE;
  const v = Solido.pezzi(p, pianiSezione(p), { oggetti: true }).filter(k => visto(k.tipo)), scelte = selezione();
  if (!linea) { linea = Sezione.predefinita(p, v, $('direzione').value === 'traverso'); scarto = 0; }
  const r = linea && Sezione.taglia(p, v, ...Object.values(lineaOra()), { verso, profondita: $('oltre').checked ? Infinity : 0 });
  if (linea) {
    // Il cursore va da un lato all'altro della casa.
    const l = Math.hypot(linea.B[0] - linea.A[0], linea.B[1] - linea.A[1]) || 1, t = v.flatMap(k => k.triangoli.flat()).map(q => (-(q[0] - linea.A[0]) * (linea.B[1] - linea.A[1]) + (q[2] - linea.A[1]) * (linea.B[0] - linea.A[0])) / l), c = $('posizione');
    if (t.length) { let da = Infinity, fino = -Infinity; for (const x of t) { da = Math.min(da, x); fino = Math.max(fino, x); } c.min = Math.min(da, scarto).toFixed(2); c.max = Math.max(fino, scarto).toFixed(2); } c.value = scarto;
  }
  if (!r?.limiti) { g.removeAttribute('viewBox'); $('aiuto2d').textContent = 'Qui la sezione non incontra nulla: sposta il taglio.'; return; }
  if (!r.tagliati.length) $('aiuto2d').textContent = 'Il taglio passa fuori dai muri: vedi la casa di fronte.';
  const { s0, s1, y0, y1 } = r.limiti, x0 = s0 - 1.1, z0 = -y1 - 0.5; g.setAttribute('viewBox', `${x0} ${z0} ${s1 - s0 + 1.8} ${y1 - y0 + 1}`);
  const punti = l => l.map(([s, y]) => `${s},${-y}`).join(' '), titolo = k => { const s = Logica.trova(p, k.id); return svg('title', {}, s ? `${NOMI[k.tipo]} ${m(s.larghezza)} × ${m(s.altezza)}` : k.tipo); };
  for (const k of r.vista) {
    const e = svg('g', { class: `oltre ${k.tipo}${scelte.includes(k.id) ? ' scelto' : ''}` }); for (const f of k.facce) e.append(svg('polygon', { points: punti(f) })); for (const l of k.linee) e.append(svg('polyline', { points: punti(l) }));
    e.append(titolo(k)); if (NOMI[k.tipo]) e.onclick = tocca(k.id); g.append(e);
  }
  for (const k of r.tagliati) {
    const e = svg('g', { class: `tagliato ${k.tipo}${k.ruolo ? ' ' + k.ruolo : ''}${scelte.includes(k.id) ? ' scelto' : ''}` }); for (const l of k.segmenti) e.append(svg('polyline', { points: punti(l) }));
    e.append(titolo(k)); if (NOMI[k.tipo]) e.onclick = tocca(k.id); g.append(e);
  }
  if (livelli.nomi) for (const s of r.stanze) g.append(svg('text', { x: (s.da + s.a) / 2, y: -s.y - 1.1, class: 'nome' }, s.nome));
  if (livelli.misure) {
    for (const s of r.stanze) g.append(svg('text', { x: (s.da + s.a) / 2, y: -s.y - 0.85, class: 'quota' }, m(s.a - s.da)));
    for (const q of r.quote) g.append(svg('path', { d: `M${s0 - 0.35} ${-q.y}H${s1 + 0.1}`, class: 'livello' }), svg('text', { x: s0 - 0.65, y: -q.y - 0.06, class: 'quota' }, q.testo));
    for (const h of r.altezze) { const x = h.s, y = -(h.da + h.a) / 2; g.append(svg('text', { x, y: y - 0.1, transform: `rotate(-90 ${x} ${y})`, class: 'quota' }, h.testo + (h.fonte === 'a mano' ? ' *' : h.fonte === 'scansione' ? '' : ' ?'))); }
  }
}
const pianiScelti = p => $('tutti-piani').checked ? p.edifici.flatMap(e => e.piani).map(f => f.id) : [pianoID];
function solido(p, piano) {
  $('strumenti').hidden = false; $('pianta').style.display = in3d ? 'none' : ''; $('tela').hidden = $('comandi3d').hidden = $('aiuto3d').hidden = !in3d;
  $('svg').hidden = in3d; $('misure-livello').parentElement.hidden = in3d; $('note-livello').parentElement.hidden = in3d || inSezione;
  if (!in3d) return;
  vista ??= Vista3D($('tela'), k => scegli(k && Logica.trova(storia.stato, k.id) ? k.id : null));
  if (!vista) { $('aiuto3d').textContent = 'Questo browser non può mostrare il 3D.'; return; }
  const v = modello(p);
  vista.dati(v, { scelto: selezione(), modo: $('aspetto').value, nord: piano?.orientamento?.gradi ?? 0, taglio: Infinity }); taglia();
  // Si inquadra di nuovo solo se cambiano i piani, non a ogni correzione.
  const ora = pianiScelti(p).join(); if (ora !== mostrati) { mostrati = ora; vista.vai(telecamera); }
  for (const b of document.querySelectorAll('[data-camera]')) b.setAttribute('aria-pressed', b.dataset.camera === telecamera);
  $('cammina').hidden = telecamera !== 'interno';
  $('aiuto3d').textContent = (v.length ? '' : 'Su questo piano non c\'è ancora nulla. ') + (telecamera === 'interno' ? 'Trascina per guardarti intorno, frecce o pulsanti per camminare.' : 'Trascina per girare, due dita o Maiusc per spostare, rotella o pizzico per avvicinare. Tocca un elemento per vederlo.') + ' I muri non hanno spessore perché la scansione non lo misura.' + (v.some(k => k.tipo === 'scala') ? ' Le scale sono schematiche.' : '');
}
function taglia() {
  const { min, max } = vista.limiti(), q = +$('taglio').value / 100, h = min[1] + (max[1] - min[1]) * q;
  vista.taglia(q >= 1 ? Infinity : h); $('quota-taglio').textContent = q >= 1 ? 'intero' : m(h - min[1]);
}
// Con gli stessi elementi si aggiornano i campi esistenti: ricrearli farebbe perdere clic e testo in corso.
function aggiorna(lista, valori, crea) {
  const ids = valori.map(v => v.id).join();
  if (lista.dataset.ids !== ids) { lista.dataset.ids = ids; lista.replaceChildren(...valori.map(crea)); }
  valori.forEach((v, i) => {
    const c = lista.children[i].firstChild, t = v.nome ?? v.testo;
    if (c.dataset.salvato !== t) { c.value = t; c.dataset.salvato = t; }
  });
}
function elenco(p, piano) {
  aggiorna($('stanze'), piano?.stanze ?? [], st => {
    const i = el('input');
    i.setAttribute('aria-label', 'Nome della stanza');
    i.onchange = () => esegui(d => { Logica.stanze(d).find(s => s.id === st.id).nome = i.value.trim() || i.dataset.salvato; });
    return el('li', {}, i);
  });
  aggiorna($('note'), p.note, n => {
    const t = el('textarea', { rows: 2 });
    t.setAttribute('aria-label', 'Testo della nota');
    t.onchange = () => esegui(d => { d.note.find(k => k.id === n.id).testo = t.value; });
    const s = n.superficieID && Logica.trova(p, n.superficieID);
    return el('li', {}, t, el('small', { textContent: `${s ? NOMI[s.tipo] : 'Senza superficie'} · collegamento ${n.collegamento}` }));
  });
}
// Più elementi insieme: i campi vuoti non cambiano nulla.
function dettagliGruppo(p, ids) {
  const d = $('dettagli'), s = ids.map(id => Logica.trova(p, id)).filter(Boolean), nuova = JSON.stringify(s); if (nuova === firma) return; firma = nuova;
  const conta = {}; for (const k of s) conta[k.tipo] = (conta[k.tipo] ?? 0) + 1;
  const comune = n => { const v = [...new Set(s.filter(k => k.tipo !== 'pavimento').map(k => k[n].toFixed(2)))]; return v.length === 1 ? 'ora ' + v[0].replace('.', ',') : 'ora diverse'; };
  const campo = (nome, dove = '') => { const i = el('input', { type: 'number', step: '0.01', value: '', placeholder: dove }); return [i, el('label', {}, nome, i)]; };
  const [l, L] = campo('Larghezza per tutti (m)', comune('larghezza')), [a, A] = campo('Altezza per tutti (m), la base resta ferma', comune('altezza')), [x, X] = campo('Sposta a destra (m)', '0'), [y, Y] = campo('Sposta in basso nella pianta (m)', '0'), [z, Z] = campo('Alza (m)', '0');
  const campi = [l, a, x, y, z], ok = el('button', { textContent: 'Applica a tutti' }), scarta = el('button', { textContent: 'Scarta' }), via = el('button', { textContent: 'Togli la selezione' });
  const vuota = () => { for (const i of campi) i.value = ''; }, solo = !s.some(k => k.tipo === 'muro' || k.tipo === 'pavimento');
  ok.onclick = () => {
    if (campi.some(i => i.validity.badInput)) { $('stato').textContent = 'Scrivi un numero, o lascia vuoto.'; return; }
    const n = i => i.value === '' ? undefined : +i.value, dx = n(x) ?? 0, dy = n(y) ?? 0;
    esegui(q => { let fatto = false; if (n(l) !== undefined || n(a) !== undefined || n(z)) fatto = Editor.gruppo(q, ids, { larghezza: n(l), altezza: n(a), su: n(z) ?? 0 }); if (dx || dy) fatto = !!Editor.sposta(q, ids, Logica.gira(-gradiOra())([dx, dy])) || fatto; return fatto; });
    if (!$('stato').textContent) { vuota(); segnala(); }
  };
  scarta.onclick = () => { vuota(); $('stato').textContent = ''; segnala(); }; via.onclick = () => scegli(null, false);
  d.replaceChildren(el('h3', { textContent: `${s.length} elementi scelti` }), el('p', { textContent: Object.entries(conta).map(([t, n]) => `${n} ${n === 1 ? NOMI[t].toLowerCase() : MOLTI[t]}`).join(', ') }),
    ...(solo ? [L] : []), A, X, Y, Z, ok, scarta, via, ...(conta.pavimento ? [el('p', { textContent: 'I pavimenti restano come sono.' })] : []));
}
function dettagli(p) {
  if (altre.length) return dettagliGruppo(p, selezione());
  const s = scelta && Logica.trova(p, scelta), d = $('dettagli');
  const nuova = s ? JSON.stringify(s) : 'niente';
  if (nuova === firma) return;
  firma = nuova;
  if (!s) return d.replaceChildren(el('p', { textContent: 'Tocca un elemento per vederlo e correggerlo.' }));
  const campo = (nome, valore) => { const i = el('input', { type: 'number', step: '0.01', value: valore }); return [i, el('label', {}, nome, i)]; };
  const [l, L] = campo('Larghezza (m)', +s.larghezza.toFixed(3)), [a, A] = campo(s.tipo === 'pavimento' ? 'Profondità (m)' : 'Altezza (m), la base resta ferma', +s.altezza.toFixed(3));
  const [x, X] = campo('Sposta lungo il muro (m)', 0), [y, Y] = campo('Sposta in alto (m)', 0);
  const ok = el('button', { textContent: 'Applica' });
  // Riscrivere lo stesso numero conta: è una conferma misurata.
  const scritto = i => i.dataset.toccato || i.value !== i.defaultValue;
  // Campi non toccati: si conserva il valore esatto, non quello arrotondato.
  ok.onclick = () => {
    if ([l, a, x, y].some(i => i.validity.badInput || i.value === '')) { $('stato').textContent = 'Scrivi un numero in tutti i campi.'; return; }
    esegui(q => Editor.correggi(q, s.id, {
    larghezza: scritto(l) ? +l.value : undefined, altezza: scritto(a) ? +a.value : undefined, lungo: +x.value, su: +y.value }));
    if (!$('stato').textContent) { for (const i of [l, a, x, y]) delete i.dataset.toccato; segnala(); }
  };
  for (const i of [l, a, x, y]) { i.defaultValue = i.value; i.addEventListener('input', () => { i.dataset.toccato = '1'; }); }
  const scarta = el('button', { textContent: 'Scarta' });
  scarta.onclick = () => { for (const i of [l, a, x, y]) { i.value = i.defaultValue; delete i.dataset.toccato; } $('stato').textContent = ''; segnala(); };
  const nota = el('button', { textContent: 'Aggiungi nota' });
  nota.onclick = () => esegui(q => {
    const st = Logica.stanze(q).find(k => k.superfici.some(z => z.id === s.id));
    q.note.push({ id: crypto.randomUUID().toUpperCase(), creata: Math.floor(Date.now() / 1000), testo: 'Nuova nota', stanzaID: st.id, superficieID: s.id, collegamento: 'confermato', condivisibile: true });
  });
  const torna = el('button', { textContent: 'Togli misure a mano', hidden: !s.aMano || !s.scansione });
  torna.onclick = () => esegui(q => Editor.correggi(q, s.id, { larghezza: null, altezza: null }));
  const origine = n => `${n === 'larghezza' ? 'Larghezza' : s.tipo === 'pavimento' ? 'Profondità' : 'Altezza'} ${s.aMano?.[n] ? 'a mano' : 'in uso'} ${m(s[n])}, scansione ${s.scansione?.[n] ? m(s.scansione[n]) : 'assente'}`;
  d.replaceChildren(el('h3', { textContent: NOMI[s.tipo] }), el('p', { textContent: `Posizione: dato ${s.provenienza}, affidabilità ${s.affidabilita}` }),
    el('p', { textContent: origine('larghezza') }), el('p', { textContent: origine('altezza') }),
    L, A, ...(s.tipo === 'pavimento' ? [] : [X, Y]), ok, nota, scarta, torna, ...(s.tipo === 'pavimento' ? [] : ['stanza', 'piano'].map(dove => {
      const b = el('button', { textContent: `Scegli tutti gli elementi uguali: ${MOLTI[s.tipo]} ${dove === 'stanza' ? 'della stanza' : 'del piano'}` });
      b.onclick = () => { if (libero()) { seleziona([s.id, ...Editor.simili(storia.stato, s.id, dove).filter(k => k !== s.id)]); disegna(); } }; return b;
    })));
}
const data = s => new Date(s * 1000).toLocaleString('it-IT', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
const apertura = () => ({ nome: 'Com\'era all\'apertura', stato: storia.passi[0], fissa: true });
let versioniViste = [];
function elencoVersioni() {
  // I pulsanti restano gli stessi finché non cambia l'elenco: ricrearli mentre si preme farebbe perdere il clic.
  const ora = [versioni, confronto, storia.passi[0]];
  if (versioniViste.length && ora.every((x, i) => x === versioniViste[i])) { if (confronto !== null) $('versioni').children[confronto].lastChild.replaceWith(differenzeDa([apertura(), ...versioni][confronto])); return; }
  versioniViste = ora;
  $('versioni').replaceChildren(...[apertura(), ...versioni].map((v, i) => {
    const b = (t, f) => { const x = el('button', { textContent: t }); x.setAttribute('aria-label', `${t}: ${v.nome}`); x.onclick = f; return x; };
    return el('li', {}, el('div', { textContent: v.nome + (v.fissa ? '' : ' · ' + data(v.creata)) }), b(confronto === i ? 'Chiudi' : 'Confronta', () => { confronto = confronto === i ? null : i; elencoVersioni(); }), ' ',
      b('Riprendi', () => { if (!libero()) return; confronto = null; esegui(d => { const r = Editor.riprendi(v.stato, d); if (!Editor.differenze(d, r).length) return false; for (const k in d) delete d[k]; Object.assign(d, r); }); }),
      ...(v.fissa ? [] : [' ', b('Elimina', () => { confronto = null; versioni = versioni.filter(k => k !== v); disegna(); })]),
      ...(confronto === i ? [differenzeDa(v)] : []));
  }));
  $('riga-versioni').hidden = !versioni.length;
}
function differenzeDa(v) {
  const r = Editor.differenze(v.stato, storia.stato); if (!r.length) return el('p', { textContent: 'Nessuna differenza rispetto a ora.' });
  return el('ul', { className: 'differenze' }, ...r.map(d => {
    if (!d.id) return el('li', { textContent: d.testo }); const b = el('button', { textContent: d.testo });
    b.onclick = () => { if (!libero()) return; pianoID = storia.stato.edifici.flatMap(e => e.piani).find(f => f.stanze.some(s => s.superfici.some(k => k.id === d.id)))?.id ?? pianoID; seleziona([d.id]); disegna(); }; return el('li', {}, b);
  }));
}
$('conserva').onclick = () => { if (!libero()) return; versioni = [...versioni, { nome: $('nome-versione').value.trim() || `Versione ${versioni.length + 1}`, creata: Math.floor(Date.now() / 1000), stato: storia.stato }]; $('nome-versione').value = ''; disegna(); };

for (const b of document.querySelectorAll('[data-strumento]')) b.onclick = () => { strumento = b.dataset.strumento; primo = null; disegna(); };
// Trascinamento in pianta. Prima di lasciare non cambia nulla: si vede soltanto un'anteprima.
const mondo = e => { const q = new DOMPoint(e.clientX, e.clientY).matrixTransform($('pianta').getScreenCTM().inverse()); return Logica.gira(-gradiOra())([q.x, q.y]); };
const cm = v => `${Math.round(v * 100)} cm`;
function fineMossa() { mossa = null; $('stato').textContent = ''; disegna(); }
// Quanto si è mosso davvero ciò che si è mosso di più.
const strada = (prima, dopo, ids) => Math.max(0, ...(ids || []).map(id => { const a = Logica.trova(prima, id).trasformata, b = Logica.trova(dopo, id).trasformata; return Math.hypot(b[12] - a[12], b[14] - a[14]); }));
function applicaMossa(d) {
  const prima = storia.stato; let mossi; esegui(q => mossi = Editor.sposta(q, selezione(), d)); if ($('stato').textContent) return;
  $('aiuto2d').textContent = mossi ? `Spostato di ${cm(strada(prima, storia.stato, mossi))}. Pavimento e area non cambiano.` : 'Non si è spostato nulla: una porta scorre solo lungo il suo muro.';
}
$('pianta').addEventListener('pointerdown', e => {
  const id = e.target.dataset?.id; if (strumento !== 'sposta' || inSezione || mossa || !id || e.button || !libero()) return;
  e.preventDefault(); $('pianta').focus({ preventScroll: true }); if (!selezione().includes(id)) { seleziona([id]); disegna(); }
  mossa = { dito: e.pointerId, da: mondo(e), x: e.clientX, y: e.clientY, delta: null }; try { $('pianta').setPointerCapture(e.pointerId); } catch {}
});
$('pianta').addEventListener('pointermove', e => {
  if (mossa?.dito !== e.pointerId || !mossa.delta && Math.hypot(e.clientX - mossa.x, e.clientY - mossa.y) < 4) return;
  const q = mondo(e), d = [q[0] - mossa.da[0], q[1] - mossa.da[1]], c = $('calamita').checked && !e.altKey ? Editor.calamita(storia.stato, selezione(), d, Math.min(0.15, 14 / $('pianta').getScreenCTM().a)) : { delta: d, guide: [], punto: null }, p = structuredClone(storia.stato);
  let mossi; try { mossi = Editor.sposta(p, selezione(), c.delta); mossa.delta = c.delta; $('stato').textContent = ''; } catch (x) { mossa.delta = [0, 0]; c.guide = []; c.punto = null; $('stato').textContent = x.message; }
  pianta(p, p.edifici.flatMap(k => k.piani).find(f => f.id === pianoID), c); $('aiuto2d').textContent = `Spostamento ${cm(strada(storia.stato, p, mossi))}${c.punto ? ', angolo unito' : c.guide.length ? ', allineato' : ''}`;
});
$('pianta').addEventListener('pointerup', e => { if (mossa?.dito !== e.pointerId) return; const d = mossa.delta, errore = $('stato').textContent; fineMossa(); if (errore) $('stato').textContent = errore; else if (d) applicaMossa(d); });
$('pianta').addEventListener('pointercancel', e => { if (mossa?.dito === e.pointerId) fineMossa(); });
$('pianta').addEventListener('keydown', e => {
  if (e.key === 'Escape' && mossa) return fineMossa();
  const v = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key]; if (!v || mossa || strumento !== 'sposta' || inSezione || !scelta || e.metaKey || e.ctrlKey) return;
  e.preventDefault(); if (libero()) applicaMossa(Logica.gira(-gradiOra())(v.map(k => k * (e.shiftKey ? 0.1 : 0.01))));
});
$('pianta').addEventListener('click', e => {
  if (strumento !== 'taglio' || inSezione) return;
  if (!$('pianta').hasAttribute('viewBox')) { $('stato').textContent = 'Su questo piano non c\'è ancora nulla: scegline un altro per tracciare il taglio.'; return; }
  const q = mondo(e);
  if (!primo) { primo = q; disegna(); $('aiuto2d').textContent = 'Ora tocca il secondo punto.'; return; }
  if (Math.hypot(q[0] - primo[0], q[1] - primo[1]) < 0.3) { $('stato').textContent = 'I due punti sono troppo vicini.'; return; }
  linea = { A: primo, B: Editor.raddrizza(storia.stato, pianoID, primo, q) }; scarto = 0; verso = 1; primo = null; strumento = 'scegli'; $('direzione').value = 'mano'; inSezione = true; $('stato').textContent = ''; disegna();
});
$('direzione').onchange = () => { linea = null; disegna(); };
$('traccia').onclick = () => { if (!inPianta()) return; inSezione = false; strumento = 'taglio'; primo = null; disegna(); };
$('posizione').oninput = e => { scarto = +e.target.value; sezione(storia.stato); }; $('giralato').onclick = () => { verso = -verso; disegna(); };
$('oltre').onchange = $('sezione-tutti').onchange = () => disegna();
// In pianta resta scelto solo ciò che si vede: si va sul piano dell'elemento principale.
function inPianta() {
  if (!scelta) return true; const di = id => storia.stato.edifici.flatMap(e => e.piani).find(f => f.stanze.some(s => s.superfici.some(k => k.id === id)))?.id, f = di(scelta), restano = selezione().filter(id => di(id) === f);
  if (restano.length < selezione().length && !libero()) return false;
  pianoID = f ?? pianoID; seleziona(restano); return true;
}
const vai = (tre, sez) => { if (!tre && !sez && !inPianta()) return; in3d = tre; inSezione = sez; if (tre || sez) { primo = null; if (strumento === 'sposta' || strumento === 'taglio') strumento = 'scegli'; } disegna(); };
$('piani').onchange = e => { if (!libero()) { e.target.value = pianoID; return; } pianoID = e.target.value; seleziona([]); primo = null; disegna(); };
$('vista-2d').onclick = () => vai(false, false); $('vista-3d').onclick = () => vai(true, false); $('vista-sezione').onclick = () => vai(false, true);
for (const b of document.querySelectorAll('[data-camera]')) b.onclick = () => { telecamera = b.dataset.camera; disegna(); vista?.vai(telecamera); };
for (const b of document.querySelectorAll('[data-passo]')) b.onclick = () => ({ avanti: () => vista?.passo(0.5, 0), indietro: () => vista?.passo(-0.5, 0), 'gira-sinistra': () => vista?.ruota(80, 0), 'gira-destra': () => vista?.ruota(-80, 0) })[b.dataset.passo]();
$('aspetto').onchange = $('tutti-piani').onchange = () => disegna(); $('taglio').oninput = () => vista && taglia();
const modello = (p = storia.stato) => Solido.pezzi(p, pianiScelti(p), { oggetti: livelli.oggetti }).filter(k => visto(k.tipo));
// Con i nomi spenti le stanze escono numerate: il nome sta anche dentro i modelli, non solo sul disegno.
const daConsegnare = () => { if (livelli.nomi) return storia.stato; const p = structuredClone(storia.stato); Logica.stanze(p).forEach((s, i) => { s.nome = `Stanza ${i + 1}`; }); return p; };
const esporta3d = (f, est, tipo) => { try { const p = daConsegnare(), d = f(p, modello(p)); esporta(() => scarica(d, nomeFile() + est, tipo)); } catch (e) { $('stato').textContent = e.message; } };
$('glb').onclick = () => esporta3d(Solido.glb, '.glb', 'model/gltf-binary');
$('obj').onclick = () => esporta3d(Solido.obj, '.obj', 'model/obj');
$('stl').onclick = () => esporta3d(Formati.stl, '.stl', 'model/stl');
$('ply').onclick = () => esporta3d(Formati.ply, '.ply', 'application/octet-stream');
$('ifc').onclick = () => esporta3d(Formati.ifc, '.ifc', 'application/x-step');
// Nome, provenienza e limiti: accompagnano ogni immagine, che da sola passerebbe per un rilievo certo.
function didascalia(piani, ...altro) {
  return [storia.stato.nome, piani.map(f => f.nome).join(', '), storia.stato.dimostrativa && 'DATI DIMOSTRATIVI', 'rilievo indicativo, non catastale', ...altro].filter(Boolean).join(' · ');
}
function aCapo(testo, largo, misura) {
  const righe = ['']; for (const w of testo.split(' ')) { const r = (righe.at(-1) + ' ' + w).trim(); if (misura(r) > largo && righe.at(-1)) righe.push(w); else righe[righe.length - 1] = r; }
  return righe;
}
const scelti = ids => storia.stato.edifici.flatMap(e => e.piani).filter(f => ids.includes(f.id));
// La pianta come si vede, con i colori della carta e senza dipendere da questa pagina. In scala 1:50.
function figura() {
  const g = $('pianta').cloneNode(true), b = $('pianta').viewBox.baseVal; if (!b.width) throw new Error('Su questo piano non c\'è ancora nulla da esportare.');
  for (const a of ['id', 'style', 'role', 'aria-label']) g.removeAttribute(a);
  g.removeAttribute('class'); g.removeAttribute('tabindex'); for (const e of g.querySelectorAll('.presa,.guida,.guida-punto')) e.remove(); for (const e of g.querySelectorAll('[data-id]')) e.removeAttribute('data-id');
  for (const e of g.querySelectorAll('.scelto')) e.classList.remove('scelto');
  // Le misure stanno anche nei titoli che compaiono passando il mouse.
  if (!livelli.misure) for (const t of g.querySelectorAll('title')) t.textContent = t.textContent.replace(/ [\d.,]+ m × [\d.,]+ m$/, '');
  const piano = scelti(inSezione ? pianiSezione(storia.stato) : [pianoID]), chi = inSezione ? didascalia(piano, 'sezione verticale', 'muri senza spessore', 'soffitto non rilevato', g.querySelector('.oggetto,.scala') && 'mobili e scale schematici') : didascalia(piano, Logica.nord(piano[0]?.orientamento));
  // L'avvertenza deve stare tutta nel foglio, anche se la pianta è stretta: si va a capo.
  const righe = aCapo(chi, b.width - 0.3, r => r.length * 0.095), piede = 0.2 + righe.length * 0.22;
  g.setAttribute('xmlns', NS); g.setAttribute('viewBox', `${b.x} ${b.y} ${b.width} ${b.height + piede}`); g.setAttribute('width', b.width * 20 + 'mm'); g.setAttribute('height', (b.height + piede) * 20 + 'mm');
  const stile = svg('style', {}, `svg{font-family:Helvetica,Arial,sans-serif}.pavimento{fill:#f6f7f5;stroke:#bbb;stroke-width:.02}.muro{stroke:#1d2422;stroke-width:.1}.perimetrale{stroke-width:.18}.portante{stroke-width:.26}.porta{stroke:#c77b1e;stroke-width:.14}.finestra{stroke:#2f8fd0;stroke-width:.14}.apertura{stroke:#fff;stroke-width:.12}.oggetto{fill:none;stroke:#5d6864;stroke-width:.02}.scala{fill:none;stroke:#8a4bbd;stroke-width:.02}.scala.freccia{stroke-width:.04}.parziale{stroke-dasharray:.08 .06}.freccianord{fill:none;stroke:#c0392b;stroke-width:.04}.nota{fill:#0b6e5b}.linea-taglio{fill:none;stroke:#c0392b;stroke-width:.03;stroke-dasharray:.3 .08 .06 .08}.punta{stroke-dasharray:none;stroke-width:.05}.oltre,.tagliato{fill:none;stroke-linecap:round;stroke-linejoin:round}.oltre polygon{fill:#fff;stroke:#fff;stroke-width:.01}.oltre polyline{stroke:#9aa5a1;stroke-width:.015}.oltre.finestra polygon{fill:#e3f0fa}.oltre.porta polygon{fill:#f6ead9}.tagliato{stroke:#1d2422;stroke-width:.07}.tagliato.perimetrale{stroke-width:.11}.tagliato.portante{stroke-width:.15}.tagliato.porta{stroke:#c77b1e}.tagliato.finestra{stroke:#2f8fd0}.tagliato.oggetto,.tagliato.scala{stroke-width:.03;stroke:#5d6864}.livello{fill:none;stroke:#9aa5a1;stroke-width:.012;stroke-dasharray:.1 .06}text{fill:#1d2422;text-anchor:middle}.quota{font-size:.18px;fill:#5d6864}.nome{font-size:.26px}.piede{font-size:.16px;text-anchor:start}`);
  g.prepend(svg('title', {}, chi), stile, svg('rect', { x: b.x, y: b.y, width: b.width, height: b.height + piede, fill: '#fff' }));
  righe.forEach((r, i) => g.append(svg('text', { x: b.x + 0.15, y: b.y + b.height + 0.2 + i * 0.22, class: 'piede' }, r)));
  return { testo: '<?xml version="1.0" encoding="UTF-8"?>\n' + new XMLSerializer().serializeToString(g).replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\ufffe\uffff]/g, ' '), largo: b.width, alto: b.height + piede };
}
const nomePiano = () => in3d && pianiScelti(storia.stato).length > 1 ? nomeFile() : nomeFile() + '-' + (inSezione && $('sezione-tutti').checked ? 'sezione' : inSezione ? 'sezione-' + pianoOra()?.nome.replace(/[^\p{L}\p{N}]+/gu, '-') : $('piani').selectedOptions[0]?.textContent.replace(/[^\p{L}\p{N}]+/gu, '-') || 'piano');
async function immagine(tipo = 'image/png') {
  const c = document.createElement('canvas'), x = c.getContext('2d'); let da;
  if (in3d && vista) {
    const v = modello(); if (!v.length) throw new Error('Su questo piano non c\'è ancora nulla da esportare.');
    vista.adesso(); da = $('tela'); const q = Math.max(12, da.width / 70), font = `${q}px Helvetica, Arial, sans-serif`; x.font = font;
    const righe = aCapo(didascalia(scelti(pianiScelti(storia.stato)), 'muri senza spessore', v.some(k => k.tipo === 'scala') && 'scale schematiche'), da.width - 2 * q, r => x.measureText(r).width);
    c.width = da.width; c.height = Math.round(da.height + q * (1.4 * righe.length + 1));
    const stile = getComputedStyle($('tela')); x.fillStyle = stile.backgroundColor; x.fillRect(0, 0, c.width, c.height); x.drawImage(da, 0, 0);
    x.font = font; x.fillStyle = stile.color; righe.forEach((r, i) => x.fillText(r, q, da.height + q * (1.4 * i + 1.2)));
  }
  else {
    // 120 punti al metro, entro ciò che Safari su iPhone sa disegnare.
    const f = figura(), k = Math.min(120, 4000 / Math.max(f.largo, f.alto)); c.width = Math.round(f.largo * k); c.height = Math.round(f.alto * k);
    da = new Image(); const u = URL.createObjectURL(new Blob([f.testo], { type: 'image/svg+xml' }));
    try { da.src = u; await da.decode(); } finally { URL.revokeObjectURL(u); }
    x.fillStyle = '#fff'; x.fillRect(0, 0, c.width, c.height); x.drawImage(da, 0, 0, c.width, c.height);
  }
  const b = await new Promise(r => c.toBlob(r, tipo, 0.92)); if (!b) throw new Error('Il browser non ha creato l\'immagine.'); return b;
}
const prova = f => async () => { try { await f(); } catch (e) { $('stato').textContent = 'File non creato: ' + e.message; } };
$('csv').onclick = prova(() => esporta(() => scarica(Logica.csv(storia.stato), nomeFile() + '.csv', 'text/csv')));
$('svg').onclick = prova(() => { const f = figura(); esporta(() => scarica(f.testo, nomePiano() + '.svg', 'image/svg+xml')); });
// Il nome si decide prima: mentre l'immagine si prepara si può cambiare vista.
const immagineIn = (tipo, est) => prova(async () => { const nome = nomePiano() + (in3d ? '-3D' : '') + est, b = await immagine(tipo); esporta(() => scarica(b, nome, tipo)); });
$('png').onclick = immagineIn('image/png', '.png'); $('jpeg').onclick = immagineIn('image/jpeg', '.jpg');
const passo = k => { if (!libero()) return; storia[k](); disegna(); };
$('annulla').onclick = () => passo('annulla'); $('ripeti').onclick = () => passo('ripeti');
$('html').onclick = () => esporta(() => { 
  const con = $('con-versioni').checked; scarica(Logica.inserisci(ORIGINALE, storia.stato, con ? versioni : []), nomeFile() + '.html', 'text/html'); salvato = storia.stato; if (con || !versioni.length) versioniSalve = versioni; bozza(); segnala();
  return versioni.length && !con ? 'Le versioni conservate non sono nella copia.' : '';
});
$('json').onclick = () => esporta(() => scarica(JSON.stringify(storia.stato, null, 2), nomeFile() + '.json', 'application/json'));
livelli.taglio = true;
for (const k in livelli) $(k + '-livello').onchange = e => {
  if (!e.target.checked && !libero()) { e.target.checked = true; return; }
  livelli[k] = e.target.checked; if (selezione().some(id => !visto(Logica.trova(storia.stato, id).tipo))) seleziona(selezione().filter(id => visto(Logica.trova(storia.stato, id).tipo))); disegna(); // Ciò che non si vede non resta scelto.
};
addEventListener('keydown', e => {
  if (!(e.metaKey || e.ctrlKey) || e.key.toLowerCase() !== 'z' || /INPUT|TEXTAREA/.test(e.target.tagName)) return;
  e.preventDefault(); passo(e.shiftKey ? 'ripeti' : 'annulla');
});
addEventListener('input', () => storia && segnala());
addEventListener('beforeunload', e => { if (storia && !tuttoSalvo()) e.preventDefault(); });
// Safari su iPhone non mostra l'avviso di chiusura: si conserva una bozza nel browser.
addEventListener('pagehide', bozza);
document.addEventListener('visibilitychange', () => { if (document.hidden) { document.activeElement?.blur?.(); bozza(); } });
function offriBozza() {
  let b, v; try { b = JSON.parse(localStorage.getItem(chiave)); v = JSON.parse(localStorage.getItem(chiave + '-versioni')); } catch {}
  // Si aggiungono solo le versioni che il file non ha, con il nord del file: se è stato tolto non deve rientrare da qui.
  try { v = v.map(k => ({ ...k, stato: Logica.conNordDi(k.stato, storia.stato) })).filter(k => !versioni.some(f => f.nome === k.nome && f.creata === k.creata)); } catch { v = null; }
  if (!v?.length) v = null;
  if (!b?.edifici) { if (!v) return; b = storia.stato; }
  try { b = Logica.conNordDi(b, storia.stato); } catch { return; }
  if (!v && JSON.stringify(b) === JSON.stringify(storia.stato)) return;
  const via = () => { try { localStorage.removeItem(chiave); localStorage.removeItem(chiave + '-versioni'); } catch {} $('bozza').hidden = true; };
  $('bozza').hidden = false;
  $('ripristina').onclick = () => { if (v) versioni = [...versioni, ...v].sort((a, c) => a.creata - c.creata); if (JSON.stringify(b) !== JSON.stringify(storia.stato)) storia.modifica(d => { for (const k in d) delete d[k]; Object.assign(d, b); }); via(); disegna(); };
  $('elimina').onclick = via;
}
try { const p = Logica.estrai(ORIGINALE); if (!p.edifici) throw new Error('Questo file non contiene un rilievo'); storia = new Logica.Cronologia(p); salvato = storia.stato; versioni = versioniSalve = Logica.versioni(ORIGINALE); $('con-versioni').checked = versioni.length > 0; chiave = `pianta-${p.id}-${p.revisione}`; disegna(); offriBozza(); }
catch (e) { $('stato').textContent = e.message; }
