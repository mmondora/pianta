const test = require('node:test'), assert = require('node:assert/strict'), F = require('./formati.js'), S = require('./solido.js');
const vicino = (a, b, e = 1e-4) => assert.ok(Math.abs(a - b) < e, `${a} != ${b}`);
const U = n => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`, T = (x, y, z) => [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z, 1], PIANO = (x, y, z) => [1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, x, y, z, 1];
const sup = (id, tipo, w, h, t, altro = {}) => ({ id, tipo, larghezza: w, altezza: h, contorno: [], provenienza: 'osservato', affidabilita: 'alta', scansione: { larghezza: w, altezza: h }, trasformata: t, ...altro });
const ogg = (id, categoria, x, y, z, t) => ({ id, categoria, dimensioni: { x, y, z }, trasformata: t, provenienza: 'osservato', affidabilita: 'media' });
const capo = (z, y) => ({ a: { x: 0, y, z }, b: { x: 1, y, z }, giri: [] });
// Due piani; il muro 11 ha lo stesso identificatore in entrambi.
const casa = () => ({ id: U(1), nome: 'Casa dell\'Ànna \\ \u{1F3E0}\nprova', dimostrativa: true, modificata: 1700000000, bandierine: [{ latitudine: 41.8902, longitudine: 12.4922 }], edifici: [{ id: U(2), nome: 'Edificio', piani: [
  { id: U(3), nome: 'Terra', quota: 0, stanze: [{ id: U(4), nome: 'Sala', superfici: [
    sup(U(11), 'muro', 4, 2.7, T(2, 1.35, 0), { ruolo: 'portante', aMano: { larghezza: 4 } }), sup(U(12), 'finestra', 1.2, 1.4, T(2.5, 1.6, 0), { genitoreID: U(11) }), sup(U(13), 'porta', 0.8, 2.1, T(0.6, 1.05, 0), { genitoreID: U(11), scansione: undefined }), sup(U(14), 'pavimento', 4, 3, PIANO(2, 0, 1.5))],
  oggetti: [ogg(U(15), 'tavolo', 1, 0.8, 0.6, T(2, 0.4, 1)), ogg(U(16), 'frigorifero', 0.6, 1.8, 0.6, T(3.5, 0.9, 2))] }] },
  { id: U(5), nome: 'Primo', quota: 3, stanze: [{ id: U(6), nome: 'Camera', superfici: [sup(U(11), 'muro', 4, 2.7, T(2, 4.35, 0))], oggetti: [] }] }] }],
  scale: [{ id: U(20), bassoID: U(3), altoID: U(5), gradini: 15, partenza: capo(0, 0), arrivo: capo(4, 3) }] });
const triangoli = v => v.reduce((s, k) => s + k.triangoli.length, 0), righe = (t, tipo) => t.split('\n').filter(r => r.includes(`=${tipo}(`)), guid = r => /\('([^']{22})'/.exec(r)[1];

test('STL: millimetri, Z in alto, normali e avvertenze', () => {
  const p = casa(), v = S.pezzi(p), b = F.stl(p, v), w = new DataView(b), testa = Buffer.from(b, 0, 80).toString('latin1'), n = w.getUint32(80, true);
  assert.ok(!testa.startsWith('solid') && /^[\x20-\x7e]{80}$/.test(testa)); for (const x of ['Pianta', 'mm', 'Muri senza spessore', 'DATI DIMOSTRATIVI']) assert.ok(testa.includes(x), x);
  assert.equal(n, triangoli(v)); assert.equal(b.byteLength, 84 + 50 * n);
  const punti = []; for (let i = 0; i < n; i++) {
    const f = Array.from({ length: 12 }, (_, j) => w.getFloat32(84 + i * 50 + j * 4, true)), [m, a, c, d] = [0, 3, 6, 9].map(j => f.slice(j, j + 3)), u = c.map((x, j) => x - a[j]), z = d.map((x, j) => x - a[j]); punti.push(a, c, d);
    const e = [u[1] * z[2] - u[2] * z[1], u[2] * z[0] - u[0] * z[2], u[0] * z[1] - u[1] * z[0]], l = Math.hypot(...e); vicino(Math.hypot(...m), 1); e.forEach((x, j) => vicino(x / l, m[j]));
  }
  const [min, max] = S.limiti(punti); [0, -4000, 0].forEach((x, i) => vicino(min[i], x, 0.01)); [4, 0, 5.7].forEach((x, i) => vicino(max[i], x * 1000, 0.01));
  p.dimostrativa = false; assert.ok(!Buffer.from(F.stl(p, v), 0, 80).toString('latin1').includes('DIMOSTRATIVI'));
});
test('le facce guardano fuori dagli oggetti, in alto nei pavimenti e nei gradini, verso la stanza nei muri', () => {
  const p = casa(), uno = id => { const w = new DataView(F.stl(p, S.pezzi(p, [U(3)]).filter(k => k.id === id))); return Array.from({ length: w.getUint32(80, true) }, (_, i) => Array.from({ length: 12 }, (_, j) => w.getFloat32(84 + i * 50 + j * 4, true))); };
  const volume = uno(U(15)).reduce((s, f) => s + (f[3] * (f[7] * f[11] - f[8] * f[10]) + f[4] * (f[8] * f[9] - f[6] * f[11]) + f[5] * (f[6] * f[10] - f[7] * f[9])) / 6, 0); vicino(volume / 1e9, 1 * 0.8 * 0.6);
  assert.ok(uno(U(14)).every(f => f[2] > 0.99)); assert.ok(uno(U(20)).every(f => f[2] > 0.99 || f[1] > 0.99)); assert.ok(uno(U(11)).every(f => f[1] < -0.99));
});
test('PLY: metri, colori e nomi che non rompono l\'intestazione', () => {
  const p = casa(); p.nome = 'Casa\nelement vertex 9\nend_header'; const v = S.pezzi(p), b = F.ply(p, v), t = Buffer.from(b).toString('latin1'), fine = t.indexOf('end_header\n') + 11, r = t.slice(0, fine).trimEnd().split('\n');
  assert.equal(r.filter(x => x.startsWith('element')).length, 2); assert.equal(r.filter(x => x.includes('end_header')).length, 1); assert.ok(r.some(x => x.includes('DATI DIMOSTRATIVI')) && r.some(x => x.includes('Muri senza spessore')));
  const nv = +/element vertex (\d+)/.exec(t.slice(t.indexOf('\nelement') + 1))[1], nf = +/element face (\d+)/.exec(t)[1], w = new DataView(b, fine); assert.equal(nf, triangoli(v)); assert.equal(b.byteLength, fine + nv * 16 + nf * 13);
  const punti = Array.from({ length: nv }, (_, i) => [0, 4, 8].map(j => w.getFloat32(i * 16 + j, true))), [min, max] = S.limiti(punti); [0, -4, 0].forEach((x, i) => vicino(min[i], x)); [4, 0, 5.7].forEach((x, i) => vicino(max[i], x));
  assert.deepEqual([12, 13, 14].map(j => w.getUint8(j)), S.COLORI[v[0].tipo].slice(0, 3).map(x => Math.round(x * 255)));
  for (let i = 0; i < nf; i++) { assert.equal(w.getUint8(nv * 16 + i * 13), 3); for (let j = 0; j < 3; j++) assert.ok(w.getInt32(nv * 16 + i * 13 + 1 + j * 4, true) < nv); }
});
test('IFC: struttura, contenitori e misure', () => {
  const p = casa(), t = F.ifc(p, S.pezzi(p)), n = x => righe(t, x).length;
  for (const [x, y] of Object.entries({ IFCPROJECT: 1, IFCSITE: 1, IFCBUILDING: 1, IFCBUILDINGSTOREY: 2, IFCSPACE: 2, IFCWALL: 2, IFCSLAB: 1, IFCDOOR: 1, IFCWINDOW: 1, IFCFURNITURE: 1, IFCBUILDINGELEMENTPROXY: 1, IFCSTAIR: 1, IFCPROPERTYSET: 8, IFCELEMENTQUANTITY: 1 })) assert.equal(n(x), y, x);
  assert.ok(righe(t, 'IFCBUILDINGSTOREY')[1].endsWith(',3.);')); assert.ok(righe(t, 'IFCQUANTITYAREA')[0].includes(",12.,$)")); assert.ok(righe(t, 'IFCDOOR')[0].includes(',2.1,0.8,'));
  const dentro = righe(t, 'IFCRELCONTAINEDINSPATIALSTRUCTURE').flatMap(r => /\$,\$,\$,\(([^)]*)\)/.exec(r)[1].split(',')); assert.equal(dentro.length, 8); assert.equal(new Set(dentro).size, 8);
  // Solo le due scatole sono chiuse.
  assert.equal(righe(t, 'IFCTRIANGULATEDFACESET').filter(r => r.includes(',.T.,')).length, 2);
  for (const x of ['a mano', 'scansione', 'non misurata', 'portante']) assert.ok(t.includes(`IFCLABEL('${x}')`), x); assert.equal(righe(t, 'IFCPROPERTYSINGLEVALUE').filter(r => r.includes("'schematica'")).length, 1);
  // Un piano solo: l'altro non compare, nemmeno per nome.
  const solo = F.ifc(p, S.pezzi(p, [U(5)])); assert.ok(!solo.includes('Terra') && !solo.includes('Sala') && righe(solo, 'IFCBUILDINGSTOREY').length === 1);
});
test('IFC: testi solo ASCII, avvertenze, nessuna posizione', () => {
  const p = casa(), t = F.ifc(p, S.pezzi(p)); assert.ok(/^[\x20-\x7e\n]+$/.test(t)); assert.ok(righe(t, 'IFCPROJECT')[0].includes("'Casa dell''\\X2\\00C0\\X0\\nna \\\\ \\X4\\0001F3E0\\X0\\ prova'"));
  const testa = t.slice(0, t.indexOf('ENDSEC;')); assert.ok(testa.includes('DATI DIMOSTRATIVI') && testa.includes('Muri senza spessore') && testa.includes("'2023-11-14T22:13:20+00:00'")); assert.ok(righe(t, 'IFCPROJECT')[0].includes('DATI DIMOSTRATIVI'));
  assert.ok(!/41\.89|12\.49|IFCPERSON|IFCMAPCONVERSION/.test(t)); assert.ok(righe(t, 'IFCSITE')[0].endsWith(",'.ELEMENT.',$,$,$,$,$);".replaceAll("'", '')));
  p.dimostrativa = false; assert.ok(!F.ifc(p, S.pezzi(p)).includes('DIMOSTRATIVI'));
  p.nome = 'a\ud800b'; assert.ok(F.ifc(p, S.pezzi(p)).includes('a\\X2\\FFFD\\X0\\b'));
});
test('IFC: GlobalId stabili e unici', () => {
  const p = casa(), t = F.ifc(p, S.pezzi(p)), g = t.split('\n').filter(r => /=IFC\w+\('[0-9A-Za-z_$]{22}'/.test(r)).map(guid); assert.equal(new Set(g).size, g.length); assert.ok(g.every(x => /^[0-3]/.test(x))); assert.equal(t, F.ifc(casa(), S.pezzi(casa())));
  // Conversione standard, confrontata con ifcopenshell.guid.compress.
  const uno = casa(); uno.edifici[0].piani[0].stanze[0].superfici[3].id = 'F81D4FAE-7DEC-11D0-A765-00A0C91E6BF6'; assert.equal(guid(righe(F.ifc(uno, S.pezzi(uno)), 'IFCSLAB')[0]), '3u7K_kVUmHqATb0A397cls');
  // Lo stesso elemento conserva il suo anche esportando un piano solo, e un identificatore non standard non ferma l'esportazione.
  const muri = righe(t, 'IFCWALL').map(guid); assert.deepEqual(righe(F.ifc(p, S.pezzi(p, [U(5)])), 'IFCWALL').map(guid), [muri[1]]);
  const z = casa(); z.edifici[0].piani[0].stanze[0].superfici.push({ ...z.edifici[0].piani[0].stanze[0].superfici[0] }); z.edifici[0].piani[0].stanze[0].oggetti[0].id = 'strano'; const h = F.ifc(z, S.pezzi(z)).match(/=IFC\w+\('[0-9A-Za-z_$]{22}'/g).map(x => x.slice(-23, -1)); assert.equal(new Set(h).size, h.length);
});
test('niente da esportare o coordinate non valide: lo si dice', () => {
  const p = casa(), v = S.pezzi(p); for (const f of Object.values(F)) { assert.throws(() => f(p, []), { message: 'Non c\'è nulla da esportare' }); assert.throws(() => f(p, [{ ...v[0], triangoli: [[[0, 0, 0], [1, 0, NaN], [0, 1, 0]]] }]), /non valide/); }
});
test('nel browser si carica dopo Logica e Solido, senza ridichiararli', () => {
  const { readFileSync } = require('node:fs'), vm = require('node:vm'), q = f => readFileSync(require.resolve(f), 'utf8'), c = vm.createContext({ TextEncoder });
  for (const f of ['./logica.js', './solido.js', './formati.js']) { assert.ok(!q(f).includes('</scr' + 'ipt')); vm.runInContext(q(f), c); }
  c.p = casa(); assert.equal(vm.runInContext('Formati.ifc(p, Solido.pezzi(p))', c), F.ifc(casa(), S.pezzi(casa())));
});
test('IFC: senza i pavimenti non esce nemmeno la loro area', () => { const p = casa(), v = S.pezzi(p); assert.ok(F.ifc(p, v).includes('IFCQUANTITYAREA')); assert.ok(!F.ifc(p, v.filter(k => k.tipo !== 'pavimento')).includes('IFCQUANTITYAREA')); });
