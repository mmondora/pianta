#!/usr/bin/env python3
"""Porta sul telefono l'elenco dei dispositivi di Home Assistant, per abbinarli agli oggetti segnati in casa.

  python3 Strumenti/diorama/elenco.py rilievo.json [--prova file]

Contiene che cosa sono, dove stanno, che cosa fanno e quanto segnavano in quel momento, per riconoscerli: né indirizzi, né chiavi. Va nella cartella di quella casa, sul telefono.
"""
import json, os, pathlib, subprocess, sys, tempfile, time
from pubblica import LETTURE, RADICE, dispositivi, remoto, stanze

def main():
    if len(sys.argv) < 2: sys.exit(__doc__)
    loc = json.loads((RADICE / "Locale.diorama.json").read_text()); rilievo = json.loads(pathlib.Path(sys.argv[1]).read_text()); casa = rilievo["id"].upper()
    r = json.loads(remoto(loc, {"leggi": LETTURE})); v = stanze(dispositivi(r)[0], r, loc, rilievo)
    dati = json.dumps({"versione": 1, "creato": int(time.time()), "dispositivi": v}, ensure_ascii=False)
    if "--prova" in sys.argv: pathlib.Path(sys.argv[sys.argv.index("--prova") + 1]).write_text(dati); return print(len(v), "dispositivi scritti")
    telefono = dict(r.split("=", 1) for r in (RADICE / "Locale.env").read_text().splitlines() if "=" in r)["DISPOSITIVO"].strip("\"'")
    with tempfile.TemporaryDirectory() as t:
        f = pathlib.Path(t) / "casa-connessa.json"; f.write_text(dati); os.chmod(f, 0o644)
        subprocess.run(["xcrun", "devicectl", "device", "copy", "to", "--device", telefono, "--domain-type", "appDataContainer", "--domain-identifier", "local.pianta.app", "--source", str(f), "--destination", f"Documents/Rilievi/{casa}/casa-connessa.json"], check=True, stdout=subprocess.DEVNULL)
    print(len(v), "dispositivi portati sul telefono")

if __name__ == "__main__": main()
