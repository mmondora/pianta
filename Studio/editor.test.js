const test = require('node:test'), assert = require('node:assert/strict'), L = require('./logica.js'), E = require('./editor.js');
const vicino = (a, b) => assert.ok(Math.abs(a - b) < 1e-9, `${a} != ${b}`);
// Un muro da a a b, in pianta.
const muro = (id, a, b, altro = {}) => { const l = Math.hypot(b[0] - a[0], b[1] - a[1]), u = [(b[0] - a[0]) / l, (b[1] - a[1]) / l]; return { id, tipo: 'muro', larghezza: l, altezza: 2.7, contorno: [], provenienza: 'osservato', trasformata: [u[0], 0, u[1], 0, 0, 1, 0, 0, -u[1], 0, u[0], 0, (a[0] + b[0]) / 2, 1.35, (a[1] + b[1]) / 2, 1], ...altro }; };
// Due stanze da 4 x 3 e 3 x 3, separate da 30 cm. La porta sta nel muro est della prima.
const casa = () => ({ id: 'P', nome: 'x', versione: 19, revisione: 'R', note: [{ id: 'n1', testo: 'a' }], edifici: [{ piani: [{ id: 'F', nome: 'T', stanze: [
  { id: 'A', nome: 'Uno', oggetti: [], superfici: [muro('an', [0, 0], [4, 0]), muro('ae', [4, 0], [4, 3]), muro('as', [4, 3], [0, 3]), muro('ao', [0, 3], [0, 0]), { ...muro('po', [4, 1], [4, 1.8]), tipo: 'porta', altezza: 2.1, genitoreID: 'ae' }, { ...muro('pav', [0, 0], [4, 0]), tipo: 'pavimento' }] },
  { id: 'B', nome: 'Due', oggetti: [], superfici: [muro('bn', [4.3, 0], [7.3, 0]), muro('be', [7.3, 0], [7.3, 3]), muro('bs', [7.3, 3], [4.3, 3]), muro('bo', [4.3, 3], [4.3, 0])] }] },
  { id: 'G', nome: 'P1', stanze: [{ id: 'C', nome: 'Sopra', oggetti: [], superfici: [muro('cn', [0, 0.1], [4, 0.1])] }] }] }] });
const x = (p, id) => L.trova(p, id).trasformata[12], z = (p, id) => L.trova(p, id).trasformata[14];

