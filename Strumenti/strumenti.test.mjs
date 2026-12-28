// Gli strumenti di Home Assistant: che cosa si può mettere in casa e che cosa si legge nel diorama. Dati inventati.
import { createHash } from "node:crypto"
import { test } from "node:test"
import assert from "node:assert/strict"
import { execFileSync } from "node:child_process"
import { readFileSync } from "node:fs"

const qui = new URL("./diorama/", import.meta.url)
const e = (entity_id, device_id, platform, altro = {}) => ({ entity_id, device_id, platform, ...altro }), s = (entity_id, state, device_class) => ({ entity_id, state, attributes: { device_class } })
const letture = {
  "config/device_registry/list": [{ id: "netatmo", name: "Studio", name_by_user: "Sonda studio", area_id: "a", model: "Modulo" }, { id: "pc", name: "computer" }, { id: "tel", name: "telefono" }, { id: "auto", name: "auto" }, { id: "dns", name: "1.1.1.1" }, { id: "spenta", name: "x", disabled_by: "user" }],
  "config/entity_registry/list": [e("sensor.t", "netatmo", "netatmo"), e("sensor.cpu", "netatmo", "netatmo", { entity_category: "diagnostic" }), e("sensor.co2", "netatmo", "netatmo"), e("switch.internet", "pc", "fritz"), e("device_tracker.pc", "pc", "fritz"), e("sensor.b", "tel", "mobile_app"), e("device_tracker.tel", "tel", "fritz"), e("climate.auto", "auto", "tesla_fleet"), e("binary_sensor.dns", "dns", "ping"), e("sensor.y", "spenta", "netatmo"), e("light.sola", null, "template", { name: "Luce sola" })],
  "config/area_registry/list": [{ area_id: "a", name: "Studio" }],
  get_states: [s("sensor.t", "21.4", "temperature"), s("sensor.cpu", "60", "temperature"), s("sensor.co2", "700", "carbon_dioxide"), s("binary_sensor.dns", "on", "connectivity"), s("sensor.b", "80", "battery")],
}
const py = (codice, dati) => JSON.parse(execFileSync("python3", ["-B", "-c", `import sys, json; sys.path.insert(0, sys.argv[1]); import pubblica as p; m = json.load(sys.stdin); ${codice}`, qui.pathname], { input: JSON.stringify(dati) }))

