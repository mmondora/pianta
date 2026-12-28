"""I pannelli solari sulla falda misurata (R46): la disposizione è quella del portale dell'impianto, il tetto è quello del rilievo.

File della disposizione, fuori dal repository. Le lunghezze sono in un'unità qualunque, la stessa per tutte:
  {"falda": [larghezza, altezza], "gradi": 10, "moduli": [["1.1.1", x, y, larghezza, altezza], ...], "potenza": "sensor.x", "energia": "sensor.y"}
`gradi`: di quanto il disegno, con il nord in alto, è girato in senso orario. x e y partono dall'angolo in alto a sinistra della falda, dal lato del colmo.
"""
import math, re

SOPRA = 0.08  # i pannelli stanno poco sopra le tegole

def falda(p, nord):
    """Colmo a sinistra guardando la falda dall'alto con la gronda in basso, versi, misure ed esposizione vera."""
    v = sorted(p, key=lambda q: -q[2]); su, giu = v[:2], v[2:]
    m = lambda a: [sum(q[k] for q in a) / 2 for k in range(3)]
    a, b = m(su), m(giu); piano = math.hypot(b[0] - a[0], b[1] - a[1])
    if piano < 0.1 or a[2] - b[2] < 0.05: return None
    g = [(b[k] - a[k]) / piano for k in (0, 1)]; d = [g[1], -g[0]]
    s = [q[0] * d[0] + q[1] * d[1] for q in su]
    return {"angolo": su[s.index(min(s))], "destra": d, "giu": g, "larga": max(s) - min(s), "lunga": math.hypot(piano, a[2] - b[2]), "piano": piano, "cala": a[2] - b[2], "verso": (math.degrees(math.atan2(g[0], -g[1])) - nord) % 360}

def colloca(d, x, statistiche=()):
    """I pannelli nel disegno, o il motivo per cui non si mettono: orientamento e misure devono concordare con il tetto."""
    t = d.get("tetto"); nord = d.get("nord")
    if not t or nord is None: return None, "manca il tetto misurato o il nord"
    diverso = lambda f: abs((f["verso"] - 180 - x["gradi"] + 180) % 360 - 180)
    v = [(diverso(f), i, f) for i, f in ((i, falda(p, nord)) for i, p in enumerate(t["facce"])) if f]
    if not v or min(v, key=lambda q: q[0])[0] > 15: return None, "nessuna falda ha quell'esposizione"
    _, i, f = min(v, key=lambda q: q[0]); L, A = x["falda"]; scala = f["larga"] / L
    if abs(A * scala / f["lunga"] - 1) > 0.1: return None, f"la falda del portale sarebbe lunga {A * scala:.1f} m, quella misurata è {f['lunga']:.1f} m"
    e = 0.01 / scala  # un centimetro: gli arrotondamenti del disegno
    if any(a < -e or b < -e or a + w > L + e or b + h > A + e or (b + h - e) * scala > f["lunga"] for _, a, b, w, h in x["moduli"]): return None, "un pannello uscirebbe dalla falda"
    def punto(a, b):
        a, b = a * scala, b * scala / f["lunga"]; o = f["angolo"]
        return [round(v, 3) for v in (o[0] + f["destra"][0] * a + f["giu"][0] * b * f["piano"], o[1] + f["destra"][1] * a + f["giu"][1] * b * f["piano"], o[2] - b * f["cala"] + SOPRA)]
    # Le statistiche di Home Assistant hanno il nome del portale, per esempio «Optimizer 1.1.1».
    serie = {m[1]: s["statistic_id"] for s in statistiche if s.get("source") == "solaredge" and (m := re.search(r"Optimizer (\S+)$", s.get("name") or ""))}
    return {"faccia": i, "falda": [round(f["larga"], 2), round(f["lunga"], 2)], "verso": round(f["verso"]),
            "moduli": [{"nome": n, "p": [punto(a, b), punto(a + w, b), punto(a + w, b + h), punto(a, b + h)], "r": [round(q * scala, 3) for q in (a, b, w, h)], **({"serie": serie[n]} if n in serie else {})} for n, a, b, w, h in x["moduli"]],
            **{k: x[k] for k in ("potenza", "energia") if x.get(k)}}, None
