// Vista 3D in WebGL, senza librerie. Disegna solo quando qualcosa cambia.
function Vista3D(tela, quandoTocca) {
  const gl = tela.getContext('webgl', { antialias: true, preserveDrawingBuffer: true }); if (!gl) return null;
  const VS = 'attribute vec3 p;attribute vec3 n;attribute vec4 c;attribute vec3 i;uniform mat4 m;uniform vec4 o;varying float x;varying vec4 k;varying float y;void main(){gl_Position=m*vec4(p,1.);y=p.y;x=o.w>0.&&i!=vec3(0.)?dot(i,o.xyz-p):1.;vec3 l=normalize(vec3(.45,.8,.35));k=vec4(c.rgb*(n==vec3(0.)?1.:.62+.38*abs(dot(n,l))),c.a);}';
  const FS = 'precision mediump float;varying vec4 k;varying float y;varying float x;uniform float h;void main(){if(y>h||x<0.)discard;gl_FragColor=k;}';
  let A, U;
  // Anche dopo che il browser ha tolto e ridato il contesto: programma, attributi e stato vanno rifatti.
  const prepara = () => {
    const prog = gl.createProgram();
    for (const [t, s] of [[gl.VERTEX_SHADER, VS], [gl.FRAGMENT_SHADER, FS]]) { const x = gl.createShader(t); gl.shaderSource(x, s); gl.compileShader(x); gl.attachShader(prog, x); }
    gl.linkProgram(prog); if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) return false;
    gl.useProgram(prog); A = ['p', 'n', 'c', 'i'].map(a => gl.getAttribLocation(prog, a)); U = Object.fromEntries(['m', 'h', 'o'].map(u => [u, gl.getUniformLocation(prog, u)]));
    for (const a of A) gl.enableVertexAttribArray(a);
    gl.enable(gl.DEPTH_TEST); gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA); return true;
  };
  if (!prepara()) return null;
  const reti = { pieni: null, chiari: null, linee: null }; let v = [], modo = 'aperto', scelto = [], taglio = Infinity, inAttesa = false, nord = 0;
  // `c` è il punto osservato; in prima persona è dove sta l'occhio.
  const cam = { tipo: 'orbita', giro: 0.6, alzo: 0.8, r: 10, c: [0, 0, 0], occhio: 1.6 };
  const scena = { min: [0, 0, 0], max: [1, 1, 1] };

  const carica = (chiave, d) => { if (reti[chiave]) gl.deleteBuffer(reti[chiave].b); const b = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(d), gl.STATIC_DRAW); reti[chiave] = { b, n: d.length / 13 }; };
  const costruisci = () => {
    const pieni = [], chiari = [], linee = [], scuro = matchMedia('(prefers-color-scheme: dark)').matches, tratto = scuro ? [0.85, 0.9, 0.88, 1] : [0.15, 0.2, 0.18, 1];
    for (const k of v) {
      let col = Solido.COLORI[k.tipo]; if (k.ruolo) col = k.ruolo.includes('portante') ? [0.72, 0.55, 0.45, 1] : [0.72, 0.76, 0.72, 1];
      if (scelto.includes(k.id)) col = [0.05, 0.62, 0.5, Math.max(col[3], 0.6)];
      if (modo === 'trasparente' && k.tipo !== 'pavimento') col = [col[0], col[1], col[2], Math.min(col[3], 0.3)];
      if (modo !== 'fili' || scelto.includes(k.id)) for (const [a, b, c] of k.triangoli) {
        const e = b.map((x, i) => x - a[i]), f = c.map((x, i) => x - a[i]), n = [e[1] * f[2] - e[2] * f[1], e[2] * f[0] - e[0] * f[2], e[0] * f[1] - e[1] * f[0]], l = Math.hypot(...n) || 1;
        for (const p of [a, b, c]) (col[3] < 1 ? chiari : pieni).push(...p, n[0] / l, n[1] / l, n[2] / l, ...col, ...(k.interno ?? [0, 0, 0]));
      }
      for (const l of k.linee) for (const p of l) linee.push(...p, 0, 0, 0, ...(scelto.includes(k.id) ? [0.05, 0.62, 0.5, 1] : tratto), 0, 0, 0);
    }
    carica('pieni', pieni); carica('chiari', chiari); carica('linee', linee);
  };
  const per = (a, b) => { const r = new Array(16).fill(0); for (let c = 0; c < 4; c++) for (let i = 0; i < 4; i++) for (let k = 0; k < 4; k++) r[c * 4 + i] += a[k * 4 + i] * b[c * 4 + k]; return r; };
  // Direzioni della camera: avanti, destra, su.
  const assi = () => { const ca = Math.cos(cam.alzo), sa = Math.sin(cam.alzo), cg = Math.cos(cam.giro), sg = Math.sin(cam.giro), f = [-sg * ca, -sa, -cg * ca], d = [cg, 0, -sg]; return { f, d, s: [d[1] * f[2] - d[2] * f[1], d[2] * f[0] - d[0] * f[2], d[0] * f[1] - d[1] * f[0]] }; };
  const occhio = () => { const { f } = assi(); return cam.tipo === 'interno' ? cam.c : cam.c.map((x, i) => x - f[i] * (cam.tipo === 'assonometria' ? 200 : cam.r)); };
  const FOCALE = 1 / Math.tan(0.5), INTERNO = 1 / Math.tan(0.62);
  const matrice = () => {
    const { f, d, s } = assi(), o = occhio(), w = tela.width / Math.max(tela.height, 1), dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    const vista = [d[0], s[0], -f[0], 0, d[1], s[1], -f[1], 0, d[2], s[2], -f[2], 0, -dot(d, o), -dot(s, o), dot(f, o), 1];
    if (cam.tipo === 'assonometria') { const k = 2 / cam.r, l = 400; return per([k / w, 0, 0, 0, 0, k, 0, 0, 0, 0, -2 / l, 0, 0, 0, -1, 1], vista); }
    const F = cam.tipo === 'interno' ? INTERNO : FOCALE, q = w < 1 ? F * w : F, n = 0.05, l = 500; return per([q / w, 0, 0, 0, 0, q, 0, 0, 0, 0, (l + n) / (n - l), -1, 0, 0, 2 * l * n / (n - l), 0], vista);
  };
  // Da dentro i muri si vedono tutti.
  const aperto = () => modo === 'aperto' && cam.tipo !== 'interno';
  const mostra = () => {
    inAttesa = false; const s = devicePixelRatio || 1, w = Math.round(tela.clientWidth * s), h = Math.round(tela.clientHeight * s); if (!w || !h) return;
    if (tela.width !== w || tela.height !== h) { tela.width = w; tela.height = h; }
    gl.viewport(0, 0, w, h); gl.clearColor(0, 0, 0, 0); gl.depthMask(true); gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
    gl.uniformMatrix4fv(U.m, false, new Float32Array(matrice())); gl.uniform1f(U.h, Math.min(taglio, 1e6)); gl.uniform4f(U.o, ...occhio(), aperto() ? 1 : 0);
    const disegna = (k, tipo) => { const x = reti[k]; if (!x?.n) return; gl.bindBuffer(gl.ARRAY_BUFFER, x.b); [[3, 0], [3, 12], [4, 24], [3, 40]].forEach(([n, o], i) => gl.vertexAttribPointer(A[i], n, gl.FLOAT, false, 52, o)); gl.drawArrays(tipo, 0, x.n); };
    gl.enable(gl.POLYGON_OFFSET_FILL); gl.polygonOffset(1, 1); gl.disable(gl.BLEND); disegna('pieni', gl.TRIANGLES); gl.disable(gl.POLYGON_OFFSET_FILL);
    disegna('linee', gl.LINES); gl.enable(gl.BLEND); gl.depthMask(false); disegna('chiari', gl.TRIANGLES);
    tela.dataset.pezzi = v.length;
  };
  const presto = () => { if (!inAttesa) { inAttesa = true; requestAnimationFrame(mostra); } };
  const raggio = (px, py) => {
    const { f, d, s } = assi(), o = occhio(), w = tela.clientWidth / tela.clientHeight, x = px / tela.clientWidth * 2 - 1, y = 1 - py / tela.clientHeight * 2;
    if (cam.tipo === 'assonometria') { const a = x * w * cam.r / 2, b = y * cam.r / 2; return [o.map((q, i) => q + d[i] * a + s[i] * b), f]; }
    const F = cam.tipo === 'interno' ? INTERNO : FOCALE, q = w < 1 ? F * w : F; return [o, f.map((k, i) => k + d[i] * x * w / q + s[i] * y / q)];
  };
  const lancia = (px, py) => { const [o, d] = raggio(px, py); return Solido.colpito(v, o, d, taglio, aperto()); };
  const inquadra = () => {
    const c = scena.min.map((a, i) => (a + scena.max[i]) / 2), l = Math.hypot(...scena.max.map((a, i) => a - scena.min[i])); cam.c = c;
    // Il più vicino possibile, con tutti gli angoli dentro la tela.
    if (tela.clientWidth) { tela.width = tela.clientWidth; tela.height = tela.clientHeight; }
    const angoli = [0, 1, 2, 3, 4, 5, 6, 7].map(i => [0, 1, 2].map(k => (i >> k & 1 ? scena.max : scena.min)[k]));
    for (cam.r = l * 0.3; cam.r < l * 8; cam.r *= 1.04) {
      const M = matrice(), q = angoli.map(p => [0, 1, 3].map(i => M[i] * p[0] + M[4 + i] * p[1] + M[8 + i] * p[2] + M[12 + i]));
      if (q.every(([x, y, w]) => w > 0 && Math.abs(x / w) < 0.92 && Math.abs(y / w) < 0.92)) break;
    }
  };
  const vai = tipo => {
    cam.tipo = tipo === 'alto' ? 'assonometria' : tipo; const g = nord * Math.PI / 180;
    if (tipo === 'alto') { cam.alzo = Math.PI / 2 - 1e-4; cam.giro = g; inquadra(); }
    else if (tipo === 'interno') {
      // Al centro del pavimento più grande, con gli occhi a 1,60 m.
      const area = k => k.triangoli.reduce((t, [a, b, c]) => t + Math.abs((b[0] - a[0]) * (c[2] - a[2]) - (c[0] - a[0]) * (b[2] - a[2])) / 2, 0), p = v.filter(k => k.tipo === 'pavimento').sort((a, b) => area(b) - area(a))[0];
      const t = p?.triangoli.reduce((m, q) => { const s = area({ triangoli: [q] }); return s > m.s ? { s, q } : m; }, { s: -1 }).q, c = t ? [0, 1, 2].map(i => (t[0][i] + t[1][i] + t[2][i]) / 3) : scena.min;
      cam.c = [c[0], c[1] + cam.occhio, c[2]]; cam.alzo = 0; cam.giro = g;
    } else { cam.alzo = tipo === 'assonometria' ? 0.6155 : 0.85; cam.giro = g + Math.PI / 4; inquadra(); }
    presto();
  };
  // Un passo in orizzontale: avanti, di lato.
  const passo = (a, l) => { const g = cam.giro; cam.c[0] += -Math.sin(g) * a + Math.cos(g) * l; cam.c[2] += -Math.cos(g) * a - Math.sin(g) * l; presto(); };
  const zoom = k => { if (cam.tipo === 'interno') passo((1 - k) * 2, 0); else { cam.r = Math.min(400, Math.max(0.5, cam.r * k)); presto(); } };
  const trascina = (dx, dy) => { const { d, s } = assi(), k = cam.r / tela.clientHeight; cam.c = cam.c.map((x, i) => x - d[i] * dx * k + s[i] * dy * k); presto(); };
  const ruota = (dx, dy) => { const k = cam.tipo === 'interno' ? 0.004 : -0.008; cam.giro += dx * k; const a = cam.alzo + (cam.tipo === 'interno' ? -dy * 0.004 : dy * 0.008), l = cam.tipo === 'interno' ? [-1.4, 1.4] : [-0.2, Math.PI / 2 - 1e-4]; cam.alzo = Math.min(l[1], Math.max(l[0], a)); presto(); };

  const dita = new Map(); let mosso = 0, pizzico = 0;
  tela.addEventListener('pointerdown', e => { tela.setPointerCapture?.(e.pointerId); if (!dita.size) mosso = 0; dita.set(e.pointerId, [e.offsetX, e.offsetY]); pizzico = 0; });
  tela.addEventListener('pointermove', e => {
    const p = dita.get(e.pointerId); if (!p) return; const dx = e.offsetX - p[0], dy = e.offsetY - p[1]; dita.set(e.pointerId, [e.offsetX, e.offsetY]); mosso += Math.abs(dx) + Math.abs(dy);
    if (dita.size === 2) { const [a, b] = [...dita.values()], l = Math.hypot(a[0] - b[0], a[1] - b[1]); if (pizzico) zoom(pizzico / Math.max(l, 1)); pizzico = l; if (cam.tipo !== 'interno') trascina(dx / 2, dy / 2); }
    else if (e.shiftKey || e.buttons & 2) { if (cam.tipo === 'interno') passo(dy * 0.01, -dx * 0.01); else trascina(dx, dy); } else ruota(dx, dy);
  });
  const su = e => { const uno = dita.size === 1; if (dita.delete(e.pointerId) && uno && e.type === 'pointerup' && mosso < 6) quandoTocca(lancia(e.offsetX, e.offsetY)); pizzico = 0; };
  tela.addEventListener('pointerup', su); tela.addEventListener('pointercancel', su); tela.addEventListener('contextmenu', e => e.preventDefault());
  tela.addEventListener('wheel', e => { e.preventDefault(); zoom(Math.exp(Math.max(-60, Math.min(60, e.deltaY)) * 0.004)); }, { passive: false });
  tela.addEventListener('keydown', e => {
    const k = e.key.toLowerCase(), i = cam.tipo === 'interno', t = { arrowup: () => i ? passo(0.3, 0) : ruota(0, 12), arrowdown: () => i ? passo(-0.3, 0) : ruota(0, -12), arrowleft: () => ruota(i ? 30 : 15, 0), arrowright: () => ruota(i ? -30 : -15, 0), w: () => i && passo(0.3, 0), s: () => i && passo(-0.3, 0), a: () => i && passo(0, -0.3), d: () => i && passo(0, 0.3), '+': () => zoom(0.9), '-': () => zoom(1.1) }[k];
    if (t && !e.metaKey && !e.ctrlKey) { e.preventDefault(); t(); }
  });
  new ResizeObserver(presto).observe(tela); matchMedia('(prefers-color-scheme: dark)').addEventListener('change', () => { costruisci(); presto(); });
  tela.addEventListener('webglcontextlost', e => e.preventDefault());
  tela.addEventListener('webglcontextrestored', () => { reti.pieni = reti.chiari = reti.linee = null; if (prepara()) { costruisci(); presto(); } });
  return {
    dati(nuovi, o) { v = nuovi; scelto = o.scelto ?? []; modo = o.modo; nord = o.nord; taglio = o.taglio; if (v.length) [scena.min, scena.max] = Solido.limiti(v.flatMap(k => k.triangoli.flat())); costruisci(); presto(); },
    taglia(h) { taglio = h; presto(); }, vai, passo, ruota, limiti: () => scena, camera: cam, lancia, adesso: mostra,
  };
}
