const test = require('node:test'), assert = require('node:assert/strict'), L = require('./logica.js');
const S = (id, tipo, t, w = 4, h = 2.7) => ({ id, tipo, larghezza: w, altezza: h, contorno: [], provenienza: 'osservato', trasformata: t });
const dati = () => ({ nome: 'x', note: [], edifici: [{ piani: [{ stanze: [{ id: 'r', superfici: [
  S('m', 'muro', [0, 0, -1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 4, 1.35, 1.5, 1], 3), S('p', 'pavimento', [1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, 2, 0, 1.5, 1], 4, 3)] }] }] }] });
test('area del pavimento', () => assert.ok(Math.abs(L.areaPavimento(L.stanze(dati())[0]) - 12) < 1e-9));
test('la correzione segue il muro e cambia provenienza', () => {
  const d = dati(); L.correggi(d, 'm', { larghezza: 3.2, lungo: 0.5 });
  const s = L.trova(d, 'm'); assert.equal(s.larghezza, 3.2); assert.equal(s.trasformata[14], 1); assert.equal(s.trasformata[12], 4); assert.equal(s.provenienza, 'dichiarato');
});
test('misure assurde rifiutate senza toccare la cronologia', () => {
  const c = new L.Cronologia(dati()); assert.throws(() => c.modifica(d => L.correggi(d, 'm', { larghezza: -1 })));
  assert.equal(c.i, 0); assert.deepEqual(c.stato, dati());
});
test('annulla e ripeti', () => {
  const c = new L.Cronologia(dati()); c.modifica(d => { d.nome = 'y'; }); c.annulla(); assert.equal(c.stato.nome, 'x'); c.ripeti(); assert.equal(c.stato.nome, 'y');
});
test('testo ostile non esce dallo script', () => {
  const d = dati(); d.nome = '</script><script>alert(1)</script>$&';
  const h = L.inserisci('<a><script id="pianta-dati" type="application/json">{}</script></a>', d);
  assert.ok(!h.includes('alert(1)</script>')); assert.deepEqual(L.estrai(h), d);
});
const vicino = (a, b) => assert.ok(Math.abs(a - b) < 1e-9, `${a} != ${b}`);
test('correggere l\'altezza lascia ferma la base', () => {
  const d = dati(); L.correggi(d, 'm', { altezza: 3 });
  const s = L.trova(d, 'm'); vicino(L.base(s)[0][1], 0); vicino(s.trasformata[13], 1.5);
});
test('applicare senza cambiamenti non tocca nulla', () => {
  const c = new L.Cronologia(dati()); c.modifica(d => L.correggi(d, 'm', {})); assert.equal(c.i, 0); assert.deepEqual(c.stato, dati());
});
test('le aperture seguono il muro spostato', () => {
  const d = dati(), porta = { ...S('d', 'porta', [0, 0, -1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 4, 1.05, 1.5, 1], 0.8, 2.1), genitoreID: 'm' };
  L.stanze(d)[0].superfici.push(porta); L.correggi(d, 'm', { lungo: 1 }); vicino(L.trova(d, 'd').trasformata[14], 0.5);
});

