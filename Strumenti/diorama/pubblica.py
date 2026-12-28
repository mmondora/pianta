#!/usr/bin/env python3
"""Aggiorna il diorama in Home Assistant e su un televisore da un rilievo.

  python3 Strumenti/diorama/pubblica.py rilievo.json [--prova cartella]

Le corrispondenze fra stanze ed entità e gli indirizzi stanno in Locale.diorama.json, fuori dal repository.
La pianta entra nella configurazione della plancia, che Home Assistant dà solo a chi ha fatto l'accesso: mai in www/, che è leggibile da chiunque.
"""
import base64, hashlib, ipaddress, json, pathlib, re, subprocess, sys, tempfile
QUI = pathlib.Path(__file__).resolve().parent
RADICE = QUI.parent.parent
import descrivi, dintorni, pannelli

def chiavi(d):
    """«Piano/Stanza» per ogni stanza. Le omonime dello stesso piano prendono tutte l'inizio del loro id («P1/Bagno#1A2B3C4D»): l'ordine nel rilievo può cambiare."""
    nomi = {s["id"]: f"{f['nome']}/{s['nome']}" for f in d["piani"] for s in f["stanze"]}
    return {n if list(nomi.values()).count(n) == 1 else f"{n}#{i[:8]}": i for i, n in nomi.items()}

def scheda(d, loc, panorama):
    k = chiavi(d); nomi = [(f"{f['nome']}/{s['nome']}", s["id"]) for f in d["piani"] for s in f["stanze"]]
    doppi = {n for n, _ in nomi if n not in k}
    k |= {f"{n}#{i[:8]}": i for n, i in nomi}  # con l'id si trova anche una stanza che non ha più omonime
    perse = [n for n in loc["stanze"] if n not in k]
    if dubbie := [(n, x) for n in perse for x in {n, n.rsplit("#", 1)[0]} & doppi]:
        sys.exit("Più stanze con lo stesso nome sullo stesso piano: in Locale.diorama.json scrivi quale.\n" + "\n".join(f"  {n}: " + " oppure ".join(f"{m}#{i[:8]}" for m, i in nomi if m == x) for n, x in dubbie))
    c = {"type": "custom:pianta-diorama", "diorama": d, "stanze": {k[n]: v for n, v in loc["stanze"].items() if n in k},
         **{x: loc[x] for x in ("piani", "esterna", "finestre", "accesi", "crediti", "soglie", "assistente", "meteo", "energia") if x in loc}}
    if panorama: c["panorama"] = "data:image/jpeg;base64," + base64.b64encode(panorama).decode()
    return c, perse

def impronta(b): return hashlib.sha256(b).hexdigest()

def orizzonte(linea, *foto):
    """La linea dell'orizzonte vale solo per la foto da cui è ricavata."""
    if linea and linea.get("panorama") in {impronta(b)[:12] for b in foto if b}: return linea
    if linea: print("ATTENZIONE: la linea dell'orizzonte è di un'altra foto, il cielo non la segue")

# Tutto ciò che questo programma sa scrivere nella scheda.
CHIAVI = {"type", "diorama", "stanze", "piani", "esterna", "finestre", "accesi", "crediti", "soglie", "assistente", "meteo", "energia", "orizzonte", "panorama", "dintorni", "pannelli", "strumenti"}

def estranei(viva, scheda_viva, note):
    """Ciò che in Home Assistant ha aggiunto qualcun altro e che una pubblicazione cancellerebbe."""
    carte = [k for v in (viva or {}).get("views", []) for k in v.get("cards", [])]
    r = [f"l'impostazione «{x}»" for k in carte for x in k if x not in CHIAVI]
    if len(carte) > 1: r.append("altre schede nella plancia")
    if scheda_viva and scheda_viva not in note: r.append("un disegno (scheda.js) che non viene da qui")
    return r

