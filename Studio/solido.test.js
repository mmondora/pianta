const test = require('node:test'), assert = require('node:assert/strict'), S = require('./solido.js');
const area = q => Math.abs(q.reduce((t, a, i) => { const b = q[(i + 1) % q.length]; return t + a[0] * b[1] - b[0] * a[1]; }, 0)) / 2, somma = v => v.reduce((t, q) => t + area(q), 0);
const vicino = (a, b, e = 1e-6) => assert.ok(Math.abs(a - b) < e, `${a} != ${b}`);
const sup = (id, tipo, w, h, t, altro = {}) => ({ id, tipo, larghezza: w, altezza: h, contorno: [], provenienza: 'osservato', affidabilita: 'alta', trasformata: t, ...altro });
const T = (x, y, z) => [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z, 1], girata = (x, y, z) => [-1, 0, 0, 0, 0, 1, 0, 0, 0, 0, -1, 0, x, y, z, 1];
const casa = () => ({ nome: 'Casa\nv 0 0 0', dimostrativa: true, edifici: [{ piani: [{ id: 'f', nome: 'Terra', stanze: [{ id: 'r', nome: 'Sala', oggetti: [{ id: 'o', categoria: 'tavolo', dimensioni: { x: 1, y: 0.8, z: 0.6 }, trasformata: T(2, 0.4, 1) }], superfici: [
  sup('m', 'muro', 4, 2.7, T(2, 1.35, 0)), sup('w', 'finestra', 1.2, 1.4, girata(2, 1.6, 0), { genitoreID: 'm' }), sup('d', 'porta', 0.8, 2.1, T(0.6, 1.05, 0.05)), sup('a', 'apertura', 0.5, 2, T(3.5, 1, 0), { genitoreID: 'm' }),
  sup('p', 'pavimento', 4, 3, [1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, 2, 0, 1.5, 1])] }] }] }] });

test('un poligono meno i buchi conserva l\'area, anche inclinato o a L', () => {
  vicino(somma(S.trapezi([[0, 0], [4, 0], [4, 3], [0, 3]], [{ x0: 1, x1: 2, y0: 1, y1: 2 }])), 11);
  const mansarda = [[0, 0], [4, 0], [4, 1], [0, 3]]; vicino(somma(S.trapezi(mansarda, [])), 8);
  // La finestra esce in parte dal lato inclinato: si toglie solo ciò che sta dentro.
  const v = somma(S.trapezi(mansarda, [{ x0: 2, x1: 4, y0: 0.5, y1: 3 }])); vicino(v, 8 - 2);
  vicino(somma(S.trapezi([[0, 0], [4, 0], [4, 2], [2, 2], [2, 4], [0, 4]], [])), 12);
  // Buchi sovrapposti, buco che copre tutto, buco fuori.
  vicino(somma(S.trapezi([[0, 0], [4, 0], [4, 3], [0, 3]], [{ x0: 1, x1: 3, y0: 0, y1: 2 }, { x0: 2, x1: 3, y0: 1, y1: 2 }])), 8);
  assert.equal(S.trapezi([[0, 0], [4, 0], [4, 3], [0, 3]], [{ x0: 0, x1: 4, y0: 0, y1: 3 }]).length, 0);
  vicino(somma(S.trapezi([[0, 0], [4, 0], [4, 3], [0, 3]], [{ x0: 5, x1: 6, y0: 0, y1: 1 }])), 12);
});
const area3 = t => t.reduce((s, [a, b, c]) => { const u = b.map((x, i) => x - a[i]), v = c.map((x, i) => x - a[i]); return s + Math.hypot(u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]) / 2; }, 0);
test('il muro ha i vuoti di porte, finestre e aperture', () => {
  const v = S.pezzi(casa()), muro = v.find(k => k.id === 'm'); vicino(area3(muro.triangoli), 4 * 2.7 - 1.2 * 1.4 - 0.8 * 2.1 - 0.5 * 2);
  assert.ok(!v.some(k => k.tipo === 'apertura') && v.some(k => k.id === 'w') && v.find(k => k.id === 'o').triangoli.length === 12);
  assert.ok(!S.pezzi(casa(), ['f'], { oggetti: false }).some(k => k.tipo === 'oggetto')); assert.equal(S.pezzi(casa(), ['altro']).length, 0);
});
test('le scale hanno gradini fino al piano di sopra', () => {
  const p = casa(), capo = (z, y) => ({ a: { x: 0, y, z }, b: { x: 1, y, z }, giri: [] }); p.scale = [{ id: 's', bassoID: 'f', altoID: 'g', gradini: 15, partenza: capo(0, 0), arrivo: capo(4, 3) }];
  const s = S.pezzi(p).find(k => k.tipo === 'scala'), [min, max] = S.limiti(s.triangoli.flat()); vicino(min[1], 0); vicino(max[1], 3); vicino(max[2], 4); assert.equal(s.triangoli.length, 60);
  p.scale[0].arrivo = null; assert.ok(!S.pezzi(p).some(k => k.tipo === 'scala'));
});
test('il GLB è ben formato e dice da dove vengono i dati', () => {
  const p = casa(), b = S.glb(p, S.pezzi(p)), w = new DataView(b); assert.equal(w.getUint32(0, true), 0x46546C67); assert.equal(w.getUint32(8, true), b.byteLength);
  const n = w.getUint32(12, true), g = JSON.parse(new TextDecoder().decode(new Uint8Array(b, 20, n))); assert.equal(n % 4, 0); assert.equal(w.getUint32(20 + n, true), g.buffers[0].byteLength); assert.equal(20 + n + 8 + g.buffers[0].byteLength, b.byteLength);
  assert.ok(g.nodes.some(k => k.name === 'Sala' && k.children.length === 5)); const m = g.nodes.find(k => k.extras?.id === 'm'); assert.equal(m.extras.provenienza, 'osservato'); assert.ok(g.asset.extras.avviso.includes('dimostrativi'));
  // Ogni nodo compare una volta sola nell'albero.
  const figli = [...g.scenes[0].nodes, ...g.nodes.flatMap(k => k.children ?? [])]; assert.equal(new Set(figli).size, g.nodes.length); assert.equal(figli.length, g.nodes.length);
  assert.throws(() => S.glb(p, []));
});
test('nell\'OBJ un nome non diventa un comando', () => {
  const o = S.obj(casa(), S.pezzi(casa())), r = o.split('\n'); assert.equal(r.filter(x => x.startsWith('v ')).length, 3 * r.filter(x => x.startsWith('f ')).length); assert.ok(r[0].startsWith('# Pianta - Casa_v_0_0_0'));
});
test('si tocca il pezzo più vicino, sotto il taglio', () => {
  const v = S.pezzi(casa()); assert.equal(S.colpito(v, [3, 2.6, 5], [0, 0, -1]).id, 'm'); assert.equal(S.colpito(v, [3, 2.6, 5], [0, 0, -1], 2), null);
  assert.equal(S.colpito(v, [2, 1.6, 5], [0, 0, -1]).id, 'w'); assert.equal(S.colpito(v, [3.5, 1, 5], [0, 0, -1]), null);
  // Da fuori il muro davanti non conta: si tocca ciò che c'è dietro. Da dentro sì.
  assert.equal(S.colpito(v, [2, 0.4, -5], [0, 0, 1]).id, 'm'); assert.equal(S.colpito(v, [2, 0.4, -5], [0, 0, 1], Infinity, true).id, 'o'); assert.equal(S.colpito(v, [3, 2.6, 2], [0, 0, -1], Infinity, true).id, 'm');
});
