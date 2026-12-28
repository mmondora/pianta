// Che cosa può uscire dall'app e che cosa non deve entrarci.
import { test } from "node:test"
import assert from "node:assert/strict"
import { readdirSync, readFileSync } from "node:fs"

const radice = new URL("../", import.meta.url)
const sorgenti = ["App", "PiantaCore/Sources"].flatMap(c => readdirSync(new URL(c + "/", radice), { recursive: true }).filter(f => /\.(swift|plist|html)$/.test(f)).map(f => `${c}/${f}`))
const SERVIZI = ["s3.amazonaws.com", "tiles.maps.eox.at"], NOMI_DI_FORMATO = ["www.opengis.net", "www.w3.org", "www.apple.com"]

test("R50: l'app parla solo con i servizi dichiarati e non contiene dati di chi la sviluppa", () => {
  assert.ok(sorgenti.length > 20)
  for (const f of sorgenti) {
    // Gli esempi mostrati nell'app sono inventati, non presi dalla casa di chi la sviluppa.
    if (f.endsWith(".swift")) for (const [, nome] of readFileSync(new URL(f, radice), "utf8").matchAll(/per esempio (Casa [^"\\]+)"/g)) assert.equal(nome, "Casa al mare", f)
    const t = readFileSync(new URL(f, radice), "utf8")
    for (const [, h] of t.matchAll(/https?:\/\/([a-zA-Z0-9.-]+)/g)) assert.ok([...SERVIZI, ...NOMI_DI_FORMATO].includes(h), `${f}: ${h}`)
    // L'unico indirizzo ammesso è l'esempio mostrato a chi configura il Wi-Fi.
    assert.doesNotMatch(t.replace("192.168.1.20", ""), /\/Users\/|[a-z0-9._-]+@[a-z0-9-]+\.[a-z]{2,}|\b(?:192\.168|10\.\d+)\.\d+\.\d+\b/i, f)
  }
})