def note(file):
    """Le impronte di tutte le versioni di un file: quella di adesso e quelle salvate nella storia."""
    git = lambda *a: subprocess.run(["git", "-C", str(RADICE), *a], check=True, stdout=subprocess.PIPE).stdout
    nome = str(file.relative_to(RADICE))
    return {impronta(file.read_bytes())} | {impronta(git("show", f"{c}:{nome}")) for c in git("log", "--format=%H", "--", nome).decode().split()}

def attorno(c, luogo, copia):
    """I dintorni nel disegno. Né coordinate né indirizzi: solo forme in metri attorno alla casa."""
    if not luogo: return print("ATTENZIONE: la casa non è collocata sulla mappa, niente dintorni")
    e = dintorni.scarica(dintorni.cella(luogo["latitudine"], luogo["longitudine"]), copia)
    if e is None: return print("ATTENZIONE: OpenStreetMap non risponde, niente dintorni")
    casa = [[sum(q[k] for q in p) / len(p) for k in (0, 1)] for f in c["diorama"]["piani"] for s in f["stanze"] if not s["allAperto"] for p in s["contorni"] if p]
    c["dintorni"] = dintorni.disegna(e, luogo, casa) | {"confini": luogo.get("confini", [])}
    c["crediti"] = " · ".join(x for x in (c.get("crediti"), dintorni.CREDITI) if x)

# Ciò che si può indicare in casa: chi misura o comanda qualcosa, e computer e apparecchi in rete. Telefoni e automobili registrati in Home Assistant no: si spostano.
DOMINI = {"sensor", "binary_sensor", "light", "switch", "climate", "fan", "camera", "lock", "cover", "media_player", "humidifier", "vacuum", "water_heater", "device_tracker"}
MOBILI = {"mobile_app", "tesla_fleet", "upnp"}
RETE = {"fritz", "mikrotik", "ping"}
# La misura principale di uno strumento, in ordine di preferenza: (classe o dominio, chiave nella scheda).
MISURE = [("temperature", "temperatura"), ("humidity", "umidita"), ("carbon_dioxide", "co2"), ("sound_pressure", "rumore"), ("wind_speed", "vento"), ("precipitation", "pioggia"), ("climate", "clima"), ("light", "luce"), ("switch", "comando"), ("fan", "ventola"), ("tv", "audio"), ("speaker", "audio"), ("media_player", "audio"), ("power", "potenza"), ("connectivity", "rete"), ("device_tracker", "rete")]
AVVISI = {k: k for k in ("motion", "occupancy", "door", "window", "smoke", "gas", "moisture", "connectivity")} | {"presence": "occupancy", "opening": "door", "garage_door": "door"}
COMANDI = {"clima", "luce", "comando", "ventola", "audio"}
# Di chi non ha l'app di Home Assistant si vede solo il telefono collegato al router: si riconosce dal nome.
TELEFONI = re.compile(r"iphone|ipad|\bsamsung-di\b|android|galaxy|pixel|redmi|xiaomi|huawei|oneplus|oppo|honor|phone|telefono|cellulare|watch|\btesla\b(?!-)|tesla_model", re.I)
# Le porte e i collegamenti di un router non sono oggetti che stanno in una stanza.
PORTE = re.compile(r"^(?:(?:ether|sfp|sfp-sfpplus|pppoe|pppoe-(?:in|out|wan)|bridge|bridge-?(?:local|lan|wan|pppoe)|vlan|wlan)[-_]?\d*|lo\d*)$", re.I)
# Ciò che apre la casa: anche un semplice interruttore, se si chiama così, non ha pulsante.
VARCHI = re.compile(r"cancell[oi]|cancellett|serratur|serrand|porton|basculant|tapparell|saracinesc|persian|avvolgibil|apri\s?porta|citofon|antifurto|allarme|\bvarc[oh]|\bsbarra|\bport[ae]\b|\bgate\b|\block\b|\bdoor\b|\bshutter\b|\balarm\b", re.I)
INDIRIZZO = re.compile(r"^(?:\d+\.\d+\.\d+\.\d+|(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}|[0-9a-f:]*::[0-9a-f:]*)$", re.I)
LETTURE = ["config/device_registry/list", "config/entity_registry/list", "config/area_registry/list", "config/floor_registry/list", "get_states"]