test("R39: nell'elenco sonde, luci e computer in rete, non telefoni e automobili", () => {
  const [v, x] = py("print(json.dumps(p.dispositivi(m)))", letture)
  assert.deepEqual(v.map(d => d.nome), ["computer", "Luce sola", "Sonda studio"])
  assert.deepEqual(v[2], { id: "netatmo", nome: "Sonda studio", area: "Studio", modello: "Modulo", classi: ["carbon_dioxide", "temperature"], cosa: "Sonda", gruppo: "Sonde e meteo", fa: "Misura temperatura, CO₂", adesso: "21,4° · 700" })
  // Di un computer si legge se c'è: il comando che gli toglie internet non compare.
  assert.deepEqual(x, { netatmo: { temperatura: "sensor.t", co2: "sensor.co2" }, pc: { rete: "device_tracker.pc" }, "entita:light.sola": { luce: "light.sola" } })
})
test("R39: comandi, telefoni, indirizzi e diagnostica", () => {
  const D = (id, name, altro = {}) => ({ id, name, ...altro }), [v, x] = py("print(json.dumps(p.dispositivi(m)))", {
    "config/device_registry/list": [D("presa", "Presa"), D("tapp", "Tapparella"), D("iph", "iPhone-di-prova"), D("ip", "192.168.1.23"), D("mac", "00:11:22:33:44:5F"), D("batt", "Pulsante"), D("ups", "Gruppo")],
    "config/entity_registry/list": [e("switch.o", "presa", "x"), e("cover.c", "tapp", "x"), e("device_tracker.a", "iph", "fritz"), e("binary_sensor.ip", "ip", "ping"), e("device_tracker.m", "mac", "mikrotik"), e("sensor.batt", "batt", "x", { entity_category: "diagnostic" }), e("binary_sensor.p", "ups", "x"), e("sensor.p", "ups", "x")],
    "config/area_registry/list": [], get_states: [s("switch.o", "on", "outlet"), s("cover.c", "closed", "shutter"), s("binary_sensor.ip", "on", "connectivity"), s("device_tracker.m", "home"), s("sensor.batt", "80", "battery"), s("binary_sensor.p", "on", "power"), s("sensor.p", "120", "power")] })
  const n = Object.fromEntries(v.map(d => [d.id, d]))
  assert.deepEqual([n.presa.classi, n.tapp.classi, n.iph], [["switch"], ["cover"], undefined])
  assert.deepEqual([n.ip.nome, n.mac.nome], ["Senza nome …8123", "Senza nome …445F"]); assert.ok(!/192\.168|00:11/.test(JSON.stringify(v)))
  assert.deepEqual([x.presa, x.batt, x.ups], [{ comando: "switch.o" }, { altro: "sensor.batt" }, { potenza: "sensor.p" }])
})
test("R43: ogni dispositivo dice che cos'è, dove sta, che cosa fa e quanto segna", () => {
  const D = (id, name, altro = {}) => ({ id, name, ...altro }), S = (entity_id, state, attributes = {}) => ({ entity_id, state, attributes }), mac = m => ({ connections: [["mac", m]] })
  const letture = {
    "config/device_registry/list": [D("st", "Soggiorno", { manufacturer: "Netatmo", model: "Smart Home Weather station", area_id: "a" }), D("sh", "shellyplug-020000ab1122", { manufacturer: "Shelly", model: "Shelly Plug M", ...mac("02:00:00:ab:11:22") }), D("l5", "Luce 5", { model: "Italian light switch" }), D("lg", "Cassa (192.168.1.7)", { model: "SJ8" }), D("tutti", "Ovunque", { model: "Speaker Group" }),
      D("r1", "Netatmo"), D("r2", "shelly-in-rete", mac("02:00:00:AB:11:22")), D("r3", "server"), D("r4", "server"), D("r5", "aa:bb:cc:dd:ee:ff"), D("r6", "00:11:22:33:44:55"), D("r7", "ether1")],
    "config/entity_registry/list": [e("sensor.t", "st", "netatmo"), e("switch.sh", "sh", "shelly"), e("sensor.w", "sh", "shelly"), e("switch.l5", "l5", "legrand"), e("media_player.lg", "lg", "lg"), e("switch.muto", "lg", "lg"), e("media_player.o", "tutti", "alexa"), ...["r1", "r2", "r3", "r4", "r5", "r6", "r7"].map(r => e("device_tracker." + r, r, "fritz"))],
    "config/area_registry/list": [{ area_id: "a", name: "Soggiorno", floor_id: "p" }], "config/floor_registry/list": [{ floor_id: "p", name: "P1" }],
    get_states: [S("sensor.t", "19.84", { device_class: "temperature", unit_of_measurement: "°C" }), S("switch.sh", "on", { friendly_name: "Lavatrice - presa" }), S("sensor.w", "-0.01", { device_class: "power", unit_of_measurement: "W" }), S("switch.l5", "unavailable", { friendly_name: "Luce corridoio" }), S("media_player.lg", "idle", { device_class: "speaker" }), S("switch.muto", "off"), S("media_player.o", "idle"),
      ...["r1", "r2", "r4", "r7"].map(r => S("device_tracker." + r, "home")), S("device_tracker.r3", "not_home"), S("device_tracker.r5", "unavailable", { restored: true }), S("device_tracker.r6", "home", { comment: "stampante" })] }
  const rilievo = { edifici: [{ piani: [{ nome: "P1", stanze: [{ id: "LIV", nome: "Living" }, { id: "X", nome: "Bagno" }] }] }] }
  const [v, x] = py("print(json.dumps((lambda t: [p.stanze(t[0], m['l'], {'stanze': {'P1/Living': {'temperatura': 'sensor.t'}}}, m['r']), t[1]])(p.dispositivi(m['l']))))", { l: letture, r: rilievo })
  const n = Object.fromEntries(v.map(d => [d.id, d])), c = (d, ...k) => k.map(k => d[k])
  assert.deepEqual(c(n.st, "cosa", "gruppo", "area", "piano", "fa", "adesso", "stanze"), ["Stazione meteo, unità interna", "Sonde e meteo", "Soggiorno", "P1", "Misura temperatura", "19,8°", ["LIV"]])
  // Il nome di fabbrica lascia il posto a quello scritto sulle entità; un secondo nome si mostra; un indirizzo no.
  assert.deepEqual(c(n.sh, "nome", "cosa", "adesso"), ["Lavatrice", "Presa comandata", "acceso · 0 W"]); assert.deepEqual(c(n.l5, "nome", "alias", "adesso"), ["Luce 5", "Luce corridoio", "non risponde"])
  assert.deepEqual(c(n.lg, "nome", "cosa", "fa", "adesso"), ["Cassa", "Soundbar", "Riproduce audio", "in attesa"])
  assert.deepEqual(x.lg, { audio: "media_player.lg" })
  // In rete: niente doppioni di ciò che c'è già, niente vecchi indirizzi, niente porte del router; il nome scritto sul router vale. Un gruppo non è un oggetto.
  assert.deepEqual(v.filter(d => d.classi[0] === "rete").map(d => d.id), ["r1", "r4", "r6"]); assert.equal(n.r6.nome, "stampante"); assert.equal(n.tutti, undefined)
  assert.equal(n.r1.fa, "Dice solo se è collegato alla rete. Le misure sono in: Soggiorno")
  // Chi ne aveva già scelto uno tolto dall'elenco non lo perde.
  assert.ok(x.r2 && x.r3); assert.ok(!/192\.168|aa:bb/.test(JSON.stringify(v)))
})
test("R43: la descrizione segue ciò che il dispositivo fa, non una parola nel nome", () => {
  const c = (cl, mo = null, ti = "x") => py("print(json.dumps(p.descrivi.cosa(*m)[0]))", [cl, mo, ti])
  assert.deepEqual([c([], "Dishwasher"), c(["climate"], "Dual Inverter"), c(["temperature", "humidity"], "SwitchBot Meter"), c(["water_heater"], "Water Heater"), c(["light"], null, "Luce forno"), c(["switch"], null, "Luce sotto la presa"), c(["power"], null, "Forno")],
    ["Lavastoviglie", "Termostato o climatizzatore", "Sonda", "Scaldacqua", "Luce", "Comando acceso o spento", "Forno"])
  const D = (id, name, altro = {}) => ({ id, name, ...altro }), S = (entity_id, state, attributes = {}) => ({ entity_id, state, attributes })
  const [v, x] = py("print(json.dumps(p.dispositivi(m)))", {
    "config/device_registry/list": [D("gas", "Gas cucina"), D("fuga", "Avviso gas"), D("vaso", "Vaso"), D("foto", "Fotocellula"), D("gr", "Luci sala", { model: "Group" }), D("ga", "Casse", { model: "Group" }), D("mac", "00:11:22:33:44:5F"), D("v6", "Sonda fe80::1"), D("tel", "aa:bb:cc:dd:ee:01"), D("nas", "aa:bb:cc:dd:ee:02"), ...["Locale-PC", "logitech", "Bridge-Hue", "bridgePPPoE", "pppoe-out1", "sfp-sfpplus1", "lo"].map(n => D(n, n))],
    "config/entity_registry/list": [e("sensor.gas", "gas", "x"), e("binary_sensor.gas", "fuga", "x"), e("sensor.vaso", "vaso", "x"), e("binary_sensor.luce", "foto", "x"), e("light.g", "gr", "x"), e("media_player.g", "ga", "x"), e("light.m", "mac", "x"), e("sensor.v6", "v6", "x"), ...["tel", "nas", "Locale-PC", "logitech", "Bridge-Hue", "bridgePPPoE", "pppoe-out1", "sfp-sfpplus1", "lo"].map(n => e("device_tracker." + n, n, "mikrotik"))],
    "config/area_registry/list": [], get_states: [S("sensor.gas", "12", { device_class: "gas" }), S("binary_sensor.gas", "off", { device_class: "gas" }), S("sensor.vaso", "30", { device_class: "moisture" }), S("binary_sensor.luce", "on", { device_class: "light" }), S("sensor.v6", "20", { device_class: "temperature" }), S("device_tracker.tel", "home", { comment: "iPhone di prova" }), S("device_tracker.nas", "home", { comment: "NAS aa:bb:cc:dd:ee:02" })] })
  const n = Object.fromEntries(v.map(d => [d.id, d]))
  assert.deepEqual([n.gas.cosa, n.gas.fa, n.fuga.cosa, n.vaso.cosa, n.foto.cosa], ["Contatore del gas", "Misura consumo di gas", "Rilevatore di gas", "Sonda del terreno", "Apparecchio"])
  // Un gruppo di luci si comanda da un punto; uno di altoparlanti no, ma chi l'aveva scelto non lo perde.
  assert.equal(n.gr.cosa, "Luce"); assert.ok(!n.ga && x.ga && !n.tel); assert.deepEqual([n.nas.nome, n.v6.nome], ["NAS", "Sonda"])
  assert.ok(!/00:11|fe80|aa:bb/i.test(JSON.stringify(v)))
  assert.deepEqual(["Locale-PC", "logitech", "Bridge-Hue", "bridgePPPoE", "pppoe-out1", "sfp-sfpplus1", "lo"].filter(i => n[i]), ["Locale-PC", "logitech", "Bridge-Hue"])
})
test("R43: la stanza è quella del piano indicato in Home Assistant", () => {
  const v = [["b", "Bagno", "P1"], ["c", "Cucina", "P0"], ["t", "Cucina", "P0"], ["g", "Cucina", "P1"], ["q", "Bagno", null]].map(([id, area, piano]) => ({ id, area, piano }))
  const r = { edifici: [{ piani: [{ nome: "P0", stanze: [{ id: "B0", nome: "Bagno" }, { id: "S", nome: "Sala" }, { id: "C", nome: "Cucina" }] }, { nome: "P1", stanze: [{ id: "B1", nome: "Bagno" }] }] }] }
  const o = py("print(json.dumps(p.stanze(m['v'], {'config/entity_registry/list': [{'entity_id': 'sensor.t', 'device_id': 't'}]}, {'stanze': {'P0/Sala': {'temperatura': 'sensor.t'}}}, m['r'])))", { v, r })
  // Un sensore preso in prestito da un'altra stanza non sposta l'area; senza piano restano tutte le omonime.
  assert.deepEqual(o.map(d => d.stanze), [["B1"], ["C"], ["C"], ["S"], ["B0", "B1"]])
})
test("R39: uno strumento va nel suo piano e chi non c'è più si dichiara", () => {
  const o = { id: "1", nome: "Sonda", tipo: "sensore", x: 1, y: 2, h: 1.1 }
  const [v, persi] = py("print(json.dumps(p.strumenti(m['d'], m['e'])))", { d: { piani: [{}, { strumenti: [{ ...o, dispositivo: "netatmo" }, { ...o, nome: "Tolta", dispositivo: "boh" }] }] }, e: { netatmo: { temperatura: "sensor.t" } } })
  assert.deepEqual(v, [{ piano: 1, ...o, entita: { temperatura: "sensor.t" } }]); assert.deepEqual(persi, ["Tolta"])
})
test("R44: dal diorama si comandano luci, prese e clima, non serrature e cancelli", () => {
  const c = (e, x = {}) => py("print(json.dumps(p.comando_di([{'entity_id':i,'entity_category':k} for i,k in m[0]],m[1])))", [e.map(i => [].concat(i, null).slice(0, 2)), x])
  assert.deepEqual(c(["sensor.p", "light.a"]), { entita: "light.a", livello: "subito" })
  assert.deepEqual(c(["switch.l"], { cosa: "Interruttore della luce" }), { entita: "switch.l", livello: "subito" })
  // Una presa può tenere accesa una lavatrice, un termostato costa: serve il secondo tocco.
  for (const [e, x] of [[["switch.p"], { cosa: "Presa comandata" }], [["switch.x"], {}], [["sensor.t", "climate.c"], {}], [["media_player.t"], {}]]) assert.equal(c(e, x).livello, "conferma")
  for (const e of [["sensor.t"], ["device_tracker.r"], ["lock.porta"], ["cover.cancello"]]) assert.equal(c(e), null)
  // Il pulsante porta il nome dell'apparecchio: comanda l'apparecchio, non il cicalino o la spia.
  assert.equal(c(["climate.sala", "switch.sala_bip"]).entita, "climate.sala")
  assert.deepEqual(c(["fan.p", "light.p_display"]), { entita: "fan.p", livello: "conferma" })
  assert.equal(c(["media_player.tv", "switch.tv_muto"]).entita, "media_player.tv")
  assert.equal(c([["switch.blocco", "config"], "switch.presa"]).entita, "switch.presa")
  // Se non è chiaro quale sia, niente pulsante.
  for (const e of [["switch.c1", "switch.c2"], ["light.led", "switch.presa"]]) assert.equal(c(e), null)
  // Un relè può aprire la casa quanto una serratura.
  for (const [e, x] of [[["lock.p", "switch.p"], {}], [["cover.c", "switch.c"], {}], [["switch.r1"], { nome: "Cancello" }], [["switch.r1"], { nome: "Relè", alias: "Portone" }], [["switch.garage_door"], { nome: "Relè" }], [["switch.r2"], { nome: "Luce cancello", cosa: "Interruttore della luce" }]]) assert.equal(c(e, x), null)
  // Conta qualunque nome abbia avuto, anche quello che la scheda non mostra; e una serratura nascosta resta una serratura.
  const R = (d, e, s = []) => py("t={}\np.dispositivi({k:m[i] for i,k in enumerate(p.LETTURE)},t)\nprint(json.dumps(p.comando_di(t['d'][0],{},t['d'][1],t['d'][2])))", [[{ id: "d", connections: [], ...d }], e.map(x => ({ device_id: "d", platform: "x", ...x })), [], [], s])
  assert.equal(R({ name: "Shelly 1" }, [{ entity_id: "switch.s" }]).entita, "switch.s")
  assert.equal(R({ name: "Shelly 1" }, [{ entity_id: "switch.s" }], [{ entity_id: "switch.s", state: "off", attributes: { friendly_name: "Shelly 1 Cancello" } }]), null)
  assert.equal(R({ name: "Cancello", name_by_user: "Ingresso" }, [{ entity_id: "switch.s" }]), null)
  assert.equal(R({ name: "Relè" }, [{ entity_id: "switch.s" }, { entity_id: "lock.s", hidden_by: "user" }]), null)
  // Una telecamera non è il suo faro.
  for (const e of [["camera.g", "light.g_faro"], ["vacuum.r", "switch.r_dnd"], ["humidifier.u", "light.u_spia"]]) assert.equal(c(e), null)
  assert.equal(c(["light.l"], { nome: "Luce del cancello" }).livello, "subito"); assert.equal(c(["light.l"], { nome: "Cancello" }), null)
  assert.equal(c(["switch.lavatrice_prova"], { nome: "Lavatrice di prova" }).livello, "conferma")
})
test("R43: nel diorama i cartellini non si coprono e restano vicini al loro punto", async () => {
  globalThis.HTMLElement ??= class {}; globalThis.customElements ??= { get: () => true, define() {} }
  const { disponi } = await import(new URL("scheda.js", qui)), scatola = (p, w) => [p.x - w / 2, p.y - 10, p.x + w / 2, p.y + 10], tocca = (a, b) => a[0] < b[2] && b[0] < a[2] && a[1] < b[3] && b[1] < a[3]
  // Da solo sta sopra il suo punto; il nome di una stanza lo fa spostare.
  assert.deepEqual(disponi([{ x: 10, y: 50, w: 60 }]), [{ x: 10, y: 29 }])
  const stanza = [-40, 20, 60, 38]; assert.ok(!tocca(scatola(disponi([{ x: 10, y: 50, w: 60 }], [stanza])[0], 60), stanza))
  // Dodici oggetti quasi nello stesso posto, come attorno a una TV.
  const v = Array.from({ length: 12 }, (_, i) => ({ x: i * 3, y: 100 - i % 3, w: 60 + i * 10 })), p = disponi(v), s = p.map((q, i) => scatola(q, v[i].w))
  for (let i = 0; i < 12; i++) for (let j = 0; j < i; j++) assert.ok(!tocca(s[i], s[j]), `${i} copre ${j}`)
  assert.ok(p.every((q, i) => q.y < v[i].y && v[i].y - q.y < 300)); assert.deepEqual(disponi([]), [])
})
test("R39: nel diorama si legge la prima misura che risponde", async () => {
  globalThis.HTMLElement ??= class {}; globalThis.customElements ??= { get: () => true, define() {} }
  const { misura: tutta } = await import(new URL("scheda.js", qui)), misura = (...a) => tutta(...a)?.testo ?? null, leggi = v => k => v[k] ?? null
  assert.equal(misura({ temperatura: "t", co2: "c" }, leggi({ t: { state: "21.44" }, c: { state: "700" } })), "21,4°")
  const u = (state, unit_of_measurement) => ({ state, attributes: { unit_of_measurement } })
  // L'unità è quella dell'entità, e toccando si apre quella che si legge.
  assert.deepEqual(tutta({ temperatura: "t", co2: "c" }, leggi({ c: u("700", "ppm") })), { testo: "700 ppm", entita: "c" })
  assert.equal(misura({ potenza: "p" }, leggi({ p: u("2.34", "kW") })), "2,3 kW"); assert.equal(misura({ vento: "v" }, leggi({ v: u("10", "m/s") })), "10,0 m/s"); assert.equal(misura({ umidita: "h" }, leggi({ h: u("48.2", "%") })), "48%")
  assert.equal(misura({ altro: "x" }, leggi({ x: { state: "off" } }), () => "Chiusa"), "Chiusa")
  assert.equal(misura({ clima: "k" }, leggi({ k: { state: "heat", attributes: { current_temperature: 19.5 } } })), "19,5°")
  assert.equal(misura({ clima: "k" }, leggi({ k: { state: "off", attributes: {} } })), "spento")
  assert.equal(misura({ rete: "r" }, leggi({ r: { state: "not_home" } })), "assente")
  assert.equal(misura({ temperatura: "t" }, leggi({})), null)
})
test("R45: i dintorni entrano nel disegno senza coordinate e senza la nostra casa", async () => {
  const lat = 41.9022, lon = 12.4539, R = 6378137, q = (e, n) => ({ lat: lat + n / 111071, lon: lon + e / (111320 * Math.cos(lat * Math.PI / 180) * 1.0015) }), via = (tags, ...p) => ({ tags, geometry: p.map(x => q(...x)) }), quadro = (e, n) => [[e - 4, n - 4], [e + 4, n - 4], [e + 4, n + 4], [e - 4, n + 4], [e - 4, n - 4]]
  const el = [via({ building: "yes" }, ...quadro(0, 0)), via({ building: "yes" }, ...quadro(20, 0)), via({ building: "yes", "building:levels": "3" }, ...quadro(0, 20)), via({ building: "yes" }, ...quadro(300, 0)), via({ highway: "residential" }, [-200, 10], [200, 10]), via({ highway: "service", tunnel: "yes" }, [0, 0], [5, 5]), via({ highway: "primary" }, [-200, 300], [200, 300]), via({ landuse: "meadow" }, [-90, -90], [90, -90], [90, 90], [-90, 90], [-90, -90])]
  const giu = (l, casa = [[0, 0]]) => py("import dintorni\nprint(json.dumps(dintorni.disegna(*m)))", [el, l, casa]), l = { x: 0, y: 0, latitudine: lat, longitudine: lon, gradi: 0 }, v = giu(l)
  assert.equal(v.case.length, 2); assert.deepEqual(v.case.map(c => c.h), [6, 9])
  // Est a destra, nord in alto; girando il disegno di 90 gradi il nord va altrove.
  const m = c => [0, 1].map(k => c.p.reduce((s, p) => s + p[k], 0) / c.p.length); assert.ok(Math.hypot(m(v.case[0])[0] - 20, m(v.case[0])[1]) < 0.3 && Math.hypot(m(v.case[1])[0], m(v.case[1])[1] + 20) < 0.3)
  const g = giu({ ...l, gradi: 90 }); assert.ok(Math.hypot(m(g.case[1])[0] + 20, m(g.case[1])[1]) < 0.3, JSON.stringify(m(g.case[1])))
  // La strada passa vicino anche se i suoi estremi sono lontani; il prato ci contiene.
  assert.equal(v.strade.length, 1); assert.equal(v.verde.length, 1)
  assert.ok(!/41\.9|12\.45/.test(JSON.stringify(v)))
  // Si chiede una zona larga, la stessa per chi abita vicino.
  assert.deepEqual(py("import dintorni\nprint(json.dumps([dintorni.cella(41.9022,12.4539),dintorni.cella(41.9010,12.4501)]))", 0)[0], py("import dintorni\nprint(json.dumps(dintorni.cella(41.9010,12.4501)))", 0))
  // Un lago è una relazione di pezzi da unire.
  const pezzo = (role, ...p) => ({ role, geometry: p.map(x => q(...x)) }), lago = { type: "relation", tags: { natural: "water" }, members: [pezzo("outer", [10, 10], [20, 10], [20, 20]), pezzo("outer", [10, 10], [10, 20], [20, 20]), pezzo("inner", [14, 14], [15, 14], [15, 15], [14, 14])] }
  const a = py("import dintorni\nprint(json.dumps(dintorni.disegna(*m)))", [[lago], l, [[0, 0]]]).acqua; assert.equal(a.length, 1); assert.equal(a[0].p.length, 4)
  // Servizio che tace a metà e copia rovinata: si passa oltre, e una copia vecchia vale ancora.
  const copie = py(`import dintorni,tempfile,pathlib,http.client,os
f=pathlib.Path(tempfile.mkdtemp())/'c.json'; o=[]; g=[None]
class A:
    def __init__(s,b): s.b=b
    def read(s):
        if s.b is None: raise http.client.IncompleteRead(b'')
        return s.b
def apri(r,timeout=0): g.append(1); return A(g[0].pop(0))
dintorni.urllib.request.urlopen=apri
f.write_text('{"cella": [1'); g[0]=[None,b'{"elements":[1]}']; o.append(dintorni.scarica((1,2),f)); o.append(dintorni.scarica((1,2),f)); o.append(oct(f.stat().st_mode)[-3:])
os.utime(f,(0,0)); g[0]=[None,b'{}']; o.append(dintorni.scarica((1,2),f)); g[0]=[None,b'x']; o.append(dintorni.scarica((3,4),f))
print(json.dumps(o))`, 0)
  assert.deepEqual(copie, [[1], [1], "600", [1], null])
  const { lette } = await import(new URL("scheda.js", qui)); assert.deepEqual(lette({ entita: { luce: "light.d", ventola: "fan.r", temperatura: "sensor.t" }, comando: { entita: "fan.r" } }), { temperatura: "sensor.t", ventola: "fan.r" })
  const { sulTetto } = await import(new URL("scheda.js", qui)), f = [[[-5, -4, 1], [5, -4, 1], [5, 0, 3], [-5, 0, 3]], [[-5, 0, 3], [5, 0, 3], [5, 4, 1], [-5, 4, 1]]]
  assert.equal(sulTetto(f, [2, -4]), 1); assert.equal(sulTetto(f, [2, 0]), 3); assert.equal(sulTetto(f, [2, 2]), 2); assert.equal(sulTetto(f, [9, 0]), null)
})
test("R45: il televisore riceve la stessa casa della scheda", () => {
  const d = { versione: 1, nord: 0, piani: [{ indice: 0, nome: "T", stanze: [{ id: "A", nome: "Cucina" }] }], tetto: { piano: 0, facce: [] } }, tv = c => JSON.parse(py("print(json.dumps(p.per_tv(m).decode()))", c).toString())
  const v = tv({ diorama: d, dintorni: { raggio: 48, case: [] }, pannelli: { moduli: [] }, strumenti: [{ id: "1", piano: 0, entita: { luce: "light.a" } }], crediti: "OSM", assistente: { servizio: "a.b" } })
  assert.deepEqual(v, { ...d, chiavi: { A: "T/Cucina" }, strumenti: [{ id: "1", piano: 0, entita: { luce: "light.a" } }], pannelli: { moduli: [] }, dintorni: { raggio: 48, case: [] }, crediti: "OSM" })
  // Ciò che manca non si scrive.
  const { tetto, ...solo } = d; assert.deepEqual(tv({ diorama: solo }), { ...solo, chiavi: { A: "T/Cucina" } })
})

