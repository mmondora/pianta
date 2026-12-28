// Giro completo in Chrome: Swift esporta, il browser modifica e scarica, Swift rilegge. Dati simulati.
import { spawn, execFileSync } from 'node:child_process';
import { mkdtempSync, readdirSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import assert from 'node:assert/strict';
const radice = new URL('..', import.meta.url).pathname, dir = mkdtempSync(join(tmpdir(), 'pianta-'));
const swift = env => execFileSync('swift', ['test', '--package-path', join(radice, 'PiantaCore'), '--filter', 'browser'],
  { env: { ...process.env, PIANTA_DIR: dir, PIANTA_STUDIO: join(radice, 'App/Risorse/Studio.html'), ...env }, stdio: 'pipe' });
const pausa = ms => new Promise(r => setTimeout(r, ms));
const arrivato = async nome => { for (let i = 0; i < 100; i++) { if (readdirSync(dir).includes(nome)) return true; await pausa(100); } return false; };
swift({ PIANTA_FASE: 'esporta' });
const chrome = spawn(process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  ['--headless=new', '--enable-unsafe-swiftshader', '--remote-debugging-port=0', '--no-first-run', `--user-data-dir=${join(dir, 'profilo')}`, '--window-size=1280,900', 'about:blank'], { stdio: 'ignore' });
try {
  let porta;
  for (let i = 0; i < 100 && !porta; i++) { await pausa(100); try { porta = readFileSync(join(dir, 'profilo/DevToolsActivePort'), 'utf8').split('\n')[0]; } catch {} }
  const pagina = (await (await fetch(`http://127.0.0.1:${porta}/json`)).json()).find(t => t.type === 'page');
  const ws = new WebSocket(pagina.webSocketDebuggerUrl); await new Promise(r => { ws.onopen = r; });
  let n = 0; const attese = new Map(), errori = [];
  ws.onmessage = e => { const d = JSON.parse(e.data); if (d.method === 'Runtime.exceptionThrown') errori.push(d.params.exceptionDetails); if (d.method === 'Log.entryAdded' && d.params.entry.level === 'error') errori.push(d.params.entry.text); attese.get(d.id)?.(d); };
  const cdp = (method, params = {}) => new Promise((ok, ko) => { const id = ++n; attese.set(id, d => d.error ? ko(new Error(d.error.message)) : ok(d.result)); ws.send(JSON.stringify({ id, method, params })); });
  const js = async expression => { const r = await cdp('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception.description); return r.result.value; };
  await cdp('Runtime.enable'); await cdp('Log.enable'); await cdp('Page.enable');
  await cdp('Browser.setDownloadBehavior', { behavior: 'allow', downloadPath: dir });
  await cdp('Page.navigate', { url: 'file://' + join(dir, 'esportato.html') }); await pausa(800);
  assert.equal(await js('document.querySelectorAll("#stanze input").length'), 2);
  assert.equal(await js('document.documentElement.outerHTML.includes("PRIVATA")'), false);
  // Il soggiorno è largo 4 m e la casa 7 x 3: con il nord a sinistra la pianta gira di 90° e diventa più alta che larga.
  assert.ok(await js(`(b=>b.width<b.height)($('pianta').viewBox.baseVal)`), 'pianta non girata');
  assert.equal(await js(`$('nord').textContent`), 'Nord in alto: bussola, errore stimato ± 8°'); assert.ok(await js(`!!$('segnonord')`));
  // Vista 3D: si vede, si tocca, si taglia e si esporta, senza cambiare il rilievo.
  await js(`$('vista-3d').click()`); await pausa(400);
  assert.ok(await js(`+$('tela').dataset.pezzi > 8`), 'modello 3D vuoto: ' + await js(`$('aiuto3d').textContent`));
  // Dall'alto il nord sta dove lo mette la pianta: "avanti" sullo schermo, girato come la pianta, va in alto.
  const versi = await js(`(() => {
    const avanti = () => { const a = [...vista.camera.c]; vista.passo(1, 0); const b = vista.camera.c; return [b[0] - a[0], b[2] - a[2]]; }, r = {};
    r.nord = [0, 30, 90, 200].map(g => { vista.dati(Solido.pezzi(storia.stato), { scelto: null, modo: 'aperto', nord: g, taglio: Infinity }); vista.vai('alto'); return Logica.gira(g)(avanti()); });
    const gira = f => { vista.vai('interno'); const a = avanti(); f(); const b = avanti(); return a[0] * b[1] - a[1] * b[0]; };
    r.sinistra = [() => document.querySelector('[data-passo=gira-sinistra]').click(), () => $('tela').dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowLeft' }))].map(gira);
    r.destra = [() => document.querySelector('[data-passo=gira-destra]').click(), () => $('tela').dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowRight' }))].map(gira);
    disegna(); vista.vai('orbita'); return r; })()`);
  for (const [x, z] of versi.nord) assert.ok(Math.abs(x) < 1e-6 && Math.abs(z + 1) < 1e-6, 'nord fuori posto nel 3D: ' + JSON.stringify(versi.nord));
  assert.ok(versi.sinistra.every(k => k < -0.01) && versi.destra.every(k => k > 0.01), 'da dentro si gira dalla parte sbagliata: ' + JSON.stringify(versi));
  // Se il browser toglie il contesto e lo ridà, il modello si ridisegna.
  const pieno = `(() => { vista.adesso(); const g = $('tela').getContext('webgl'), b = new Uint8Array(g.drawingBufferWidth * g.drawingBufferHeight * 4); g.readPixels(0, 0, g.drawingBufferWidth, g.drawingBufferHeight, g.RGBA, g.UNSIGNED_BYTE, b); let n = 0; for (let i = 3; i < b.length; i += 4) n += b[i] > 0; return n; })()`;
  const prima3d = await js(pieno); assert.ok(prima3d > 1000, 'niente disegnato');
  await js(`perso = $('tela').getContext('webgl').getExtension('WEBGL_lose_context'); perso.loseContext()`); await pausa(200); await js('perso.restoreContext()'); await pausa(400);
  assert.equal(await js(pieno), prima3d, 'il 3D non torna dopo la perdita del contesto');
  // Un tocco altrove non butta le misure scritte.
  assert.equal(await js(`(() => { const s = Logica.stanze(storia.stato)[0].superfici.find(s => s.tipo === 'muro'); scegli(s.id); const i = document.querySelector('#dettagli input'); i.value = '4.25'; i.dispatchEvent(new Event('input', { bubbles: true })); scegli(null);
    const ok = scelta === s.id && document.querySelector('#dettagli input').value === '4.25' && /Applica o Scarta/.test($('stato').textContent); [...document.querySelectorAll('#dettagli button')].find(b => b.textContent === 'Scarta').click(); scegli(null); return ok && scelta === null; })()`), true, 'misure scritte perse con un tocco');
  const colorati = () => js(`(()=>{vista.adesso();const t=$('tela'),g=t.getContext('webgl'),b=new Uint8Array(t.width*t.height*4);g.readPixels(0,0,t.width,t.height,g.RGBA,g.UNSIGNED_BYTE,b);let n=0;for(let i=3;i<b.length;i+=4)if(b[i])n++;return n/(t.width*t.height)})()`);
  const tinta = () => js(`(()=>{vista.adesso();const t=$('tela'),g=t.getContext('webgl'),b=new Uint8Array(t.width*t.height*4);g.readPixels(0,0,t.width,t.height,g.RGBA,g.UNSIGNED_BYTE,b);let n=0;for(const x of b)n=(n*31+x)>>>0;return n})()`);
  for (const k of ['orbita', 'assonometria', 'alto', 'interno']) {
    await js(`document.querySelector('[data-camera=${k}]').click()`); const c = await colorati(); assert.ok(c > 0.08, `${k}: disegno quasi vuoto ${c}`);
    await js(`$('aspetto').value='solido';$('aspetto').dispatchEvent(new Event('change'))`); const pieno = await tinta(); await js(`$('aspetto').value='aperto';$('aspetto').dispatchEvent(new Event('change'))`);
    if (k === 'orbita') assert.notEqual(await tinta(), pieno, 'i muri davanti restano');
    if (process.env.IMMAGINI) writeFileSync(join(process.env.IMMAGINI, `3d-${k}.png`), Buffer.from((await cdp('Page.captureScreenshot')).data, 'base64'));
  }
  const prima = await js(`vista.camera.c.join()`); await js(`document.querySelector('[data-passo=avanti]').click()`); assert.notEqual(await js(`vista.camera.c.join()`), prima);
  await js(`document.querySelector('[data-camera=alto]').click()`); await pausa(100);
  const [cx, cy] = await js(`(r=>[r.x+r.width/2,r.y+r.height/2])($('tela').getBoundingClientRect())`);
  for (const type of ['mousePressed', 'mouseReleased']) await cdp('Input.dispatchMouseEvent', { type, x: cx, y: cy, button: 'left', clickCount: 1 });
  assert.ok(['Pavimento', 'Muro'].includes(await js(`document.querySelector('#dettagli h3')?.textContent`)), 'tocco nel 3D senza effetto');
  await js(`document.querySelector('[data-camera=orbita]').click();$('taglio').value=40;$('taglio').dispatchEvent(new Event('input'))`); const tagliato = await colorati();
  await js(`$('taglio').value=100;$('taglio').dispatchEvent(new Event('input'))`); assert.ok(tagliato < await colorati(), 'il taglio non toglie nulla');
  await js(`$('aspetto').value='fili';$('aspetto').dispatchEvent(new Event('change'))`); assert.ok(await colorati() > 0.001); await js(`$('aspetto').value='solido';$('aspetto').dispatchEvent(new Event('change'))`);
  await cdp('Emulation.setDeviceMetricsOverride', { width: 390, height: 844, deviceScaleFactor: 2, mobile: false }); await pausa(200);
  assert.equal(await js('document.documentElement.scrollWidth > innerWidth'), false, 'scorrimento orizzontale nel 3D');
  if (process.env.IMMAGINI) writeFileSync(join(process.env.IMMAGINI, '3d-telefono.png'), Buffer.from((await cdp('Page.captureScreenshot')).data, 'base64'));
  await cdp('Emulation.clearDeviceMetricsOverride');
  await js(`$('glb').click()`); await pausa(500); await js(`$('obj').click()`); await pausa(500);
  for (const est of ['.glb', '.obj']) { const f = readdirSync(dir).find(f => f.endsWith(est)); assert.ok(f, est + ' non scaricato'); if (process.env.IMMAGINI) writeFileSync(join(process.env.IMMAGINI, 'casa' + est), readFileSync(join(dir, f))); }
  await js(`$('png').click()`); await pausa(500); assert.equal(await js(`$('svg').hidden`), true);
  await js(`$('vista-2d').click()`); for (const k of ['csv', 'svg', 'png']) { await js(`$('${k}').click()`); await pausa(500); }
  const usciti = readdirSync(dir); for (const f of ['Casa-dimostrativa.csv', 'Casa-dimostrativa-Piano-terra.svg', 'Casa-dimostrativa-Piano-terra.png', 'Casa-dimostrativa-Piano-terra-3D.png']) { assert.ok(await arrivato(f), `${f} non scaricato: ${usciti} ${await js(`$('stato').textContent`)}`); if (process.env.IMMAGINI) writeFileSync(join(process.env.IMMAGINI, f), readFileSync(join(dir, f))); }
  // Un piano vuoto si dice, un carattere vietato in XML non rompe il file, il nord porta fonte ed errore, il 3D ha la sua didascalia.
  assert.deepEqual(await js(`(async () => { const vero = storia, r = {}, d = structuredClone(storia.stato), prova = async f => { try { await f(); return 'creato'; } catch (e) { return e.message; } };
    d.edifici[0].piani.push({ id: 'vuoto', nome: 'Vuoto', indice: 9, quota: 0, stanze: [] }); d.note[0].testo = 'a\\u000bb'; storia = new Logica.Cronologia(d); disegna();
    const x = figura().testo; r.xml = !new DOMParser().parseFromString(x, 'image/svg+xml').querySelector('parsererror'); r.nord = x.replace(/<[^>]*>/g, ' ').replace(/\\s+/g, ' ').includes('errore stimato ± 8°'); r.png = await prova(immagine);
    pianoID = 'vuoto'; disegna(); r.vuoto = await prova(async () => figura()); in3d = true; disegna(); r.vuoto3d = await prova(immagine);
    pianoID = d.edifici[0].piani[0].id; disegna(); const b = await createImageBitmap(await immagine()); r.fascia = b.height > $('tela').height && b.width === $('tela').width;
    in3d = false; storia = vero; disegna(); return r; })()`), { xml: true, nord: true, png: 'creato', vuoto: "Su questo piano non c'è ancora nulla da esportare.", vuoto3d: "Su questo piano non c'è ancora nulla da esportare.", fascia: true });
  // Nessuna scritta esce dal foglio.
  assert.equal(await js(`(() => { const d = document.createElement('div'); d.innerHTML = figura().testo.replace(/^<\\?.*\\n/, ''); document.body.append(d); const s = d.querySelector('svg'), v = s.viewBox.baseVal, fuori = [...s.querySelectorAll('.piede')].filter(t => { const b = t.getBBox(); return b.x + b.width > v.x + v.width || b.y + b.height > v.y + v.height; }).length, n = s.querySelectorAll('.piede').length; d.remove(); return n ? fuori : -1; })()`), 0, 'avvertenza tagliata');
  const disegno = readFileSync(join(dir, 'Casa-dimostrativa-Piano-terra.svg'), 'utf8'); assert.ok(disegno.includes('Soggiorno') && /non\s+catastale|non<\/text>/.test(disegno) && disegno.includes('DATI DIMOSTRATIVI') && !disegno.includes('PRIVATA') && !disegno.includes('var(--'));
  // Formati per CAD, BIM e nuvole di punti, e JPEG.
  await js(`$('vista-3d').click()`); for (const k of ['stl', 'ply', 'ifc']) { await js(`$('${k}').click()`); await pausa(500); } await js(`$('vista-2d').click();$('jpeg').click()`); await pausa(500);
  for (const f of ['Casa-dimostrativa.stl', 'Casa-dimostrativa.ply', 'Casa-dimostrativa.ifc', 'Casa-dimostrativa-Piano-terra.jpg']) { assert.ok(await arrivato(f), `${f} non scaricato: ${await js(`$('stato').textContent`)}`); if (process.env.IMMAGINI) writeFileSync(join(process.env.IMMAGINI, f), readFileSync(join(dir, f))); }
  assert.deepEqual([...readFileSync(join(dir, 'Casa-dimostrativa-Piano-terra.jpg')).subarray(0, 3)], [255, 216, 255]);
  // Livelli: ciò che è spento sparisce anche dalle immagini e dai modelli.
  assert.deepEqual(await js(`(() => { const l = (k, v) => { $(k + '-livello').checked = v; $(k + '-livello').dispatchEvent(new Event('change')); }, n = c => document.querySelectorAll('#pianta ' + c).length, r = {};
    r.prima = n('.finestra') > 0 && n('.muro') > 0; l('varchi', false); r.varchi = n('.finestra') + n('.porta'); r.vuoti = n('.apertura') > 0; r.modello = modello().some(k => k.tipo === 'finestra'); r.figura = /class="finestra/.test(figura().testo); l('varchi', true); l('nomi', false); r.nomi = n('.nome:not(#segnonord)'); l('nomi', true); l('muri', false); r.muri = n('.muro') + n('.presa'); l('muri', true); return r; })()`),
    { prima: true, varchi: 0, vuoti: true, modello: false, figura: false, nomi: 0, muri: 0 });
  // Più elementi, e spostamento trascinando con la calamita: si annulla con un passo solo.
  assert.deepEqual(await js(`(() => { const r = {}, muri = Logica.stanze(storia.stato)[0].superfici.filter(s => s.tipo === 'muro').map(s => s.id), h = () => muri.slice(0, 2).map(k => Logica.trova(storia.stato, k).altezza); scegli(null, false); document.querySelector('[data-strumento=piu]').click();
    for (const k of muri.slice(0, 3)) document.querySelector('.muro[data-id="' + k + '"]').dispatchEvent(new MouseEvent('click')); document.querySelector('.muro[data-id="' + muri[2] + '"]').dispatchEvent(new MouseEvent('click')); r.scelti = document.querySelectorAll('.muro.scelto').length; r.titolo = document.querySelector('#dettagli h3').textContent;
    const prima = h(), i = document.querySelectorAll('#dettagli input'); i[0].value = '3.1'; i[0].dispatchEvent(new Event('input', { bubbles: true })); document.querySelector('[data-strumento=scegli]').click(); scegli(null); r.trattenuto = selezione().length === 2 && document.querySelector('#dettagli input').value === '3.1';
    document.querySelector('#dettagli button').click(); r.alti = h(); r.pulito = !inSospeso(); storia.annulla(); disegna(); r.annullato = h().join() === prima.join(); scegli(null); return r; })()`),
    { scelti: 2, titolo: '2 elementi scelti', trattenuto: true, alti: [3.1, 3.1], pulito: true, annullato: true });
  await js(`document.querySelector('[data-strumento=sposta]').click();scrollTo(0,0)`);
  // Un punto del muro che non sia coperto da una porta, e la direzione sullo schermo perpendicolare al muro.
  const muro = await js(`(() => { for (const e of document.querySelectorAll('.muro')) { const m = e.getScreenCTM(), p = k => new DOMPoint(+e.getAttribute('x1') + (e.getAttribute('x2') - e.getAttribute('x1')) * k, +e.getAttribute('y1') + (e.getAttribute('y2') - e.getAttribute('y1')) * k).matrixTransform(m), q = p(0.3), a = p(0), b = p(1), l = Math.hypot(b.x - a.x, b.y - a.y); if (document.elementFromPoint(q.x, q.y)?.dataset.id === e.dataset.id) return { id: e.dataset.id, x: q.x, y: q.y, nx: -(b.y - a.y) / l, ny: (b.x - a.x) / l, k: m.a }; } })()`);
  assert.ok(muro, 'nessun muro da trascinare');
  const dove = () => js(`(t => [t[12], t[14]])(Logica.trova(storia.stato, '${muro.id}').trasformata)`), topo = (type, x, y) => cdp('Input.dispatchMouseEvent', { type, x, y, button: 'left', buttons: type === 'mouseReleased' ? 0 : 1, clickCount: 1 });
  const da = await dove(), passi = await js('storia.i'); await topo('mousePressed', muro.x, muro.y); for (const k of [0.2, 0.4, 0.6]) await topo('mouseMoved', muro.x + muro.nx * k * muro.k, muro.y + muro.ny * k * muro.k);
  if (process.env.IMMAGINI) writeFileSync(join(process.env.IMMAGINI, 'trascino.png'), Buffer.from((await cdp('Page.captureScreenshot')).data, 'base64'));
  assert.deepEqual(await dove(), da, 'il rilievo cambia prima di lasciare'); await topo('mouseReleased', muro.x + muro.nx * 0.6 * muro.k, muro.y + muro.ny * 0.6 * muro.k);
  const a6 = await dove(), corsa = Math.hypot(a6[0] - da[0], a6[1] - da[1]); assert.ok(corsa > 0.44 && corsa < 0.76, 'spostamento sbagliato: ' + corsa); assert.equal(await js('storia.i'), passi + 1);
  await js(`$('pianta').dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowUp', shiftKey: true }))`); const f6 = await dove(); assert.ok(Math.abs(Math.hypot(f6[0] - a6[0], f6[1] - a6[1]) - 0.1) < 1e-6, 'freccia sbagliata');
  // Esc lascia tutto com'era.
  await js('storia.annulla();storia.annulla();disegna()'); await topo('mousePressed', muro.x, muro.y); await topo('mouseMoved', muro.x + 40, muro.y + 40); await js(`$('pianta').dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }))`); await topo('mouseReleased', muro.x + 40, muro.y + 40); assert.deepEqual(await dove(), da);
  // Versioni: si confrontano, tornano senza perdere le note nuove, e nel file entrano solo se richiesto.
  assert.deepEqual(await js(`(() => { const r = {}, st = () => Logica.stanze(storia.stato)[0], nome = st().nome, n = storia.stato.note.length, i0 = storia.i; $('nome-versione').value = 'Prima'; $('conserva').click(); esegui(d => { Logica.stanze(d)[0].nome = 'Altro'; d.note.push({ ...structuredClone(d.note[0]), id: crypto.randomUUID().toUpperCase(), testo: 'dopo' }); });
    const b = t => [...document.querySelectorAll('#versioni button')].filter(b => b.textContent === t).at(-1); b('Confronta').click(); r.confronto = [...document.querySelectorAll('.differenze li')].map(l => l.textContent); r.senza = Logica.inserisci(ORIGINALE, storia.stato).includes('"Prima"'); r.con = Logica.versioni(Logica.inserisci(ORIGINALE, storia.stato, versioni)).length;
    r.avviso = !$('dasalvare').hidden; b('Riprendi').click(); r.nome = st().nome === nome; r.note = storia.stato.note.length - n; while (storia.i > i0) storia.annulla(); b('Elimina').click(); r.vuoto = versioni.length; versioni = versioniSalve; disegna(); return r; })()`),
    { confronto: ['Stanza: da "Soggiorno" a "Altro"', 'Nota nuova: dopo'], senza: false, con: 1, avviso: true, nome: true, note: 1, vuoto: 0 });
  // Sezione: si vede nelle due direzioni e dai due lati, si sposta, si traccia a mano e si esporta.
  await js(`$('vista-sezione').click()`); const taglio = () => js(`({ n: document.querySelectorAll('#pianta .tagliato polyline').length, x: [...document.querySelectorAll('#pianta .tagliato')].map(e => e.textContent).join('|'), v: $('pianta').getAttribute('viewBox') })`), t1 = await taglio(); assert.ok(t1.n >= 3, 'sezione vuota');
  assert.equal(await js(`$('note-livello').parentElement.hidden && !$('comandi-sezione').hidden && $('nord').hidden`), true);
  if (process.env.IMMAGINI) writeFileSync(join(process.env.IMMAGINI, 'sezione.png'), Buffer.from((await cdp('Page.captureScreenshot')).data, 'base64'));
  for (const k of ['svg', 'png']) { await js(`$('${k}').click()`); await pausa(500); } assert.ok(await arrivato('Casa-dimostrativa-sezione.svg') && await arrivato('Casa-dimostrativa-sezione.png')); const sez = readFileSync(join(dir, 'Casa-dimostrativa-sezione.svg'), 'utf8'); assert.ok(sez.includes('soffitto') && sez.includes('DATI DIMOSTRATIVI') && !sez.includes('data-id') && !sez.includes('var(--')); if (process.env.IMMAGINI) writeFileSync(join(process.env.IMMAGINI, 'sezione.svg'), sez);
  await js(`$('giralato').click()`); assert.ok((await taglio()).n >= 3); await js(`$('direzione').value='traverso';$('direzione').dispatchEvent(new Event('change'))`); assert.notEqual((await taglio()).v, t1.v); assert.ok((await taglio()).n >= 3);
  await js(`$('posizione').value=$('posizione').max;$('posizione').dispatchEvent(new Event('input'))`); assert.ok(await js(`scarto !== 0`)); await js(`$('traccia').click()`); assert.equal(await js(`inSezione`), false);
  const q = await js(`(r => [r.x + r.width / 2, r.y + r.height / 2])($('pianta').getBoundingClientRect())`); for (const d of [-60, 60]) { await topo('mousePressed', q[0] + d, q[1] + 20); await topo('mouseReleased', q[0] + d, q[1] + 20); }
  assert.equal(await js(`inSezione && $('direzione').value`), 'mano'); assert.ok((await taglio()).n >= 2, 'sezione tracciata vuota'); await js(`$('vista-2d').click()`); assert.equal(await js(`document.querySelectorAll('#pianta .linea-taglio').length`), 3);
  if (process.env.IMMAGINI) writeFileSync(join(process.env.IMMAGINI, 'pianta-taglio.png'), Buffer.from((await cdp('Page.captureScreenshot')).data, 'base64'));
  // Difetti trovati in revisione, ciascuno con la sua prova. Una casa a due piani costruita qui, poi si torna a quella vera.
  assert.deepEqual(await js(`(async () => { const r = {}, vera = storia, veraLinea = linea, d = structuredClone(storia.stato), su = structuredClone(d.edifici[0].piani[0]), m = new Map(), nuovo = id => { if (!m.has(id)) m.set(id, crypto.randomUUID().toUpperCase()); return m.get(id); }, ev = (e, t) => e.dispatchEvent(new Event(t)), attesa = ms => new Promise(k => setTimeout(k, ms));
    su.id = 'SU'; su.nome = 'Primo'; su.indice = 1; for (const s of su.stanze) { s.id = nuovo(s.id); s.nome = 'Sopra ' + s.nome; for (const k of s.superfici) { k.id = nuovo(k.id); if (k.genitoreID) k.genitoreID = nuovo(k.genitoreID); k.trasformata[13] += 3; } for (const o of s.oggetti) { o.id = nuovo(o.id); o.trasformata[13] += 3; } }
    d.edifici[0].piani.push(su, { id: 'VUOTO', nome: 'Vuoto', indice: 2, quota: 6, stanze: [] }); storia = new Logica.Cronologia(d); linea = null; scegli(null, false); disegna(); const terra = pianoID, alto = su.stanze[0].superfici.find(s => s.tipo === 'muro').id;
    // Ciò che si sceglie in sezione su un altro piano si vede anche in pianta.
    $('vista-sezione').click(); scegli(alto); $('vista-2d').click(); r.piano = pianoID === 'SU' && document.querySelectorAll('.muro.scelto').length === 1;
    // Annulla non butta le misure scritte.
    esegui(q => Editor.gruppo(q, [alto], { su: 0.1 })); const c = document.querySelector('#dettagli input'); c.value = '3.33'; $('annulla').click(); r.annulla = document.querySelector('#dettagli input').value === '3.33' && storia.i === 1; [...document.querySelectorAll('#dettagli button')].find(b => b.textContent === 'Scarta').click(); $('annulla').click(); r.annullato = storia.i === 0; scegli(null);
    // L'avviso di taglio fuori casa sparisce quando si rientra.
    $('vista-sezione').click(); const p = $('posizione'), prima = p.value; p.value = p.max; ev(p, 'input'); p.value = prima; ev(p, 'input'); r.aiuto = $('aiuto2d').textContent === AIUTO_SEZIONE;
    // Su un piano vuoto non si traccia nulla.
    $('traccia').click(); pianoID = 'VUOTO'; disegna(); $('pianta').dispatchEvent(new MouseEvent('click', { clientX: 300, clientY: 300 })); r.vuoto = primo === null && /ancora nulla/.test($('stato').textContent); $('stato').textContent = ''; document.querySelector('[data-strumento=scegli]').click();
    // Nomi e misure spenti non restano nascosti nei file.
    pianoID = terra; disegna(); for (const k of ['nomi', 'misure']) { $(k + '-livello').checked = false; ev($(k + '-livello'), 'change'); } const t = figura().testo; r.disegno = !/ m × |Soggiorno|Camera| m²/.test(t); const s = daConsegnare(), testi = [Formati.ifc(s, modello(s)), Solido.obj(s, modello(s)), new TextDecoder().decode(Solido.glb(s, modello(s)))]; r.modelli = testi.every(x => !/Soggiorno|Camera/.test(x) && /Stanza.1/.test(x));
    for (const k of ['nomi', 'misure']) { $(k + '-livello').checked = true; ev($(k + '-livello'), 'change'); }
    // Un'immagine di tutti i piani non prende il nome di uno solo.
    $('vista-3d').click(); r.uno = nomePiano(); $('tutti-piani').checked = true; ev($('tutti-piani'), 'change'); r.tutti = nomePiano(); $('tutti-piani').checked = false; ev($('tutti-piani'), 'change'); $('vista-2d').click();
    // Con il nord storto le lettere della sezione restano nel foglio.
    r.lettere = true; for (const g of [25, 45, 70, 130]) for (const w of [1, -1]) { d.edifici[0].piani[0].orientamento = { gradi: g, fonte: 'bussola', suo: true }; linea = Sezione.predefinita(d, Solido.pezzi(d)); verso = w; disegna(); const v = $('pianta').viewBox.baseVal, l = [...document.querySelectorAll('#pianta .nome')].filter(e => /^A'?$/.test(e.textContent)); if (l.length !== 2 || l.some(e => { const b = e.getBBox(); return b.x < v.x || b.y < v.y || b.x + b.width > v.x + v.width || b.y + b.height > v.y + v.height; })) r.lettere = false; }
    verso = 1; storia = vera; linea = veraLinea; seleziona([]); pianoID = terra; disegna(); return r; })()`), { piano: true, annulla: true, annullato: true, aiuto: true, vuoto: true, disegno: true, modelli: true, uno: 'Casa-dimostrativa-Piano-terra', tutti: 'Casa-dimostrativa', lettere: true });
  // Versioni e bozze: non si perdono in silenzio, non tornano da sole, non riportano il nord tolto.
  assert.deepEqual(await js(`(async () => { const r = {}, vera = scarica, usciti = []; scarica = (t, n) => usciti.push(t); const i0 = storia.i, passi0 = storia.passi, salvato0 = salvato; $('nome-versione').value = 'V1'; $('conserva').click(); $('con-versioni').checked = false; $('html').click(); r.resta = !tuttoSalvo(); r.fuori = !usciti[0].includes('"V1"');
    esegui(d => { d.nome = 'Bozza'; }); bozza(); r.bozza = !!localStorage.getItem(chiave) && !!localStorage.getItem(chiave + '-versioni'); $('con-versioni').checked = true; $('html').click(); r.salvo = tuttoSalvo() && Logica.versioni(usciti[1]).length === 1; r.tolta = localStorage.getItem(chiave) === null && localStorage.getItem(chiave + '-versioni') === null;
    const file = versioni, x = { nome: 'X', creata: 5, stato: structuredClone(storia.stato) }; for (const f of x.stato.edifici.flatMap(e => e.piani)) f.orientamento = { gradi: 77, fonte: 'bussola', suo: true }; const senza = structuredClone(storia.stato); for (const f of senza.edifici.flatMap(e => e.piani)) delete f.orientamento; storia = new Logica.Cronologia(senza); salvato = storia.stato;
    localStorage.setItem(chiave + '-versioni', JSON.stringify([x])); offriBozza(); r.offerta = !$('bozza').hidden; $('ripristina').click(); r.unite = versioni.map(v => v.nome); r.nord = JSON.stringify(versioni.find(v => v.nome === 'X')).includes('orientamento'); 
    // Un clic su Confronta non si perde perché un nome appena scritto ridisegna la pagina.
    const b = [...document.querySelectorAll('#versioni button')].at(-3), n = document.querySelector('#stanze input'); n.value = 'Tinello'; n.dispatchEvent(new Event('change')); r.clic = b.isConnected;
    scarica = vera; storia = new Logica.Cronologia(passi0[i0]); versioni = versioniSalve = []; $('con-versioni').checked = false; salvato = storia.stato; confronto = null; scegli(null, false); disegna(); $('stato').textContent = ''; return r; })()`), { resta: true, fuori: true, bozza: true, salvo: true, tolta: true, offerta: true, unite: ['X', 'V1'], nord: false, clic: true });
  assert.equal(await js(`$('dasalvare').hidden`), true, 'guardare ed esportare ha cambiato il rilievo');
  await js(`$('vista-2d').click();scelta=null;disegna()`);
  await js(`{const i=document.querySelector('#stanze input');i.value='Salotto';i.dispatchEvent(new Event('change'))}`);
  await js(`{const t=document.querySelector('#note textarea');t.value='Triplo vetro';t.dispatchEvent(new Event('change'))}`);
  await js(`document.querySelector('.finestra').dispatchEvent(new MouseEvent('click'))`);
  await js(`{const i=document.querySelectorAll('#dettagli input');i[0].value='1.5';i[2].value='0.25';const t=document.querySelector('#note textarea');t.value='Triplo vetro ';t.dispatchEvent(new Event('change'));t.value='Triplo vetro';t.dispatchEvent(new Event('change'));if(!i[0].isConnected||i[0].value!=='1.5')throw new Error('misura in corso persa');$('html').click();if(!$('stato').textContent.includes('non applicate'))throw new Error('esportazione con misure in sospeso');document.querySelector('#dettagli button').click()}`);
  await js(`document.querySelectorAll('#dettagli button')[1].click()`);
  await js(`$('annulla').click();$('ripeti').click()`);
  for (const [nome, w, h] of [['scrivania', 1280, 900], ['telefono', 390, 844]]) {
    await cdp('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: 1, mobile: false });
    assert.equal(await js('document.documentElement.scrollWidth > innerWidth'), false, 'scorrimento orizzontale: ' + nome);
    const s = await cdp('Page.captureScreenshot'); if (process.env.IMMAGINI) writeFileSync(join(process.env.IMMAGINI, nome + '.png'), Buffer.from(s.data, 'base64'));
  }
  assert.equal(await js(`$('dasalvare').hidden`), false);
  await js(`$('html').click()`); await pausa(1000);
  assert.equal(await js(`$('dasalvare').hidden`), true);
  assert.deepEqual(errori, []);
  const file = readdirSync(dir).find(f => f.endsWith('.html') && f !== 'esportato.html'); assert.ok(file, 'copia non scaricata');
  // La copia deve riaprirsi nel browser con le modifiche.
  await cdp('Page.navigate', { url: 'file://' + join(dir, file) }); await pausa(800);
  assert.equal(await js(`document.querySelector('#stanze input').value`), 'Salotto');
  swift({ PIANTA_FASE: 'rientra', PIANTA_MODIFICATO: join(dir, file) });
  console.log('Giro completo riuscito:', file);
} catch (e) { console.error(e.stdout?.toString().slice(-3000) ?? '', e); process.exitCode = 1; }
finally { chrome.kill(); await pausa(500); rmSync(dir, { recursive: true, force: true }); }
