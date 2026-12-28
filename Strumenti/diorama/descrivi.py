"""Presenta un dispositivo di Home Assistant a chi lo cerca con gli occhi in una stanza: che cos'è, che cosa fa, quanto segna adesso."""
import re

# Nome dato dalla fabbrica: non dice niente a chi abita la casa.
SIGLA = re.compile(r"(?i:(?=[a-f]*\d)[0-9a-f]{8,})|^(?=.*\d)[0-9A-Z=.:_-]{10,}$")
# IPv4, MAC (anche senza separatori) e IPv6, ovunque siano nel testo.
IP = re.compile(r"\s*\(?(?:\b\d{1,3}(?:[.-]\d{1,3}){3}\b|\b(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}\b|(?<![\w:])[0-9a-f:]*::[0-9a-f:]*|(?<![\w:])(?:[0-9a-f]{1,4}:){7}[0-9a-f]{1,4}|\b(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{12}\b)\)?", re.I)
GRUPPI = ["Sonde e meteo", "Luci e interruttori", "Prese comandate", "Clima", "TV e audio", "Elettrodomestici", "Energia", "Porte e sicurezza", "Altro", "Computer e apparecchi in rete"]
# Si accendono con un tocco solo.
LUCI = {"Luce", "Interruttore della luce", "Comando della luce, dentro la scatola"}
COMANDATI = {"light", "climate", "fan", "humidifier", "water_heater", "camera", "lock", "cover", "tv", "speaker", "vacuum"}
SONDE = {"temperature", "humidity", "carbon_dioxide"}
# Il modello, quando dice più delle entità: (parole, che cos'è, gruppo, classi che lo smentiscono). Vale la prima.
MODELLI = [(r"weather station", "Stazione meteo, unità interna", 0, set()), (r"outdoor module", "Sonda esterna", 0, set()), (r"indoor module", "Sonda interna", 0, set()), (r"anemometer", "Anemometro", 0, set()), (r"rain gauge", "Pluviometro", 0, set()),
    (r"lavastoviglie|dishwasher", "Lavastoviglie", 5, COMANDATI), (r"asciugatrice|\b(tumble )?dryer\b", "Asciugatrice", 5, COMANDATI), (r"lavatrice|washing machine|\bwasher\b", "Lavatrice", 5, COMANDATI), (r"\bfrigo|fridge|refrigerator", "Frigorifero", 5, {"light", "camera"}), (r"\bforno\b|\boven\b", "Forno", 5, {"light", "camera", "fan"}),
    (r"wall connector|\bwallbox\b", "Presa di ricarica per auto", 6, COMANDATI), (r"^se-mtr|energy meter|\bmeter\b", "Contatore di energia", 6, COMANDATI | SONDE | {"gas_consumo", "water"}), (r"^se\d+k|\binverter\b", "Inverter fotovoltaico", 6, COMANDATI | SONDE - {"temperature"}),
    (r"smarther|thermostat|termostato", "Termostato", 3, {"light", "camera"}), (r"water heater|boiler|scaldabagno|scaldacqua", "Scaldacqua", 3, {"light"}), (r"\bheater\b", "Termosifone elettrico", 3, {"light", "water_heater"}),
    (r"light switch", "Interruttore della luce", 1, {"climate", "cover"}), (r"light micro module", "Comando della luce, dentro la scatola", 1, {"climate", "cover"}), (r"\bplug\b|\bpresa\b", "Presa comandata", 2, COMANDATI),
    (r"echo show", "Altoparlante con schermo", 4, set()), (r"\becho\b|google home|nest mini|homepod", "Altoparlante con assistente vocale", 4, set()), (r"soundbar|music flow|\bsj\d", "Soundbar", 4, set()), (r"renderer", "TV o lettore multimediale", 4, set())]
CLASSI = [("camera", "Telecamera", 7), ("lock", "Serratura", 7), ("tv", "Televisore", 4), ("speaker", "Altoparlante", 4), ("climate", "Termostato o climatizzatore", 3), ("fan", "Ventilatore o purificatore", 3), ("humidifier", "Umidificatore o deumidificatore", 3), ("water_heater", "Scaldacqua", 3),
    ("cover", "Tapparella o tenda", 7), ("vacuum", "Robot aspirapolvere", 5), ("light", "Luce", 1), ("motion", "Sensore di movimento", 7), ("occupancy", "Sensore di presenza", 7), ("door", "Sensore porta", 7), ("window", "Sensore finestra", 7), ("smoke", "Rilevatore di fumo", 7), ("gas", "Rilevatore di gas", 7), ("moisture", "Sensore di allagamento", 7),
    ("carbon_dioxide", "Sonda", 0), ("temperature", "Sonda", 0), ("humidity", "Sonda", 0), ("wind_speed", "Anemometro", 0), ("precipitation", "Pluviometro", 0), ("soil_moisture", "Sonda del terreno", 0), ("gas_consumo", "Contatore del gas", 6), ("water", "Contatore dell'acqua", 6), ("switch", "Comando acceso o spento", 1), ("media_player", "Apparecchio audio o video", 4), ("power", "Misuratore di consumo", 6), ("energy", "Misuratore di consumo", 6)]