const casa = nord => ({ versione: 1, nord, piani: [{ indice: 0, nome: "T", stanze: [] }], tetto: { piano: 0, sporgenza: 0.5, pendenze: [16.7, 16.7], facce: [[[-6, -5, 1], [6, -5, 1], [6, 0, 2.5], [-6, 0, 2.5]], [[-6, 0, 2.5], [6, 0, 2.5], [6, 5, 1], [-6, 5, 1]]] } })
const portale = altro => ({ falda: [120, 52.2], gradi: 10, potenza: "sensor.w", moduli: [["1.1.1", 10, 10, 10, 16], ["1.1.2", 100, 30, 16, 10]], ...altro }), colloca = (d, x, s = []) => py("import pannelli\nprint(json.dumps(pannelli.colloca(*m)))", [d, x, s])
test("R46: i pannelli stanno sulla falda giusta, con le misure del tetto", () => {
  const serie = [{ statistic_id: "solaredge:9_7", source: "solaredge", name: "Casa Optimizer 1.1.2" }, { statistic_id: "sensor.x", source: "recorder", name: "Optimizer 1.1.1" }]
  const [v, no] = colloca(casa(-10), portale(), serie); assert.equal(no, null)
  assert.equal(v.faccia, 1); assert.equal(v.verso, 190); assert.deepEqual(v.moduli.map(m => m.serie), [undefined, "solaredge:9_7"])
  // Il primo è in alto a sinistra: un metro dal bordo e uno sotto il colmo, poco sopra le tegole.
  const [x, y, z] = v.moduli[0].p[0]; assert.ok(Math.abs(x + 5) < 0.01 && Math.abs(y - 0.958) < 0.01 && Math.abs(z - (2.5 - 0.287 + 0.08)) < 0.01)
  assert.ok(Math.abs(v.moduli[0].r[2] - 1) < 0.001)
  // Un pannello a filo del bordo resta, anche se i decimali non tornano.
  assert.equal(colloca(casa(-10), portale({ falda: [600.3, 261], moduli: [["1", 545.1, 0, 55.2, 80]] }))[1], null)
  // Gli stessi pannelli verso nord: altra falda, e la sinistra è dall'altra parte.
  const [n] = colloca(casa(-10), portale({ gradi: 190 })); assert.equal(n.faccia, 0); assert.ok(n.moduli[0].p[0][0] > 4.9 && n.moduli[0].p[0][1] < -0.9)
})
test("R46: se la disposizione non concorda con il tetto non si disegna", () => {
  const motivo = (d, x) => { const [v, m] = colloca(d, x); assert.equal(v, null); return m }
  assert.match(motivo(casa(-10), portale({ gradi: 100 })), /esposizione/)
  assert.match(motivo(casa(-10), portale({ falda: [120, 80] })), /sarebbe lunga/)
  assert.match(motivo(casa(-10), portale({ moduli: [["1", 115, 10, 10, 16]] })), /fuori|uscirebbe/)
  assert.match(motivo({ ...casa(-10), tetto: undefined }, portale()), /manca il tetto/); assert.match(motivo(casa(undefined), portale()), /nord/)
})
test("R46: un periodo finisce con l'ultima misura, e chi non ha misure non è a zero", async () => {
  const { periodo, tinta } = await import(new URL("scheda.js", qui)), g = d => [d.getFullYear(), d.getMonth() + 1, d.getDate()].join("-")
  const fermo = periodo(+new Date(2026, 10, 8, 23), "settimana", +new Date(2026, 11, 28, 9)); assert.deepEqual([g(fermo.da), g(fermo.a), fermo.fermi], ["2026-11-2", "2026-11-8", true])
  const vivo = periodo(+new Date(2026, 11, 27), "giorno", +new Date(2026, 11, 28, 9)); assert.deepEqual([g(vivo.da), g(vivo.a), vivo.fermi], ["2026-12-27", "2026-12-27", false])
  assert.notEqual(tinta(null, 3), tinta(0, 3)); assert.equal(tinta(0, 0), tinta(0, 3)); assert.equal(tinta(9, 3), tinta(3, 3)); assert.notEqual(tinta(1, 3), tinta(3, 3))
})
test("R47: il tetto è un piano sopra l'ultimo", async () => {
  const { conTetto } = await import(new URL("scheda.js", qui)), d = casa(0), v = conTetto(d)
  assert.deepEqual(v.piani.map(f => [f.nome, f.indice, !!f.copertura]), [["T", 0, false], ["Tetto", 1, true]]); assert.equal(conTetto(v).piani.length, 2)
  assert.equal(conTetto({ ...d, tetto: undefined }).piani.length, 1); assert.equal(conTetto({ ...v, tetto: undefined }).piani.length, 1)
  assert.equal(JSON.parse(JSON.stringify(d)).piani.length, 1)
})