def fuori_casa(nome):
    """Un indirizzo pubblico, per esempio quello usato per sapere se c'è internet."""
    try: return ipaddress.ip_address(nome or "").is_global
    except ValueError: return False

def dispositivi(r, tutte=None):
    """Dalle letture di Home Assistant: l'elenco per il telefono e, per ogni dispositivo, le sue entità principali. In `tutte`, se c'è, mette per ognuno le entità in uso, tutti i nomi e tutti i tipi, anche di quelle nascoste."""
    disp, ent, aree, stati = (r[t] for t in LETTURE if t != "config/floor_registry/list"); an = {a["area_id"]: a["name"] for a in aree}; pn = {f["floor_id"]: f["name"] for f in r.get("config/floor_registry/list", [])}; ap = {a["area_id"]: pn.get(a.get("floor_id")) for a in aree}; ss = {s["entity_id"]: s for s in stati}; sue = {}
    for e in ent:
        if not (e.get("disabled_by") or e.get("hidden_by")) and e["entity_id"].split(".")[0] in DOMINI: sue.setdefault(e.get("device_id"), []).append(e)
    # «outlet» e «shutter» restano comandi e tapparelle: la classe conta solo per ciò che misura o suona.
    def classe(i):
        d = i.split(".")[0]; c = ss.get(i, {}).get("attributes", {}).get("device_class")
        # La stessa parola dice cose diverse: «gas» in un sensore è un contatore, in un avviso è una fuga; «light» in un avviso è una fotocellula, non una luce.
        if d == "sensor": return {"gas": "gas_consumo", "moisture": "soil_moisture"}.get(c, c) or d
        if d == "binary_sensor": return AVVISI.get(c, d)
        if d == "media_player": return c if c in {"tv", "speaker"} else d
        return d
    def adatta(i, nome): return i.split(".")[0] == "binary_sensor" if nome == "rete" and not i.startswith("device_tracker.") else nome in COMANDI | {"rete"} or i.startswith("sensor.")
    def principali(es):
        v = {}
        # Le entità di diagnostica (temperatura del processore, batteria) non sono la misura dello strumento.
        for k, nome in MISURE:
            if c := sorted(e["entity_id"] for e in es if classe(e["entity_id"]) == k and adatta(e["entity_id"], nome) and (nome == "rete" or not e.get("entity_category"))): v.setdefault(nome, c[0])
        # I comandi di una cassa o di una TV sono secondari, come «muto»: non la accendono.
        if "audio" in v: v.pop("comando", None)
        # Uno strumento senza nessuna di queste misure mostra almeno il suo primo stato.
        if not v: v["altro"] = min((bool(e.get("entity_category")), e["entity_id"]) for e in es)[1]
        return v
    elenco, entita = [], {}
    def stato(i): return ss.get(i, {}).get("attributes", {})
    def scrivi(i, d, area, es, classi, nome=None, rete=False):
        """Ciò che serve per riconoscerlo: che cos'è, dove sta, che cosa fa, quanto segna."""
        utili = [e for e in es if not e.get("entity_category")] or es; pri = entita[i]
        if not nome: nome, alias = descrivi.nome(d, [stato(x).get("friendly_name") for x in pri.values()] + [stato(e["entity_id"]).get("friendly_name") for e in utili[:1]])
        else: alias = None
        # Una stanza può essere indicata sulle entità e non sul dispositivo.
        area = area or next((e["area_id"] for e in utili if e.get("area_id")), None); mod = descrivi.senza_indirizzo(d.get("model")); c, g = descrivi.cosa(classi, None if rete else mod, nome, rete)
        v = {"id": i, "nome": nome, "area": an.get(area), "piano": ap.get(area), "marca": None if rete else (d.get("manufacturer") or "").strip() or None, "modello": None if rete else mod, "classi": classi, "alias": alias, "cosa": c, "gruppo": g, "fa": descrivi.fa(classi, rete), "adesso": descrivi.adesso(pri, ss)}
        elenco.append({k: x for k, x in v.items() if x is not None or k in ("area", "modello")})
    def aggiungi(i, d, area, es, rete=False):
        nome = d.get("name_by_user") or d.get("name") or d.get("model") or "Senza nome"; modello = d.get("model")
        if rete:
            # Di un computer conta se c'è. Il comando che gli toglie internet non si mette a portata di dito.
            if "rete" not in (v := principali(es)): return
            a = stato(v["rete"]); ospite = a.get("host_name"); entita[i] = {"rete": v["rete"]}
            if TELEFONI.search(f"{nome} {modello or ''} {ospite or ''} {a.get('comment') or ''}"): del entita[i]; return
            # Lo stesso apparecchio c'è già con le sue misure: come presenza in rete confonderebbe. Chi l'aveva scelto non lo perde.
            if macdi(d, a) & veri or nome.lower() in nomi: return
            if PORTE.match(nome) and not d.get("name_by_user") and not a.get("comment"): return
            # Sul router si può scrivere che cos'è: vale più del nome di fabbrica.
            nota = descrivi.senza_indirizzo(a.get("comment")); brutto = lambda n: not n or n.lower() == "none" or INDIRIZZO.match(n) or descrivi.SIGLA.search(n) or re.search(r"\d+(-[0-9a-f]+){3}", n, re.I)
            if d.get("name_by_user"): bello = descrivi.senza_indirizzo(nome)
            else: bello = nota or next((descrivi.senza_indirizzo(n) for n in (nome, ospite) if not brutto(n)), None)
            if not bello or INDIRIZZO.match(bello):
                # Un vecchio indirizzo senza nome e non più collegato non è riconoscibile da nessuno. Un indirizzo non esce di qui: ne resta la fine.
                if a.get("restored") or (ss.get(v["rete"]) or {}).get("state") in (None, "unavailable"): return
                bello = f"Senza nome …{re.sub('[^0-9a-zA-Z]', '', nome)[-4:]}"
            scrivi(i, d, area, es, ["rete"], bello, True)
            # Chi cerca la stazione Netatmo trova «Netatmo» sul router: gli si dice dove sono le misure.
            if m := [x["nome"] for x in elenco if x["classi"] != ["rete"] and bello.lower() in ((x.get("marca") or "").lower(), (x.get("modello") or "").lower())]: elenco[-1]["fa"] = "Dice solo se è collegato alla rete. Le misure sono in: " + ", ".join(m[:5])
            return
        entita[i] = principali(es)
        if tutte is not None:
            ogni = [e for e in ent if e["entity_id"] in {x["entity_id"] for x in es} or (e.get("device_id") and e["device_id"] == d.get("id"))]
            tutte[i] = (es, [d.get("name"), d.get("name_by_user"), *(n for e in ogni for n in (e.get("name"), e.get("original_name"), stato(e["entity_id"]).get("friendly_name")) if e["entity_id"].split(".")[0] in ("switch", "light", "fan", "climate", "media_player"))], sorted({e["entity_id"].split(".")[0] for e in ogni}))
        # Un gruppo di altoparlanti non è un oggetto che sta in un posto; chi l'aveva scelto non lo perde. Un gruppo di luci invece si comanda da un punto.
        if re.search(r"speaker group|^group$", modello or "", re.I) and {e["entity_id"].split(".")[0] for e in es if not e.get("entity_category")} <= {"media_player"}: return
        scrivi(i, d, area, es, sorted({classe(e["entity_id"]) for e in es if not e.get("entity_category")} - {"sensor", "binary_sensor", "device_tracker", "connectivity"}))
    def macdi(d, a={}): return {re.sub("[^0-9a-f]", "", x.lower()) for x in [c[1] for c in d.get("connections") or [] if c[0] == "mac"] + [a.get("mac") or ""]} - {""}
    buoni = []
    for d in disp:
        es = sue.get(d["id"]); p = {e["platform"] for e in es or []}
        if not es or d.get("entry_type") == "service" or d.get("disabled_by") or p & MOBILI or fuori_casa(d.get("name")): continue
        buoni.append((d, es, p <= RETE))
    veri = {m for d, _, rete in buoni if not rete for m in macdi(d)}; nomi = {(d.get("name_by_user") or d.get("name") or "").lower() for d, _, rete in buoni if not rete} - {""}
    for d, es, rete in sorted(buoni, key=lambda x: x[2]): aggiungi(d["id"], d, d.get("area_id"), es, rete)
    for e in sue.get(None, []):
        i = e["entity_id"]
        if i.split(".")[0] in {"light", "switch", "climate", "fan", "camera", "cover"}: aggiungi("entita:" + i, {"name": e.get("name") or stato(i).get("friendly_name") or i}, e.get("area_id"), [e])
    # Lo stesso computer può avere più voci sul router, una per ogni collegamento: ne basta una, se possibile quella collegata ora.
    rete = {}
    for x in sorted((x for x in elenco if x["classi"] == ["rete"]), key=lambda x: (x.get("adesso") != "in rete", x["id"])): rete.setdefault(x["nome"].lower(), x["id"])
    elenco = [x for x in elenco if x["classi"] != ["rete"] or x["id"] in rete.values()]
    return sorted(elenco, key=lambda x: (x["nome"].startswith("Senza nome"), x["nome"].lower(), x["id"])), entita

