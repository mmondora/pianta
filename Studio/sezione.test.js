const test = require('node:test'), assert = require('node:assert/strict'), S = require('./sezione.js'), Solido = require('./solido.js');
const vicino = (a, b, e = 1e-6) => assert.ok(Math.abs(a - b) < e, `${a} != ${b}`);
const T = (x, y, z, a = 0) => { const c = Math.cos(a), s = Math.sin(a); return [c, 0, s, 0, 0, 1, 0, 0, -s, 0, c, 0, x, y, z, 1]; };
const sup = (id, tipo, w, h, t, altro = {}) => ({ id, tipo, larghezza: w, altezza: h, contorno: [], provenienza: 'osservato', affidabilita: 'alta', scansione: { larghezza: w, altezza: h }, trasformata: t, ...altro });
const piatto = (x, y, z) => [1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, x, y, z, 1];
// Una stanza di l per p metri con un angolo in (x, z): muri n, s (lungo X) e o, e (lungo Z).
const stanza = (id, nome, x, z, l, p, y = 0, h = 2.7, altre = []) => ({ id, nome, oggetti: [], superfici: [
  sup(id + '-n', 'muro', l, h, T(x + l / 2, y + h / 2, z)), sup(id + '-s', 'muro', l, h, T(x + l / 2, y + h / 2, z + p)),
  sup(id + '-o', 'muro', p, h, T(x, y + h / 2, z + p / 2, Math.PI / 2)), sup(id + '-e', 'muro', p, h, T(x + l, y + h / 2, z + p / 2, Math.PI / 2)),
  sup(id + '-p', 'pavimento', l, p, piatto(x + l / 2, y, z + p / 2)), ...altre] });
// Terra: sala 4x3 con finestra a ovest, porta verso la cucina 3x3. Primo piano: camera 4x3 a quota 2,95.
const casa = () => ({ nome: 'Prova', dimostrativa: true, scale: [], edifici: [{ piani: [
  { id: 't', nome: 'Terra', stanze: [
    { ...stanza('sala', 'Sala', 0, 0, 4, 3, 0, 2.7, [sup('fin', 'finestra', 1.2, 1.4, T(0, 1.6, 1.5, Math.PI / 2), { genitoreID: 'sala-o' }), sup('por', 'porta', 0.8, 2.1, T(4, 1.05, 1.5, Math.PI / 2), { genitoreID: 'sala-e' })]), oggetti: [{ id: 'tav', categoria: 'tavolo', dimensioni: { x: 1, y: 0.8, z: 0.6 }, trasformata: T(2, 0.4, 0.8) }] },
    stanza('cuc', 'Cucina', 4.1, 0, 3, 3, 0, 2.7, [sup('ape', 'apertura', 0.8, 2.1, T(4.1, 1.05, 1.5, Math.PI / 2), { genitoreID: 'cuc-o' })])] },
  { id: 'u', nome: 'Primo', stanze: [stanza('cam', 'Camera', 0, 0, 4, 3, 2.95, 2.5)] }] }] });
const pezzi = (p, piani, o) => Solido.pezzi(p, piani, o), taglia = (p, A, B, o) => S.taglia(p, pezzi(p), A, B, o);
const trova = (r, id) => r.tagliati.find(k => k.id === id), y = k => k.segmenti.map(s => s.map(q => q[1]).sort((a, b) => a - b)).sort((a, b) => a[0] - b[0]);
const area = q => Math.abs(q.reduce((t, a, i) => { const b = q[(i + 1) % q.length]; return t + a[0] * b[1] - b[0] * a[1]; }, 0)) / 2;
const finito = x => { if (typeof x === 'number') assert.ok(Number.isFinite(x)); else if (x && typeof x === 'object') Object.values(x).forEach(finito); };
const VUOTA = { tagliati: [], vista: [], stanze: [], quote: [], altezze: [], limiti: null };