test('la misura a mano conserva la scansione e si può togliere', () => {
  const d = dati(), s = L.trova(d, 'm'); s.scansione = { larghezza: 3, altezza: 2.7 };
  L.correggi(d, 'm', { larghezza: 3.1, altezza: 2.8 });
  assert.deepEqual([s.larghezza, s.aMano, s.scansione, s.provenienza], [3.1, { larghezza: 3.1, altezza: 2.8 }, { larghezza: 3, altezza: 2.7 }, 'osservato']);
  L.correggi(d, 'm', { larghezza: null, altezza: null });
  assert.equal(s.larghezza, 3); assert.ok(!('aMano' in s)); vicino(L.base(s)[0][1], 0); vicino(s.trasformata[13], 1.35);
});
test('un contorno rettangolare segue la misura, uno irregolare la rifiuta', () => {
  const d = dati(), s = L.trova(d, 'm');
  s.contorno = [[-1.5, -1.35], [1.5, -1.35], [1.5, 1.35], [-1.5, 1.35]].map(([x, y]) => ({ x, y, z: 0 }));
  L.correggi(d, 'm', { larghezza: 4 }); vicino(s.contorno[1].x, 2);
  s.contorno[2].y = 0.5; assert.throws(() => L.correggi(d, 'm', { larghezza: 5 })); assert.equal(s.larghezza, 4);
});
test('una misura uguale alla scansione viene registrata', () => {
  const d = dati(); assert.equal(L.correggi(d, 'm', { larghezza: 3 }), true); assert.deepEqual(L.trova(d, 'm').aMano, { larghezza: 3 });
  assert.equal(L.correggi(d, 'm', { larghezza: 3 }), false); assert.throws(() => L.correggi(d, 'm', { larghezza: null }));
});
test('la scala si disegna come nell\'app', () => {
  const c = (x, v) => ({ a: { x, y: 0, z: 0.5 }, b: { x, y: 0, z: 1.5 }, verso: { x: v, y: 0, z: 0 }, giri: [], stanzaID: 'r' });
  const s = { bassoID: 'giu', altoID: 'su', partenza: c(1, 1), arrivo: c(5, -1), gradini: 15 };
  const a = L.segnoScala(s, 'giu', 'Attico'), b = L.segnoScala(s, 'su', 'P1');
  assert.equal(a.linee.length, 17); assert.deepEqual(a.freccia, b.freccia); assert.equal(a.scritta, 'sale: Attico, 15 gradini'); assert.ok(a.completa);
  delete s.arrivo; assert.equal(L.segnoScala(s, 'su', 'P1'), null); assert.equal(L.segnoScala(s, 'giu', 'x').completa, false); assert.equal(L.segnoScala(s, 'altro', 'x'), null);
});

test('con il nord noto la pianta gira come nell\'app', () => {
  // 90° in senso orario: ciò che era a sinistra (nord) va in alto.
  const [x, z] = L.gira(90)([-1, 0]); vicino(x, 0); vicino(z, -1);
  assert.deepEqual(L.gira(0)([3, 4]), [3, 4]);
  assert.equal(L.nord({ gradi: 90, errore: 7.2, fonte: 'bussola', suo: false, avviso: 'x' }), 'Nord in alto: bussola di un altro piano, errore stimato ± 8°, x');
  assert.equal(L.nord({ gradi: 1, fonte: 'aMano', suo: true }), 'Nord in alto: indicazione a mano'); assert.equal(L.nord(undefined), '');
});

test('una bozza non riporta il nord tolto o corretto sul telefono', () => {
  const p = o => ({ edifici: [{ piani: [{ id: 'a', nome: 'x', ...(o && { orientamento: o }) }] }] });
  assert.deepEqual(L.conNordDi(p({ gradi: 9 }), p()), p()); assert.deepEqual(L.conNordDi(p({ gradi: 9 }), p({ gradi: 3 })), p({ gradi: 3 })); assert.deepEqual(L.conNordDi(p(), p({ gradi: 3 })), p({ gradi: 3 }));
});

test('il CSV si apre in un foglio italiano e nessun nome diventa una formula', () => {
  const d = dati(), st = L.stanze(d)[0]; d.edifici[0].piani[0].nome = 'Terra; "nord"'; st.nome = '=1+1'; L.trova(d, 'm').aMano = { larghezza: 3 };
  const t = L.csv(d); assert.ok(t.startsWith('\ufeffPiano;')); const r = t.trim().split('\r\n'); assert.equal(r.length, 1 + 1 + 2);
  assert.equal(r[1], `"Terra; ""nord""";'=1+1;stanza;;;;;;12,000;`); assert.ok(r[2].includes(';muro;;3,000;a mano;2,700;non misurata;8,100;'), r[2]);
});

test('le versioni stanno nel file solo se richiesto e non toccano il rilievo', () => {
  const h = '<a><script id="pianta-dati" type="application/json">{}</script><script id="pianta-versioni" type="application/json">[]</script></a>', d = dati(), v = [{ nome: '</script>', creata: 1, stato: { ...dati(), nome: 'SEGRETO' } }];
  const con = L.inserisci(h, d, v); assert.deepEqual(L.versioni(con), v); assert.deepEqual(L.estrai(con), d);
  const senza = L.inserisci(con, d); assert.ok(!senza.includes('SEGRETO')); assert.deepEqual(L.versioni(senza), []); assert.deepEqual(L.versioni('<a>'), []);
});