def stanze(v, r, loc, rilievo):
    """Aggiunge a ogni dispositivo le stanze del rilievo in cui sta: quelle collegate in Locale.diorama.json, e quelle con lo stesso nome dell'area di Home Assistant."""
    d = {"piani": [f for e in rilievo["edifici"] for f in e["piani"]]}; k = chiavi(d); piatto = lambda s: re.sub(r"\W", "", s.lower())
    di = {e["entity_id"]: e.get("device_id") or "entita:" + e["entity_id"] for e in r["config/entity_registry/list"]}; area = {x["id"]: x["area"] for x in v}; per, qui = {}, {}
    for n, c in loc.get("stanze", {}).items():
        if n not in k: continue
        for e in [x for y in c.values() for x in (y if isinstance(y, list) else [y]) if isinstance(x, str) and x in di]:
            qui.setdefault(di[e], set()).add(k[n])
            if area.get(di[e]): per.setdefault(area[di[e]], set()).add(k[n])
    noti = {piatto(f["nome"]) for f in d["piani"]}
    def omonime(a, p):
        """Le stanze con il nome dell'area. Più piani possono avere un «Bagno»: conta quello del piano indicato in Home Assistant."""
        t = [(piatto(f["nome"]), s["id"]) for f in d["piani"] for s in f["stanze"] if piatto(a) in (piatto(s["nome"]), piatto(f["nome"] + s["nome"]), piatto(s["nome"] + f["nome"]))]
        return {i for f, i in t if not p or piatto(p) not in noti or f == piatto(p)}, bool(t)
    for x in v:
        # L'area scritta in Home Assistant vale più di un sensore preso in prestito da un'altra stanza.
        o, altrove = omonime(x["area"], x.get("piano")) if x["area"] else (set(), False)
        if t := o or qui.get(x["id"]) or per.get(x["area"]): x["stanze"] = sorted(t)
        # Lo stesso nome c'è, ma su un altro piano: il telefono non deve confonderli.
        elif altrove: x["stanze"] = []
    return v

