#!/usr/bin/env node
// Computer di riferimento per le misure Wi-Fi di Pianta. Va collegato al router via cavo.
// Scambia solo byte casuali: non legge e non scrive file, non registra nulla, risponde solo a indirizzi locali.
// Uso: node Strumenti/server-wifi.mjs   (Ctrl+C per fermarlo)
import net from 'node:net';
import { randomBytes } from 'node:crypto';
import { execFileSync, spawn } from 'node:child_process';
import { hostname, networkInterfaces } from 'node:os';

const PORTA = 47800, SERVIZIO = '_pianta-wifi._tcp', LIMITE = 12000, LIMITE_FLUSSO = 20 * 60000, BLOCCO = randomBytes(256 * 1024);
const locali = new net.BlockList();
for (const [r, n] of [['10.0.0.0', 8], ['172.16.0.0', 12], ['192.168.0.0', 16], ['169.254.0.0', 16], ['127.0.0.0', 8]]) locali.addSubnet(r, n);
for (const [r, n] of [['fe80::', 10], ['fc00::', 7], ['::1', 128]]) locali.addSubnet(r, n, 'ipv6');
const pulito = (ip = '') => ip.replace(/^::ffff:(?=\d+\.)/, '').replace(/%.*$/, '');
const famiglia = ip => net.isIPv6(ip) ? 'ipv6' : 'ipv4';
const schede = () => Object.entries(networkInterfaces()).flatMap(([nome, v]) => v.map(x => ({ nome, ...x })));
// Indirizzi privati, oppure IPv6 pubblici della stessa rete di questo computer. I prefissi cambiano: si rileggono ogni volta.
function locale(ip) {
  ip = pulito(ip);
  if (!net.isIP(ip)) return false;
  const qui = new net.BlockList();
  for (const x of schede()) if (x.family === 'IPv6' && x.cidr) qui.addSubnet(pulito(x.address), +x.cidr.split('/')[1], 'ipv6');
  return locali.check(ip, famiglia(ip)) || qui.check(ip, famiglia(ip));
}
// Se il telefono arrivasse dal Wi-Fi del computer, i dati farebbero due volte il percorso via radio.
const wifi = (() => {
  try { return /Hardware Port: Wi-Fi\nDevice: (\S+)/.exec(execFileSync('networksetup', ['-listallhardwareports'], { encoding: 'utf8' }))?.[1]; } catch { return undefined; }
})();
const cavo = () => schede().find(x => x.family === 'IPv4' && !x.internal && /^en/.test(x.nome) && x.nome !== wifi && locale(x.address) && !x.address.startsWith('169.254.'))?.nome;
const viaWifi = ip => cavo() && schede().some(x => x.nome === wifi && pulito(x.address) === pulito(ip));

const prove = {
  // Rimanda subito ogni byte: misura il ritardo.
  // Il primo byte può arrivare insieme al comando.
  ritardo: (s, resto) => { s.on('data', d => s.write(d)); if (resto.length) s.write(resto); },
  // Invia finché il telefono non chiude.
  giu: s => { const riempi = () => { while (!s.destroyed && s.write(BLOCCO)); }; s.on('drain', riempi); s.resume(); riempi(); },
  // Riceve e comunica ogni 100 ms quanti byte sono arrivati davvero.
  su: (s, resto) => {
    let n = resto.length; s.on('data', d => { n += d.length; });
    const t = setInterval(() => s.write(n + '\n'), 100); s.on('close', () => clearInterval(t));
  },
};

// Come `giu`, ma per una camminata intera.
prove.flusso = prove.giu;

const server = net.createServer(s => {
  s.on('error', () => {});
  if (!locale(s.remoteAddress) || viaWifi(s.localAddress)) return s.destroy();
  s.setNoDelay(true);
  // Un telefono sparito senza chiudere non deve occupare un posto.
  s.setTimeout(8000, () => s.destroy());
  let fine = setTimeout(() => s.destroy(), LIMITE); s.on('close', () => clearTimeout(fine));
  let testa = Buffer.alloc(0);
  s.on('data', function leggi(d) {
    testa = Buffer.concat([testa, d]);
    const i = testa.indexOf(10);
    if (i < 0) { if (testa.length > 32) s.destroy(); return; }
    s.off('data', leggi);
    const nome = /^PIANTA1 (ritardo|giu|su|flusso)$/.exec(testa.subarray(0, i).toString('latin1'))?.[1];
    if (!nome) return s.destroy();
    if (nome === 'flusso') { clearTimeout(fine); fine = setTimeout(() => s.destroy(), LIMITE_FLUSSO); }
    prove[nome](s, testa.subarray(i + 1));
  });
});
server.maxConnections = 12;
server.on('error', e => { console.error(e.code === 'EADDRINUSE' ? 'Il server Wi-Fi è già in funzione.' : e.message); process.exit(1); });
server.listen(PORTA, () => {
  const nome = hostname().replace(/\.local$/, '');
  const scheda = cavo();
  if (!scheda) console.error('Attenzione: nessun collegamento via cavo. Le misure comprenderanno anche il Wi-Fi di questo computer.');
  const annuncio = spawn('dns-sd', [...(scheda ? ['-i', scheda] : []), '-R', nome, SERVIZIO, 'local', String(PORTA)], { stdio: 'ignore' });
  annuncio.on('error', () => console.error('Annuncio in rete non riuscito: scrivi l\'indirizzo del computer nell\'app.'));
  const esci = () => { annuncio.kill(); process.exit(0); };
  process.on('SIGINT', esci); process.on('SIGTERM', esci); process.on('exit', () => annuncio.kill());
  console.log(`Pronto su ${nome}, porta ${PORTA}${scheda ? `, via cavo (${scheda})` : ''}.`);
});
