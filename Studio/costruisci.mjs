// Genera App/Risorse/Studio.html, un unico file autonomo.
import { readFileSync as r, writeFileSync, mkdirSync } from 'node:fs';
const q = f => r(new URL(f, import.meta.url), 'utf8');
const js = ['logica.js', 'editor.js', 'solido.js', 'formati.js', 'sezione.js', 'vista3d.js', 'interfaccia.js'].map(q);
if (js.some(s => s.includes('</script'))) throw new Error('Un sorgente chiuderebbe lo script');
mkdirSync(new URL('../App/Risorse/', import.meta.url), { recursive: true });
writeFileSync(new URL('../App/Risorse/Studio.html', import.meta.url),
  q('modello.html')
    .replace(/\/\*(LOGICA|EDITOR|SOLIDO|FORMATI|SEZIONE|VISTA3D|INTERFACCIA)\*\//g, (_, k) => js[['LOGICA', 'EDITOR', 'SOLIDO', 'FORMATI', 'SEZIONE', 'VISTA3D', 'INTERFACCIA'].indexOf(k)]));