def comando_di(es, x, nomi=(), altro=()):
    """Che cosa si può comandare dal diorama, e se serve un secondo tocco. Una luce si accende e basta; una presa può tenere acceso un elettrodomestico, un termostato costa.
    `es` sono le entità in uso del dispositivo, `altro` i tipi di tutte, anche nascoste, `nomi` tutti i nomi che ha. Il pulsante porta il nome dell'apparecchio: c'è solo se è chiaro quale entità è l'apparecchio, e mai per ciò che apre la casa, anche dietro un relè."""
    di = {}
    for e in es:
        if not e.get("entity_category"): di.setdefault(e["entity_id"].split(".")[0], []).append(e["entity_id"])
    # Una telecamera non è il suo faro, un robot non è il suo «non disturbare».
    if ({e["entity_id"].split(".")[0] for e in es} | set(altro)) & {"lock", "cover", "valve", "alarm_control_panel", "camera", "vacuum", "lawn_mower", "humidifier", "water_heater", "siren"}: return None
    # Prima ciò che l'apparecchio è, poi i suoi accessori: di un ventilatore si comanda la ventola, non la spia.
    k = next((k for k in ("climate", "fan", "media_player", "light", "switch") if k in di), None)
    if not k or len(di[k]) > 1 or (k == "light" and "switch" in di): return None
    detto = " ".join(str(v) for v in (x.get("nome"), x.get("alias"), x.get("modello"), *nomi, di[k][0].split(".")[1]) if v).replace("_", " ")
    if VARCHI.search(detto) and not (k == "light" and re.search(r"luc[ei]|lamp|far[oi]\b|light", detto, re.I)): return None
    return {"entita": di[k][0], "livello": "subito" if k == "light" or x.get("cosa") in descrivi.LUCI else "conferma"}