test('un muro si sposta con la sua porta, il resto sta fermo', () => {
  const p = casa(); assert.deepEqual(E.sposta(p, ['ae', 'po'], [0.5, 0]).sort(), ['ae', 'po']); vicino(x(p, 'ae'), 4.5); vicino(x(p, 'po'), 4.5); vicino(x(p, 'an'), 2);
  assert.equal(L.trova(p, 'po').provenienza, 'dichiarato'); assert.equal(L.trova(p, 'an').provenienza, 'osservato'); assert.equal(E.sposta(p, ['ae'], [0, 0]), false);
});
test('una porta da sola scorre nel suo muro e non ne esce', () => {
  const p = casa(); E.sposta(p, ['po'], [2, 0.3]); vicino(x(p, 'po'), 4); vicino(z(p, 'po'), 1.7); E.sposta(p, ['po'], [0, 9]); vicino(z(p, 'po'), 2.6); E.sposta(p, ['po'], [0, -9]); vicino(z(p, 'po'), 0.4);
});
test('pavimenti e stanze intere non si spostano dallo Studio', () => {
  assert.throws(() => E.sposta(casa(), ['pav'], [1, 0]), /pavimento/); assert.throws(() => E.sposta(casa(), ['an', 'ae', 'as', 'ao'], [1, 0]), /Allinea stanze/); assert.throws(() => E.sposta(casa(), ['an'], [NaN, 0]));
});
test('la parete comune a due ambienti divisi si muove in entrambi', () => {
  const p = casa(); p.edifici[0].piani[0].stanze[1].divisaDa = 'A'; p.edifici[0].piani[0].stanze[1].superfici.push(muro('ae2', [4, 3], [4, 0]), { ...muro('po2', [4, 1.8], [4, 1]), tipo: 'porta', altezza: 2.1, genitoreID: 'ae2' });
  assert.deepEqual(E.sposta(p, ['ae'], [0.1, 0]).sort(), ['ae', 'ae2', 'po', 'po2']);
  const q = casa(); q.edifici[0].piani[0].stanze[1].divisaDa = 'A'; q.edifici[0].piani[0].stanze[1].superfici.push(muro('ae2', [4, 3], [4, 0])); E.gruppo(q, ['ae', 'an'], { altezza: 3 }); assert.equal(L.trova(q, 'ae2').altezza, 3);
});
test('la calamita chiude gli angoli e mette in fila, solo sullo stesso piano', () => {
  const p = casa(), c = E.calamita(p, ['bn'], [-0.25, 0.04]); assert.deepEqual(c.punto, [4, 0]); vicino(c.delta[0], -0.3); vicino(c.delta[1], 0);
  // In fila con il muro sud della stanza accanto, senza toccarne gli angoli.
  const s = E.calamita(p, ['bs'], [0.5, 0.09]); vicino(s.delta[1], 0); vicino(s.delta[0], 0.5); assert.equal(s.punto, null); assert.equal(s.guide.length, 1);
  assert.deepEqual(E.calamita(p, ['an'], [0, -2]).delta, [0, -2]); assert.deepEqual(E.calamita(p, ['cn'], [0, -0.09]).guide, []);
});
test('un muro si stacca dal suo angolo e scorre lungo i vicini', () => {
  const p = casa(), c = E.calamita(p, ['ae'], [-0.4, 0.05]); vicino(c.delta[0], -0.4); vicino(c.delta[1], 0); assert.equal(c.punto, null);
});
test('la calamita ferma una porta al centro del muro o al suo bordo', () => {
  const p = casa(); vicino(E.calamita(p, ['po'], [0.7, 0.05]).delta[1], 0.1); vicino(E.calamita(p, ['po'], [0, -0.9]).delta[1], -1); assert.deepEqual(E.calamita(p, ['pav'], [1, 0]).delta, [1, 0]);
});
test('misure uguali per tutti, o per nessuno', () => {
  const p = casa(); E.gruppo(p, ['an', 'ae', 'pav'], { altezza: 3 }); assert.deepEqual(['an', 'ae', 'pav', 'as'].map(k => L.trova(p, k).altezza), [3, 3, 2.7, 2.7]); vicino(L.base(L.trova(p, 'an'))[0][1], 0);
  assert.throws(() => E.gruppo(p, ['an', 'po'], { larghezza: 1 }), /porte/); assert.throws(() => E.gruppo(p, ['pav'], { altezza: 1 }));
  L.trova(p, 'as').contorno = [{ x: 0, y: 0, z: 0 }]; const c = new L.Cronologia(p); assert.throws(() => c.modifica(d => E.gruppo(d, ['an', 'as'], { altezza: 2 })), /irregolare/); assert.equal(c.stato.edifici[0].piani[0].stanze[0].superfici[0].altezza, 3);
  assert.equal(E.gruppo(casa(), ['an', 'ae'], {}), false);
});
test('ciò che sta in un muro scelto si alza una volta sola', () => { const p = casa(); E.gruppo(p, ['ae', 'po'], { su: 0.2 }); vicino(L.trova(p, 'po').trasformata[13], 1.55); });
test('si scelgono gli elementi dello stesso tipo', () => { assert.equal(E.simili(casa(), 'an', 'stanza').length, 4); assert.equal(E.simili(casa(), 'an', 'piano').length, 8); });
test('il confronto dice che cosa è cambiato', () => {
  const a = casa(), b = casa(); assert.deepEqual(E.differenze(a, b), []);
  L.stanze(b)[0].nome = 'Sala'; L.correggi(b, 'an', { larghezza: 4.2, altezza: 3 }); E.sposta(b, ['ae'], [0.12, 0]); b.note[0].testo = 'b'; b.note.push({ id: 'n2', testo: 'nuova' });
  assert.deepEqual(E.differenze(a, b).map(d => d.testo), ['Stanza: da "Uno" a "Sala"', 'Muro di Sala: larghezza da 4,00 m a 4,20 m, altezza da 2,70 m a 3,00 m', 'Muro di Sala: spostamento di 12 cm', 'Porta di Sala: spostamento di 12 cm', 'Nota: da "a" a "b"', 'Nota nuova: nuova']);
});
test('R13: una versione torna senza perdere le note nuove né la revisione', () => {
  const v = casa(), oggi = casa(); v.revisione = 'vecchia'; L.stanze(oggi)[0].nome = 'Sala'; oggi.note.push({ id: 'n2', testo: 'nuova' }); const r = E.riprendi(v, oggi);
  assert.equal(L.stanze(r)[0].nome, 'Uno'); assert.deepEqual(r.note.map(n => n.id), ['n1', 'n2']); assert.equal(r.revisione, 'R'); assert.equal(v.note.length, 1);
});
test('una linea quasi parallela a un muro si raddrizza', () => { const b = E.raddrizza(casa(), 'F', [0, 1], [5, 1.2]); vicino(b[1], 1); assert.deepEqual(E.raddrizza(casa(), 'F', [0, 0], [5, 3]), [5, 3]); assert.deepEqual(E.raddrizza(casa(), 'manca', [0, 0], [5, 0.1]), [5, 0.1]); });
// Un corridoio lungo 8 m con due stanze dall'altra parte: il muro è uno da un lato e due pezzi dall'altro, con una porta comune.
const aT = () => { const p = casa(), porta = (id, a, b, di) => ({ ...muro(id, a, b), tipo: 'porta', altezza: 2.1, genitoreID: di }); p.edifici[0].piani[0].stanze = [
  { id: 'K', nome: 'Corridoio', oggetti: [], superfici: [muro('kl', [0, 2.5], [8, 2.5]), porta('kp', [2.8, 2.5], [3.6, 2.5], 'kl'), muro('kn', [0, 0], [8, 0])] },
  { id: 'X', nome: 'Bagno', divisaDa: 'K', oggetti: [], superfici: [muro('xl', [4, 2.5], [0, 2.5]), porta('xp', [3.6, 2.5], [2.8, 2.5], 'xl')] }, { id: 'Y', nome: 'Camera', divisaDa: 'K', oggetti: [], superfici: [muro('yl', [8, 2.5], [4, 2.5])] }]; return p; };
