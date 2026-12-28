// Ogni regola di SEMANTIC_MODEL.md cita prove che esistono davvero, o dichiara che cosa manca.
import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync, readdirSync } from "node:fs"

const radice = new URL("../", import.meta.url)
const leggi = p => readFileSync(new URL(p, radice), "utf8").normalize("NFC")
const codice = ["PiantaCore/Tests/PiantaCoreTests/", "UITest/"].flatMap(c => readdirSync(new URL(c, radice)).filter(f => f.endsWith(".swift")).map(f => leggi(c + f))).join("\n")
const prove = new Set([...codice.matchAll(/func ([\p{L}\p{N}_]+)\(/gu)].map(m => m[1]))
const testo = leggi("SEMANTIC_MODEL.md")

test("le prove citate esistono", () => {
  const citate = [...testo.matchAll(/`([\p{L}\p{N}_]+)`/gu)].map(m => m[1])
  assert.ok(citate.length > 10)
  assert.deepEqual(citate.filter(n => !prove.has(n)), [])
})
test("ogni regola dell'app ha una prova", () => {
  const regole = testo.split("\n").filter(r => /^- \*\*R\d+\./.test(r))
  assert.ok(regole.length > 0)
  assert.deepEqual(regole.filter(r => !r.includes("`")), [])
})