def strumenti(d, entita, elenco=[], tutte={}):
    """Gli oggetti abbinati, con le entità da cui leggere. Restituisce anche quelli che in Home Assistant non ci sono più."""
    nomi = {x["id"]: x["nome"] for x in elenco}; voci = {x["id"]: x for x in elenco}
    tutti = [(i, s) for i, f in enumerate(d["piani"]) for s in f.get("strumenti") or []]
    return [{"piano": i, **{k: s[k] for k in ("id", "tipo", "x", "y", "h")}, "nome": nomi.get(s["dispositivo"]) or descrivi.senza_indirizzo(s["nome"]) or "Senza nome", "entita": entita[s["dispositivo"]], **({"comando": c} if (c := comando_di(*tutte.get(s["dispositivo"], ([], [], []))[:1], voci.get(s["dispositivo"], {}), [s["nome"], *tutte.get(s["dispositivo"], ([], [], []))[1]], tutte.get(s["dispositivo"], ([], [], []))[2])) else {})} for i, s in tutti if s["dispositivo"] in entita], [s["nome"] for _, s in tutti if s["dispositivo"] not in entita]

def per_tv(c):
    """Il file per il televisore: la casa della scheda, con tetto, pannelli, dintorni e strumenti se ci sono. Chi lo riceve può rifiutare un file oltre 1 MB o con più di 60 strumenti: resterebbe fermo alla casa di prima."""
    d = c["diorama"]; v = {**d, "chiavi": {i: k for k, i in chiavi(d).items()}}
    if s := c.get("strumenti"):
        v["strumenti"] = s[:60]
        if len(s) > 60: print(f"ATTENZIONE: il televisore riceve 60 strumenti su {len(s)}")
    for k in ("pannelli", "dintorni"):
        if c.get(k): v[k] = c[k]
    if c.get("crediti"): v["crediti"] = c["crediti"]
    scritto = lambda: json.dumps(v, ensure_ascii=False).encode()
    if len(scritto()) >= 1024 * 1024 and v.pop("dintorni", None): print("ATTENZIONE: file troppo grande per il televisore, senza dintorni")
    return scritto()

