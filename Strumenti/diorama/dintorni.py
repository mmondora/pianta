"""Strade, case, acqua e verde attorno alla casa, da OpenStreetMap (© OpenStreetMap contributors, ODbL), nelle coordinate del disegno.

A chi risponde si chiede una zona di circa un chilometro e mezzo, arrotondata: non quale edificio interessa. La risposta resta sul Mac.
"""
import http.client, json, math, os, pathlib, time, urllib.parse, urllib.request
CREDITI = "Dintorni: © OpenStreetMap contributors, ODbL; altezze delle case vicine indicative"
SERVIZI = ("https://overpass-api.de/api/interpreter", "https://overpass.kumi.systems/api/interpreter")
STRADE = {"motorway": 12, "trunk": 9, "primary": 8, "secondary": 7, "tertiary": 6, "residential": 5, "unclassified": 5, "living_street": 5, "service": 3.5, "track": 2.5, "pedestrian": 4, "footway": 1.5, "path": 1.2, "steps": 1.5, "cycleway": 2}
VERDE = {"landuse": {"grass", "meadow", "orchard", "vineyard", "forest", "farmland", "village_green"}, "natural": {"wood", "scrub", "grassland"}, "leisure": {"park", "garden", "pitch"}}
RAGGIO = 48

def cella(lat, lon):
    a, b = math.floor(lat * 100) / 100, math.floor(lon * 100) / 100
    return tuple(round(v, 3) for v in (a - .002, b - .003, a + .012, b + .013))

def scarica(c, copia):
    """La copia vale un mese; se il servizio non risponde vale anche quella vecchia."""
    copia = pathlib.Path(copia).expanduser()
    try:
        vecchia = json.loads(copia.read_text())
        if vecchia["cella"] != list(c) or vecchia["forma"] != 2 or not isinstance(vecchia["elementi"], list): vecchia = None
    # Una copia rovinata vale come nessuna copia.
    except (OSError, ValueError, KeyError, TypeError): vecchia = None
    if vecchia:
        if time.time() - copia.stat().st_mtime < 30 * 86400: return vecchia["elementi"]
    z, k = ",".join(map(str, c)), "[~'^(building|highway|waterway|landuse|natural|leisure)$'~'.']"; q = f"[out:json][timeout:40];(way({z}){k};relation({z})[type=multipolygon]{k};);out tags geom;"
    for u in SERVIZI:
        try:
            r = urllib.request.Request(u, data=urllib.parse.urlencode({"data": q}).encode(), headers={"User-Agent": "diorama-domestico/1.0"})
            e = json.loads(urllib.request.urlopen(r, timeout=45).read())
            # Una risposta con «remark» è a metà.
            if e.get("remark"): continue
            nuova = copia.with_name(copia.name + ".nuova"); copia.parent.mkdir(parents=True, exist_ok=True); nuova.touch(0o600); nuova.write_text(json.dumps({"cella": list(c), "forma": 2, "elementi": e["elements"]})); os.replace(nuova, copia)
            return e["elements"]
        except (OSError, ValueError, KeyError, TypeError, AttributeError, http.client.HTTPException): continue
    return vecchia and vecchia["elementi"]

def anelli(w):
    """I contorni di un elemento. Un lago o una casa con il cortile sono fatti di pezzi da unire; i buchi interni non si disegnano."""
    if w.get("members") is None: return [w.get("geometry") or []]
    pezzi, fatti = [[(q["lat"], q["lon"]) for q in m["geometry"] if q] for m in w["members"] if m.get("role") == "outer" and m.get("geometry")], []
    while pezzi:
        a = pezzi.pop()
        while a and a[0] != a[-1]:
            i = next((i for i, b in enumerate(pezzi) if b and a[-1] in (b[0], b[-1])), None)
            if i is None: break
            b = pezzi.pop(i); a = a + (b if b[0] == a[-1] else b[::-1])[1:]
        if len(a) > 3 and a[0] == a[-1]: fatti.append([{"lat": y, "lon": x} for y, x in a])
    return fatti

def numero(t):
    try: return float(str(t).replace("m", "").replace(",", ".").strip())
    except ValueError: return None

def dentro(p, c):
    r = False
    for (x1, y1), (x2, y2) in zip(c, c[1:] + c[:1]):
        if (y1 > p[1]) != (y2 > p[1]) and p[0] < (x2 - x1) * (p[1] - y1) / (y2 - y1) + x1: r = not r
    return r

def disegna(elementi, l, casa, raggio=RAGGIO):
    """`l`: il luogo del disegno (x, y, latitudine, longitudine, gradi). `casa`: punti che stanno dentro la nostra casa, che non va disegnata due volte."""
    f = math.radians(l["latitudine"]); g = math.radians(l["gradi"])
    mla = 111132.92 - 559.82 * math.cos(2 * f) + 1.175 * math.cos(4 * f); mlo = 111412.84 * math.cos(f) - 93.5 * math.cos(3 * f) + 0.118 * math.cos(5 * f)
    def d(p):
        e, s = (p["lon"] - l["longitudine"]) * mlo, -(p["lat"] - l["latitudine"]) * mla
        return [round(e * math.cos(g) + s * math.sin(g) + l["x"], 1), round(-e * math.sin(g) + s * math.cos(g) + l["y"], 1)]
    def vicino(p):
        # Un tratto lungo può passare accanto alla casa con gli estremi lontani.
        for a, b in zip(p, p[1:]):
            dx, dy = b[0] - a[0], b[1] - a[1]; q = dx * dx + dy * dy; t = max(0, min(1, -(a[0] * dx + a[1] * dy) / q)) if q else 0
            if math.hypot(a[0] + t * dx, a[1] + t * dy) < raggio: return True
        return False
    v = {"raggio": raggio, "strade": [], "acqua": [], "verde": [], "case": []}
    for w, forma in ((w, a) for w in elementi for a in anelli(w)):
        t = w.get("tags", {}); p = [d(q) for q in forma if q]
        if len(p) < 2: continue
        chiuso = p[0] == p[-1] and len(p) > 3
        if t.get("building") and t["building"] != "no":
            c = p[:-1] if chiuso else p; m = [sum(q[k] for q in c) / len(c) for k in (0, 1)]
            # Una casa sul bordo si taglierebbe: conta il suo centro.
            if len(c) < 3 or math.hypot(*m) > raggio * 0.85 or any(dentro(q, c) for q in casa): continue
            piani = numero(t.get("building:levels")); h = numero(t.get("height")) or (piani and piani * 3) or 6
            v["case"].append({"p": c, "h": round(min(h, 30), 1)})
        elif not vicino(p) and not (chiuso and dentro([0, 0], p[:-1])): continue
        elif t.get("highway") in STRADE and t.get("tunnel") != "yes" and t.get("area") != "yes": v["strade"].append({"p": p, "w": STRADE[t["highway"]]})
        elif t.get("waterway") in ("river", "stream", "canal") and not t.get("tunnel"): v["acqua"].append({"p": p, "w": {"river": 12, "canal": 4}.get(t["waterway"], 2)})
        elif chiuso and t.get("natural") == "water": v["acqua"].append({"p": p[:-1]})
        elif chiuso and any(t.get(k) in s for k, s in VERDE.items()): v["verde"].append({"p": p[:-1], "bosco": t.get("landuse") == "forest" or t.get("natural") == "wood"})
    return v