MISURA = [("temperature", "temperatura"), ("humidity", "umidità"), ("carbon_dioxide", "CO₂"), ("sound_pressure", "rumore"), ("atmospheric_pressure", "pressione"), ("pm25", "polveri sottili"), ("wind_speed", "vento"), ("precipitation", "pioggia"), ("illuminance", "luce"), ("power", "potenza"), ("energy", "energia"), ("soil_moisture", "umidità del terreno"), ("gas_consumo", "consumo di gas"), ("water", "consumo d'acqua")]
AVVISA = [("motion", "movimento"), ("occupancy", "presenza"), ("door", "porta aperta"), ("window", "finestra aperta"), ("smoke", "fumo"), ("gas", "gas"), ("moisture", "acqua")]
COMANDA = [("light", "accende la luce"), ("climate", "regola la temperatura"), ("fan", "regola l'aria"), ("cover", "apre e chiude"), ("lock", "apre e chiude"), ("vacuum", "pulisce"), ("camera", "riprende")]

def senza_indirizzo(n): return IP.sub("", n or "").strip(" -") or None

def nome(d, amichevoli, area=None):
    """Il nome più comprensibile e, se è diverso, l'altro con cui può essere conosciuto. `amichevoli`: i nomi delle sue entità."""
    grezzo = d.get("name_by_user") or d.get("name") or ""; base = senza_indirizzo(grezzo); altri = [n for n in dict.fromkeys(senza_indirizzo(a.split(" - ")[0]) for a in amichevoli if a) if n]
    if not base or SIGLA.search(grezzo):
        if v := next((a for a in altri if not SIGLA.search(a)), None): return v, None
    base = base or senza_indirizzo(d.get("model")) or "Senza nome"
    # «Luce 5» può avere un'entità ribattezzata «Luce corridoio»: è un indizio che serve.
    return base, next((a for a in altri if not a.lower().startswith(base.lower()) and not base.lower().startswith(a.lower()) and not SIGLA.search(a)), None)

def cosa(classi, modello, titolo, rete=False):
    """Che cos'è, in parole, e in quale gruppo cercarlo."""
    if rete: return ("Apparecchio in rete che non dice il suo nome" if (titolo or "").startswith("Senza nome") else "Computer o apparecchio in rete"), GRUPPI[9]
    for p, c, g, no in MODELLI:
        if not no & set(classi) and re.search(p, modello or "", re.I): return c, GRUPPI[g]
    # Nel nome conta solo com'è chiamato: «Luce forno» è una luce, «Forno» è un forno.
    for p, c, g, no in MODELLI:
        if not (no | COMANDATI) & set(classi) and re.match(f"(?:{p})", titolo or "", re.I): return c, GRUPPI[g]
    for k, c, g in CLASSI:
        if k in classi: return c, GRUPPI[g]
    return "Apparecchio", GRUPPI[8]

def fa(classi, rete=False):
    if rete: return "Dice solo se è collegato alla rete: non misura niente"
    v = [t for k, t in COMANDA if k in classi]
    if {"tv", "speaker", "media_player"} & set(classi): v.append("riproduce audio" + ("" if "speaker" in classi else " e video"))
    # Gli altoparlanti hanno comandi secondari, come «non disturbare»: non accendono niente.
    elif "switch" in classi and "light" not in classi: v.append("accende e spegne")
    if m := [t for k, t in MISURA if k in classi]: v.append("misura " + ", ".join(m))
    if m := [t for k, t in AVVISA if k in classi]: v.append("avvisa: " + ", ".join(m))
    t = "; ".join(v); return t[:1].upper() + t[1:] or "Home Assistant non dice che cosa misura o comanda"

def numero(v, d): return f"{v:.{d}f}".replace(".", ",")

def adesso(principali, stati):
    """Che cosa segna in questo momento: spesso è ciò che fa capire qual è."""
    v = []; rotto = False
    for k, e in sorted(principali.items(), key=lambda x: x[0] != "clima"):
        s = stati.get(e); a = (s or {}).get("attributes", {})
        if not s or s["state"] in ("unavailable", "unknown"): rotto = rotto or k != "rete" or len(principali) == 1; continue
        if k == "rete":
            if len(principali) == 1: v.append("in rete" if s["state"] in ("home", "on") else "non in rete")
        elif k in ("comando", "luce", "ventola", "audio"):
            if k != "comando" or "audio" not in principali: v.append("spento" if s["state"] in ("off", "standby") else "in attesa" if s["state"] == "idle" else "acceso")
        elif k == "clima":
            if isinstance(t := a.get("current_temperature"), (int, float)): v.append(f"{numero(t, 1)}°")
            elif s["state"] == "off": v.append("spento")
        elif k != "altro":
            try: x = float(s["state"])
            except ValueError: continue
            u = a.get("unit_of_measurement") or ""; x = 0.0 if abs(x) < 0.05 else x; intero = u == "%" or abs(x) >= 10 or x == int(x)
            v.append(numero(x, 1) + "°" if k == "temperatura" else numero(x, 0 if intero else 1) + ("%" if u == "%" else f" {u}" if u else ""))
    return " · ".join(v) or ("non collegato" if list(principali) == ["rete"] else "non risponde" if rotto or not principali else None)