def remoto(loc, msg):
    """Esegue REMOTO sul server, dove sta la chiave, e ne restituisce l'uscita."""
    ha = loc["homeAssistant"]; prog = base64.b64encode(REMOTO.encode()).decode()
    return subprocess.run(["ssh", "-o", "BatchMode=yes", loc["server"], f"{ha['python']} -c \"import base64;exec(base64.b64decode('{prog}'))\""], input=json.dumps({"token": ha["token"], "ws": ha["ws"], **msg}).encode(), check=True, stdout=subprocess.PIPE).stdout.decode()

def trasferisci(dove, n, permessi="644"):
    """Sostituisce il file solo se è arrivato intero: se la connessione cade, `cat` finisce senza errore anche a metà."""
    return f"mkdir -p {dove.rsplit('/', 1)[0]} && cat > {dove}.nuovo && [ $(wc -c < {dove}.nuovo) -eq {n} ] && chmod {permessi} {dove}.nuovo && mv {dove}.nuovo {dove} || {{ rm -f {dove}.nuovo; echo 'trasferimento incompleto: resta il file di prima' >&2; exit 1; }}"

# Gira sul server, dove sta la chiave di Home Assistant: di qui non passa mai.
REMOTO = r'''
import asyncio, aiohttp, json, os, sys
m = json.load(sys.stdin)
async def main():
    chiave = open(os.path.expanduser(m["token"])).read().strip()
    async with aiohttp.ClientSession() as s, s.ws_connect(m["ws"], max_msg_size=0) as w:
        await w.receive_json(); await w.send_json({"type": "auth", "access_token": chiave})
        if (await w.receive_json())["type"] != "auth_ok": sys.exit("accesso rifiutato")
        n = 0
        async def chiedi(**a):
            nonlocal n; n += 1; await w.send_json({"id": n, **a})
            while (r := await w.receive_json()).get("id") != n: pass
            if not r["success"]: raise RuntimeError(a["type"] + ": " + r["error"]["message"])
            return r["result"]
        if "leggi" in m: return print(json.dumps({t: await chiedi(type=t) for t in m["leggi"]}))
        if "viva" in m:
            try: return print(json.dumps(await chiedi(type="lovelace/config", url_path=m["viva"], force=True)))
            except RuntimeError as e:
                if "config" not in str(e).lower(): raise
                return print("null")
        u = m["percorso"]
        if not any(x["url_path"] == u for x in await chiedi(type="lovelace/dashboards/list")):
            await chiedi(type="lovelace/dashboards/create", url_path=u, title="Diorama", icon="mdi:home-floor-3", show_in_sidebar=True, require_admin=False, mode="storage"); print("plancia creata")
        base = "/local/diorama/scheda.js"; url = base + "?v=" + m["versione"]
        mie = [x for x in await chiedi(type="lovelace/resources") if x["url"].split("?")[0] == base]
        if not mie: await chiedi(type="lovelace/resources/create", res_type="module", url=url)
        elif mie[0]["url"] != url: await chiedi(type="lovelace/resources/update", resource_id=mie[0]["id"], res_type="module", url=url)
        await chiedi(type="lovelace/config/save", url_path=u, config=m["config"])
        assert await chiedi(type="lovelace/config", url_path=u, force=True) == m["config"]
        print("plancia aggiornata e riletta")
asyncio.run(main())
'''