test('un muro intero da una parte e a pezzi dall\'altra si muove tutto insieme, da qualunque pezzo si parta', () => {
  for (const id of ['kl', 'xl', 'yl']) { const p = aT(); E.sposta(p, [id], [0, 0.4]); for (const k of ['kl', 'kp', 'xl', 'xp', 'yl']) vicino(z(p, k), 2.9); vicino(z(p, 'kn'), 0); }
  const p = aT(); E.sposta(p, ['kp'], [3, 0]); vicino(x(p, 'kp'), 3.6); vicino(x(p, 'xp'), 3.6);
});
test('correggere una parete comune la cambia in entrambi gli ambienti e non la sdoppia', () => {
  const p = aT(); assert.equal(E.correggi(p, 'xl', { altezza: 2.9 }), true); assert.deepEqual(['xl', 'kl', 'yl'].map(k => L.trova(p, k).altezza), [2.9, 2.9, 2.9]); assert.equal(L.trova(p, 'kl').larghezza, 8); E.sposta(p, ['yl'], [0, 0.5]); vicino(z(p, 'xl'), 3); vicino(z(p, 'kl'), 3);
  E.correggi(p, 'xp', { lungo: 0.1 }); vicino(x(p, 'xp'), x(p, 'kp'));
});
test('due muri accostati di stanze diverse restano due muri', () => { const p = casa(), c = E.calamita(p, ['bo'], [-0.28, 0]); vicino(c.delta[0], -0.3); E.sposta(p, ['bo'], c.delta); assert.deepEqual(E.sposta(p, ['bo'], [0.5, 0]), ['bo']); vicino(x(p, 'ae'), 4); });
test('una porta allargata resta nel suo muro, o non si allarga', () => { const p = aT(); E.gruppo(p, ['xp'], { larghezza: 3 }); vicino(x(p, 'xp'), 2.5); vicino(x(p, 'kp'), 2.5); assert.throws(() => E.gruppo(p, ['xp'], { larghezza: 5 }), /non sta nel suo muro/); });