test('due stanze e due piani: muri, vuoti, pavimenti, quote e altezze', () => {
  const r = taglia(casa(), [-1, 1.5], [9, 1.5]);
  assert.deepEqual(r.tagliati.map(k => k.id).sort(), ['cam-e', 'cam-o', 'cam-p', 'cuc-e', 'cuc-o', 'cuc-p', 'fin', 'por', 'sala-e', 'sala-o', 'sala-p']);
  // Il muro con la finestra resta sotto e sopra; quello con la porta solo sopra.
  const [sotto, sopra] = y(trova(r, 'sala-o')); vicino(sotto[0], 0); vicino(sotto[1], 0.9); vicino(sopra[0], 2.3); vicino(sopra[1], 2.7);
  const e = y(trova(r, 'sala-e')); assert.equal(e.length, 1); vicino(e[0][0], 2.1); vicino(e[0][1], 2.7); assert.equal(y(trova(r, 'cuc-o')).length, 1);
  vicino(y(trova(r, 'fin'))[0][0], 0.9); vicino(y(trova(r, 'por'))[0][1], 2.1); vicino(trova(r, 'fin').segmenti[0][0][0], 1);
  // Il pavimento, fatto di due triangoli, dà un solo segmento.
  assert.equal(trova(r, 'sala-p').segmenti.length, 1);
  assert.deepEqual(r.stanze.map(t => [t.nome, t.piano, t.da, t.a, t.y].map(x => typeof x === 'number' ? +x.toFixed(6) : x)), [['Sala', 'Terra', 1, 5, 0], ['Cucina', 'Terra', 5.1, 8.1, 0], ['Camera', 'Primo', 1, 5, 2.95]]);
  assert.deepEqual(r.quote.map(q => q.testo), ['0,00 m', '+2,95 m']); assert.deepEqual(r.altezze.map(h => [h.testo, h.fonte]), [['2,70 m', 'scansione'], ['2,70 m', 'scansione'], ['2,50 m', 'scansione']]);
  vicino(r.limiti.s0, 1); vicino(r.limiti.s1, 8.1); vicino(r.limiti.y0, 0); vicino(r.limiti.y1, 5.45); finito(r);
  assert.ok(!/soffitto|Infinity|NaN/.test(JSON.stringify(r)));
});
test('si guarda a sinistra di A->B; il verso opposto è specchiato', () => {
  const a = taglia(casa(), [0, 1.5], [7, 1.5]), b = taglia(casa(), [0, 1.5], [7, 1.5], { verso: -1 }), ids = r => r.vista.map(k => k.id);
  assert.ok(ids(a).includes('sala-n') && ids(a).includes('tav') && !ids(a).includes('sala-s')); assert.ok(ids(b).includes('sala-s') && !ids(b).includes('sala-n') && !ids(b).includes('tav'));
  assert.deepEqual(b, taglia(casa(), [7, 1.5], [0, 1.5]));
  for (const k of a.tagliati) { const s = r => r.segmenti.flat().map(q => q[0]).sort((x, y) => x - y), n = s(k), o = s(trova(b, k.id)).map(x => 7 - x).reverse(); assert.equal(n.length, o.length); n.forEach((x, i) => vicino(x, o[i])); }
  assert.ok(a.stanze.find(t => t.nome === 'Sala').da < a.stanze.find(t => t.nome === 'Cucina').da && b.stanze.find(t => t.nome === 'Sala').da > b.stanze.find(t => t.nome === 'Cucina').da);
});
test('la vista va dal più lontano al più vicino, con i vuoti, entro la profondità', () => {
  const p = casa(), r = taglia(p, [0, 1.5], [7, 1.5]), i = id => r.vista.findIndex(k => k.id === id);
  assert.ok(i('sala-n') < i('tav')); vicino(r.vista[i('sala-n')].distanza, 1.5); vicino(r.vista[i('tav')].distanza, 0.4); vicino(r.vista[i('sala-n')].facce.reduce((t, f) => t + area(f), 0), 4 * 2.7);
  assert.ok(!r.vista.some(k => k.tipo === 'pavimento'), 'un pavimento in piano visto di taglio è una linea'); assert.ok(r.vista.every(k => k.facce.length && k.facce.every(f => f.length >= 3 && area(f) > 0)));
  // Della scatola si vedono solo gli spigoli davanti: un rettangolo.
  assert.equal(r.vista[i('tav')].linee.length, 4);
  assert.deepEqual(taglia(p, [0, 1.5], [7, 1.5], { profondita: 1 }).vista.map(k => k.id), ['tav']);
  // Muro forato visto di fronte: da dentro la sala, guardando a ovest.
  const o = taglia(p, [2, 3], [2, 0]); assert.ok(o.vista.some(k => k.id === 'fin')); vicino(o.vista.find(k => k.id === 'sala-o').facce.reduce((t, f) => t + area(f), 0), 3 * 2.7 - 1.2 * 1.4);
  assert.ok(taglia(p, [-1, 0.8], [9, 0.8]).tagliati.some(k => k.id === 'tav' && k.segmenti.length === 4));
});
test('chi sta davanti si disegna dopo, anche davanti a un muro obliquo più vicino al piano', () => {
  // Il muro parte dal piano di taglio e se ne allontana; la scatola è a 1 m, ma davanti al suo tratto lontano.
  const p = { edifici: [{ piani: [{ id: 'f', nome: 'T', stanze: [{ id: 'r', nome: 'R', superfici: [sup('obl', 'muro', 6, 2.7, T(3, 1.35, -2, 0.6))], oggetti: [{ id: 'sc', categoria: 'letto', dimensioni: { x: 0.6, y: 1, z: 0.4 }, trasformata: T(0.9, 0.5, -1.2) }, { id: 'die', categoria: 'letto', dimensioni: { x: 0.6, y: 1, z: 0.4 }, trasformata: T(5, 0.5, -2) }] }] }] }] };
  for (const a of [0.6, -0.6]) {
    p.edifici[0].piani[0].stanze[0].superfici[0].trasformata = T(3, 1.35, -2, a); const v = taglia(p, [0, 0], [6, 0]).vista, i = id => v.findIndex(k => k.id === id), z = x => -2 + (x - 3) * Math.tan(a);
    assert.equal(i('sc') > i('obl'), -1.2 > z(0.9)); assert.equal(i('die') > i('obl'), -2 > z(5));
  }
});
test('la casa ruotata di 30° dà lo stesso disegno', () => {
  const p = casa(), a = Math.PI / 6, c = Math.cos(a), s = Math.sin(a), g = ([x, z]) => [c * x - s * z + 5, s * x + c * z - 3], q = structuredClone(p);
  for (const st of q.edifici[0].piani.flatMap(f => f.stanze)) for (const k of [...st.superfici, ...st.oggetti]) { const m = k.trasformata; for (const i of [0, 4, 8]) [m[i], m[i + 2]] = [c * m[i] - s * m[i + 2], s * m[i] + c * m[i + 2]]; [m[12], m[14]] = g([m[12], m[14]]); }
  const u = taglia(p, [-1, 1.3], [9, 1.3]), v = taglia(q, g([-1, 1.3]), g([9, 1.3]));
  assert.deepEqual(u.tagliati.map(k => [k.id, k.segmenti.length]), v.tagliati.map(k => [k.id, k.segmenti.length])); assert.deepEqual(u.vista.map(k => k.id).sort(), v.vista.map(k => k.id).sort());
  for (const k in u.limiti) vicino(u.limiti[k], v.limiti[k]); assert.deepEqual(u.quote.map(k => k.testo), v.quote.map(k => k.testo)); assert.deepEqual(u.altezze.map(k => k.testo), v.altezze.map(k => k.testo));
  const l = S.predefinita(q, pezzi(q)); vicino(Math.atan2(l.B[1] - l.A[1], l.B[0] - l.A[0]), a, 1e-6);
});
test('fuori casa non si taglia nulla: vuoto da una parte, prospetto dall\'altra', () => {
  assert.deepEqual(taglia(casa(), [0, -2], [7, -2]), VUOTA);
  const r = taglia(casa(), [0, -2], [7, -2], { verso: -1 }); assert.equal(r.tagliati.length, 0); assert.ok(r.vista.length && r.limiti); assert.equal(r.vista.at(-1).id.slice(-2), '-n');
  assert.deepEqual(S.taglia(casa(), [], [0, 0], [1, 0]), VUOTA); assert.deepEqual(taglia(casa(), [1, 1], [1, 1]), VUOTA); assert.deepEqual(taglia(casa(), [NaN, 1], [1, 1]), VUOTA);
});
test('lungo un muro: si vede, non si taglia; entro un millimetro', () => {
  for (const z of [0, 0.0005, -0.0005]) for (const verso of [1, -1]) {
    const r = taglia(casa(), [0, z], [7, z], { verso }), m = r.vista.find(k => k.id === 'sala-n'); finito(r); assert.ok(!trova(r, 'sala-n')); assert.ok(m); assert.equal(m.distanza, 0); vicino(m.facce.reduce((t, f) => t + area(f), 0), 4 * 2.7);
  }
});
test('un taglio esatto su un vertice o sul bordo di un vuoto', () => {
  // Diagonale: passa per due angoli della sala.
  const r = taglia(casa(), [0, 0], [4, 3]); finito(r); const t = r.stanze.find(k => k.nome === 'Sala'); vicino(t.da, 0); vicino(t.a, 5); assert.equal(trova(r, 'sala-p').segmenti.length, 1);
  // Sullo stipite il muro è ancora intero.
  const b = taglia(casa(), [-1, 0.9], [9, 0.9]); assert.deepEqual(y(trova(b, 'sala-o')).map(q => q.map(x => +x.toFixed(6))), [[0, 2.7]]); assert.ok(!trova(b, 'fin'));
});
test('contorno irregolare e pavimento inclinato', () => {
  const p = casa(), st = p.edifici[0].piani[0].stanze[0], m = st.superfici.find(s => s.id === 'sala-e');
  // Mansarda: a est il muro scende da 2,7 a 1,2 lungo Z. A metà è alto 1,95 meno la porta.
  m.contorno = [[-1.5, -1.35], [1.5, -1.35], [1.5, -0.15], [-1.5, 1.35]].map(([x, y]) => ({ x, y, z: 0 })); st.superfici = st.superfici.filter(s => s.id !== 'por' && s.id !== 'sala-o');
  const f = st.superfici.find(s => s.id === 'sala-p'), a = 0.1; f.trasformata = [Math.cos(a), Math.sin(a), 0, 0, 0, 0, -1, 0, Math.sin(a), -Math.cos(a), 0, 0, 2, 0.2, 1.5, 1];
  const r = taglia(p, [0, 1.5], [7, 1.5]); finito(r); const s = y(trova(r, 'sala-e')); assert.equal(s.length, 1); vicino(s[0][1], 1.95);
  const q = trova(r, 'sala-p').segmenti; assert.equal(q.length, 1); vicino(Math.abs(q[0][1][1] - q[0][0][1]), 4 * Math.sin(a)); vicino(r.stanze.find(t => t.nome === 'Sala').y, 0.2);
  // L'altezza è quella nel punto tagliato, non quella massima; il pavimento staccato dalla base conta.
  assert.equal(r.altezze[0].testo, '1,75 m'); vicino(r.altezze[0].da, 0.2);
});
test('le altezze dicono la fonte e non si inventano', () => {
  const p = casa(), st = p.edifici[0].piani[0].stanze, h = () => S.taglia(p, pezzi(p, ['t']), [0, 1.5], [7, 1.5]).altezze.map(x => x.fonte);
  st[0].superfici.find(s => s.id === 'sala-e').aMano = { altezza: 2.7 }; for (const s of st[1].superfici) delete s.scansione; assert.deepEqual(h(), ['a mano', 'non misurata']);
  st[1].superfici = st[1].superfici.filter(s => s.tipo !== 'muro'); assert.deepEqual(h(), ['a mano']);
});
test('la stessa stanza tagliata due volte ha due tratti; pavimenti contigui uno solo', () => {
  const p = casa(), st = p.edifici[0].piani[0].stanze[0], f = st.superfici.find(s => s.id === 'sala-p');
  f.contorno = [[-2, -1.5], [-1, -1.5], [-1, 0.5], [1, 0.5], [1, -1.5], [2, -1.5], [2, 1.5], [-2, 1.5]].map(([x, y]) => ({ x, y, z: 0 }));
  const n = z => S.taglia(p, pezzi(p, ['t']), [0, z], [7, z]).stanze.filter(t => t.id === 'sala').length; assert.equal(n(2.5), 2); assert.equal(n(0.5), 1);
  delete f.contorno; f.larghezza = 2; f.trasformata = piatto(1, 0, 1.5); st.superfici.push(sup('due', 'pavimento', 2, 3, piatto(3, 0.01, 1.5))); assert.equal(n(1.4), 1); st.superfici.at(-1).trasformata = piatto(3, 0.3, 1.5); assert.equal(n(1.4), 2);
});
test('la linea proposta passa nella stanza più grande, lontana dai muri paralleli', () => {
  const p = casa(), v = pezzi(p), l = S.predefinita(p, v), t = S.predefinita(p, v, true);
  vicino(l.A[1], l.B[1]); vicino(l.A[0], 0); vicino(l.B[0], 7.1); vicino(t.A[0], t.B[0]); vicino(Math.abs(t.B[1] - t.A[1]), 3); assert.ok(t.A[0] > 0 && t.A[0] < 4);
  // Un tramezzo proprio in mezzo: la linea si sposta di almeno 15 cm.
  p.edifici[0].piani[0].stanze[0].superfici.push(sup('mez', 'muro', 3, 2.7, T(2, 1.35, 1.5))); const m = S.predefinita(p, pezzi(p)); assert.ok(Math.abs(m.A[1] - 1.5) >= 0.15 - 1e-9 && m.A[1] > 0.15 && m.A[1] < 2.85); assert.ok(S.taglia(p, pezzi(p), m.A, m.B).stanze.length >= 2);
  assert.equal(S.predefinita(p, []), null); assert.equal(S.predefinita(p, [], true), null);
});
test('duecento linee qualsiasi: mai un NaN, mai un pezzo degenere', () => {
  const p = casa(); p.scale = [{ id: 'sc', bassoID: 't', altoID: 'u', gradini: 16, partenza: { a: { x: 6, y: 0, z: 0.2 }, b: { x: 6.9, y: 0, z: 0.2 }, giri: [] }, arrivo: { a: { x: 6, y: 2.95, z: 2.9 }, b: { x: 6.9, y: 2.95, z: 2.9 }, giri: [] } }];
  let n = 7; const caso = () => (n = (n * 48271) % 2147483647) / 2147483647, v = pezzi(p);
  for (let i = 0; i < 200; i++) {
    // Una su quattro cade su coordinate intere: vertici, muri complanari, bordi.
    const c = () => i % 4 ? [caso() * 10 - 1.5, caso() * 6 - 1.5] : [Math.round(caso() * 7), Math.round(caso() * 3)], A = c(), B = c(), verso = i % 2 ? 1 : -1, r = S.taglia(p, v, A, B, { verso, profondita: i % 3 ? Infinity : 1 });
    finito(r); assert.ok(r.vista.every(k => k.facce.length && k.facce.every(f => area(f) > 0) && k.distanza >= 0)); assert.ok(r.tagliati.every(k => k.segmenti.length && k.segmenti.every(s => Math.hypot(s[1][0] - s[0][0], s[1][1] - s[0][1]) > 1e-3)));
    assert.equal(r.limiti === null, !r.tagliati.length && !r.vista.length); assert.deepEqual(r.stanze.filter(t => !(t.a > t.da)), []);
  }
});
test('un\'altezza contata dal pavimento sotto un muro alzato è ricavata, non misurata', () => {
  const L = require('./logica.js'); for (const mano of [false, true]) { const p = casa(), linea = [[-1, 1.1], [9, 1.1]], prima = S.taglia(p, pezzi(p), ...linea).altezze; assert.ok(prima.length);
    for (const s of L.stanze(p).flatMap(r => r.superfici)) if (s.tipo === 'muro') { s.scansione = { larghezza: s.larghezza, altezza: s.altezza }; if (mano) s.aMano = { altezza: s.altezza }; }
    assert.ok(S.taglia(p, pezzi(p), ...linea).altezze.every(h => h.fonte === (mano ? 'a mano' : 'scansione'))); for (const s of L.stanze(p).flatMap(r => r.superfici)) if (s.tipo === 'muro') L.correggi(p, s.id, { su: 0.3 });
    const dopo = S.taglia(p, pezzi(p), ...linea).altezze; assert.ok(dopo.length && dopo.every(h => h.fonte === 'non misurata')); }
});