def main():
    if len(sys.argv) < 2: sys.exit(__doc__)
    loc = json.loads((RADICE / "Locale.diorama.json").read_text())
    with tempfile.TemporaryDirectory() as t:
        esce, dove = pathlib.Path(t) / "d.json", pathlib.Path(t) / "luogo.json"
        subprocess.run(["swift", "run", "-q", "-c", "release", "--package-path", str(QUI), "diorama", sys.argv[1], str(esce), str(dove)], check=True)
        d = json.loads(esce.read_text()); luogo = json.loads(dove.read_text()) if dove.exists() else None
    pan = pathlib.Path(loc["panorama"]).expanduser().read_bytes() if loc.get("panorama") else None
    c, perse = scheda(d, loc, pan)
    tvf = pathlib.Path(loc["tv"]["panorama"]).expanduser().read_bytes() if loc.get("tv", {}).get("panorama") else None
    if o := orizzonte(loc.get("orizzonte"), pan, tvf): c["orizzonte"] = o
    if loc.get("dintorni"): attorno(c, luogo, loc["dintorni"])
    if loc.get("pannelli"):
        try: serie = json.loads(remoto(loc, {"leggi": ["recorder/list_statistic_ids"]}))["recorder/list_statistic_ids"]
        except subprocess.CalledProcessError: serie = []; print("ATTENZIONE: Home Assistant non dà le statistiche")
        try: c["pannelli"], perche = pannelli.colloca(d, json.loads(pathlib.Path(loc["pannelli"]).expanduser().read_text()), serie)
        except (OSError, ValueError, KeyError, TypeError) as e: sys.exit(f"La disposizione dei pannelli non si legge ({e!r}): correggi {loc['pannelli']}. Non è stato pubblicato niente.")
        if perche: c.pop("pannelli"); print("ATTENZIONE: niente pannelli sul tetto,", perche)
        elif muti := [m["nome"] for m in c["pannelli"]["moduli"] if "serie" not in m]: print("ATTENZIONE: pannelli senza misure in Home Assistant:", ", ".join(muti))
    if any(f.get("strumenti") for f in d["piani"]):
        tutte = {}; el, en = dispositivi(json.loads(remoto(loc, {"leggi": LETTURE})), tutte); c["strumenti"], mancano = strumenti(d, en, el, tutte)
        for n in mancano: print("ATTENZIONE: in Home Assistant non c'è più", n)
    # Scheda e televisore leggono gli strumenti dall'elenco a parte, con le loro entità.
    for f in d["piani"]: f.pop("strumenti", None)
    for n in perse: print("ATTENZIONE: nel rilievo non c'è più", n)
    plancia = {"title": "Diorama", "views": [{"title": "Diorama", "path": "casa", "panel": True, "cards": [c]}]}
    if "--prova" in sys.argv:
        q = pathlib.Path(sys.argv[sys.argv.index("--prova") + 1]); (q / "plancia.json").write_text(json.dumps(plancia, ensure_ascii=False)); return print("scritto", q / "plancia.json")
    js = (QUI / "scheda.js").read_bytes()
    ha, ssh = loc["homeAssistant"], ["ssh", "-o", "BatchMode=yes", loc["server"]]
    scrivi = lambda dove, b, *permessi: subprocess.run(ssh + [trasferisci(dove, len(b), *permessi)], input=b, check=True)
    # Prima di riscrivere: un'altra persona o un altro programma può aver lavorato direttamente là.
    vera = subprocess.run(ssh + [f"sha256sum {ha['www']}/diorama/scheda.js 2>/dev/null || true"], check=True, stdout=subprocess.PIPE).stdout.decode().split()
    if altri := estranei(json.loads(remoto(loc, {"viva": ha["percorso"]})), vera[0] if vera else None, note(QUI / "scheda.js")):
        sys.exit("In Home Assistant c'è " + ", ".join(altri) + ". Portalo prima nel progetto: non è stato pubblicato niente.")
    scrivi(ha["www"] + "/diorama/scheda.js", js)
    msg = {"percorso": ha["percorso"], "versione": impronta(js)[:10], "config": plancia}
    print(remoto(loc, msg), end="")
    if tv := loc.get("tv"):
        scrivi(tv["cartella"] + "/diorama.json", per_tv(c), "600")
        # Il televisore ha uno schermo più grande e può volere un'immagine sua.
        if ptv := tvf or pan: scrivi(tv["cartella"] + "/panorama.jpg", ptv, "600")
        print("dati del televisore aggiornati")

if __name__ == "__main__": main()