test("R49: il cielo segue il sole e il meteo, e senza dati la casa resta com'era", async () => {
  const { giorno, ombre, cieloSvg, cieloDi } = await import(new URL("scheda.js", qui)), c = (el, altro) => ({ sole: { el, az: 180, giorno: 0.5, mezzogiorno: 45 }, nuvole: 0, nebbia: false, cade: null, vento: null, ...altro })
  const alto = giorno(c(45), 0), notte = giorno(c(-20), 0), coperto = giorno(c(45, { nuvole: 1 }), 0)
  assert.ok(alto.day === 1 && notte.day === 0 && notte.su === 0 && coperto.su < 0.2 * alto.su)
  // A mezzogiorno il sole sta a sud: illumina la faccia a sud più di quella a nord, e se la casa è girata la luce gira.
  assert.ok(alto.on([0, 1, 0])[0] > alto.on([0, -1, 0])[0]); assert.ok(Math.abs(giorno(c(45), 90).dir[0] + 1) < 1e-9)
  const d = { ...casa(0), piani: [{ indice: 0, nome: "T", finestre: [], stanze: [{ id: "A", contorni: [[[0, 0], [4, 0], [4, 4], [0, 4]]] }] }] }, at = (i, p, z = 0) => ({ x: p[0], y: p[1] - z })
  assert.equal(ombre(d, notte, -20, at, 0, 0), ""); assert.match(ombre(d, alto, 45, at, 0, 0), /^<path class="ombra"/)
  // Senza la linea dell'orizzonte il cielo sfuma, con la linea la segue.
  const linea = [[0, 300], [600, 280], [1200, 310], [1920, 290]]; assert.ok(cieloSvg(c(45), 0, linea).includes("600 280")); assert.ok(!cieloSvg(c(45), 0).includes("600 280"))
  assert.equal(cieloDi(() => null, undefined, new Date(2026, 11, 28, 12), null), null)
})
test("R49: la linea dell'orizzonte vale solo per la sua foto", () => {
  const f = (a, b) => py("import io,contextlib\nwith contextlib.redirect_stdout(io.StringIO()): r=p.orizzonte(m[0], b'foto', m[1] and m[1].encode())\nprint(json.dumps(r))", [a, b])
  const l = { panorama: createHash("sha256").update("foto").digest("hex").slice(0, 12), linea: [] }; assert.deepEqual(f(l, null), l); assert.equal(f({ ...l, panorama: "altra" }, "tv"), null); assert.equal(f(null, null), null)
})
test("R49: una pubblicazione non cancella ciò che è stato aggiunto altrove", () => {
  const e = (carta, vera) => py("print(json.dumps(p.estranei(*m, {'a','b'})))", [carta && { views: [{ cards: [carta] }] }, vera])
  assert.deepEqual(e({ type: "x", meteo: {} }, "a"), []); assert.deepEqual(e(null, null), [])
  assert.match(e({ type: "x", nuova: 1 }, "b")[0], /nuova/); assert.match(e({ type: "x" }, "c")[0], /scheda.js/)
})
