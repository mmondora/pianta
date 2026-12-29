# Modello dati, versione 15
Proprietà → edifici → piani → stanze → superfici e oggetti. Le note stanno nella proprietà e puntano a stanza e superficie.

Su disco: `Rilievi/<ID>/rilievo.json`, `Allegati/` (audio, originali RoomPlan, mappa AR), `Versioni/` (ogni versione precedente).
Date in secondi dal 1970. `revisione` cambia a ogni salvataggio e serve a riconoscere i conflitti al rientro. Al rientro si aggiornano solo nomi, geometria e testi degli elementi noti e si aggiungono le note nuove: ciò che manca nella copia non viene cancellato. Un formato più recente viene rifiutato senza modificarlo.

Misure di una superficie: `larghezza` e `altezza` sono i valori in uso per disegno, aree ed esportazioni. `scansione` conserva quelli del LiDAR e non cambia mai, nemmeno al rientro dal browser. `aMano` contiene quelli presi con il metro o corretti nello Studio; se manca, vale la scansione. `provenienza` riguarda esistenza e posizione, non le misure.

Migrazione da 1 a 2, alla lettura: le superfici osservate copiano le misure in `scansione`; per quelle già corrette la scansione resta assente, perché non è nota. Il file originale finisce in `Versioni/` al primo salvataggio.

Dalla versione 4 ogni stanza ha:
- `riferimento`: la serie di riprese concatenate. RoomPlan azzera l'origine a ogni stanza, quindi ogni stanza ha coordinate proprie e `collocazione` le riporta a quelle comuni. Ogni serie ha una mappa AR, nelle coordinate della sua ultima stanza (`mappa-<id stanza>.bin`; fino alla 0.7 `mappa-<riferimento>.bin` o `mappa-ar.bin`).
- `collocazione`: la trasformata da quella ripresa alla proprietà, già compresa nelle superfici. Una stanza acquisita dopo riceve quella dell'ultima con lo stesso riferimento, composta con lo spostamento dell'origine misurato fra le due.

Una ripresa nuova viene posata in modo provvisorio, con provenienza `ipotizzato`, finché l'utente non la sistema. Migrazione da 3 a 4: `spostamento` diventa una `collocazione` senza rotazione.

Dalla versione 5 la proprietà può avere `wifi`: misure di rete con piano, stanza, punto, data, ricezione e invio (Mbit/s), ritardo (ms) e computer usato. Senza valori, il punto è stato segnato a mano come privo di Wi-Fi. Le misure non entrano mai nella copia condivisa. Migrazione da 4 a 5: il campo è assente.

Dalla versione 6 una misura Wi-Fi può avere `percorsoID`, uguale per i punti di una camminata: la posizione viene dalla fotocamera e c'è solo la ricezione. Un punto senza valori e con `percorsoID` è stato rilevato camminando, perché il telefono non aveva Wi-Fi; senza `percorsoID` è stato segnato a mano. Ricezione 0: Wi-Fi presente ma nessun dato, e il computer è poi tornato a rispondere. Migrazione da 5 a 6: il campo è assente.

Dalla versione 7 la proprietà può avere `accessPoint`: piano, stanza, punto e nome, indicati dall'utente. Come le misure Wi-Fi non entra mai nella copia condivisa. Migrazione da 6 a 7: il campo è assente.

Dalla versione 8: `Stanza.esterna` vale vero per terrazzi e spazi aperti, che hanno solo un pavimento con contorno; `Proprieta.bandierine` contiene punti GPS (latitudine, longitudine, errore in metri) con posizione in pianta e stanza di riferimento facoltative. Le bandierine non entrano nella copia condivisa. Migrazione da 7 a 8: campi assenti.

Dalla versione 9: `Proprieta.impianti` contiene gli oggetti toccati nell'immagine (tipo dichiarato dall'utente, nota, piano, stanza, muro, posizione misurata). Non entrano nella copia condivisa. Migrazione da 8 a 9: campo assente.
`riferimentoID` è la stanza usata per orientarsi: un oggetto fuori dalle stanze rilevate non ne riceve una, ma segue quella.

Dalla versione 10: `Proprieta.scale` collega due piani (`bassoID`, `altoID`). `partenza` e `arrivo` sono il bordo del primo e dell'ultimo gradino, con il verso, i punti in cui la scala gira e la stanza che seguono; `gradini` e `alzata` li scrive l'utente. Entrano nella copia condivisa, come i muri. Migrazione da 9 a 10: campo assente.
Bozza degli angoli di un terrazzo: in UserDefaults, chiave `bozza-area-<piano>`, fuori dal rilievo finché non si salva.

Dalla versione 11: `Superficie.ruolo` vale `perimetrale` o `portante` per i muri indicati dall'utente. Entra nella copia condivisa. Migrazione da 10 a 11: campo assente.

Dalla versione 12: `Proprieta.nord` contiene le letture della bussola o il nord indicato a mano: stanza, direzione in pianta, azimut, errore. Non entra nelle copie condivise e si salva senza cambiare revisione. Migrazione da 11 a 12: campo assente.

Dalla versione 13: `Stanza.divisaDa` indica la stanza acquisita da cui un ambiente è stato ricavato. L'ambiente più grande conserva l'identificatore; tutti condividono mappa AR e scansione originale. Un muro divisorio compare in entrambi gli ambienti, con identificatori diversi. Migrazione da 12 a 13: campo assente.

Dalla versione 14: `Stanza.scostamento` è quanto la stanza è stata allontanata dando spessore a un muro, nelle coordinate della ripresa. Serve a non fidarsi della posizione di una stanza nuova ripresa vicino a quel muro. Migrazione da 13 a 14: campo assente.

Dalla versione 15: `Piano.spessori` contiene ciò che l'utente sa dello spessore dei muri di quel piano: facce, origine (`misurato` o `stimato`), minimo e massimo in metri, rivestimento facoltativo (spessore, stanza di riferimento e direzione del lato nelle coordinate della sua ripresa), data. Entra nella copia condivisa, come i ruoli. Migrazione da 14 a 15: campo assente.

Dalla versione 16: `Piano.orientamento` (gradi di cui girare la pianta in senso orario perché il nord stia in alto, errore, fonte, eventuale disaccordo). C'è solo nelle copie condivise, e solo se l'utente lo lascia acceso; sul telefono il nord si calcola dalle letture e al rientro il campo si ignora. Migrazione da 15 a 16: campo assente.
Copia completa (R52): una cartella con gli stessi file di `Rilievi/<ID>/` più `copia.json`, che ha una `versione` propria (1), l'identificativo della proprietà, la data e, per ogni file, percorso, byte, data e impronta SHA-256. Si importa anche una cartella senza indice, per esempio `Documents` copiata dal Mac con `devicectl`; in quel caso i file mancanti non si possono riconoscere.
`condivisione.json`, accanto a `rilievo.json`, ha una `versione` propria (1): `autore`, `attuale` (numero, identificativo, impronta del contenuto, parti, data, nota, quando è stata ricevuta), `massimo` (il numero più alto visto), `catena` (identificativi superati), `origine` di una copia propria e `prima` (progetti messi da parte ricevendone un altro, con la revisione in `Versioni/`). Senza il file si è autori e non si è mai mandato niente: il formato del rilievo resta 25. L'impronta non conta `revisione`, `modificata` e `versione`.
File `.pianta` (R58): ZIP non compresso con `progetto.json`, `rilievo.json` e, solo per un proprio dispositivo, `casa-connessa.json` e `Allegati/` con audio delle note e scansioni originali. `progetto.json` ha una `versione` propria (1), identificativo del progetto e della versione, numero, catena, data, nota, destinazione (`mio` o `altri`), parti incluse ed elenco dei file con byte e SHA-256. In lettura si accettano solo questi nomi, fino a 256 MB e 5000 file.
`Piano.orientamento` in un progetto ricevuto dà il nord del piano, perché le letture non ci sono.
`eliminati.json`, accanto a `rilievo.json`, ha una `versione` propria (1) e contiene ciò che è stato eliminato con le stanze a cui era legato, com'erano allora. Non entra nelle copie condivise né nelle versioni.

Dalla versione 17: `Superficie.vista` dice quanto un muro o un pavimento è stato visto durante la ripresa: `esito` (`intera`, `coperta` da un mobile, `parziale`, `mai`) e `metodo` (`profondita` o `inquadratura`). Entra nella copia condivisa. Migrazione da 16 a 17: campo assente, cioè non noto.

Dalla versione 18: `sito` dice dove l'utente ha messo la casa sulla mappa: latitudine e longitudine, lo stesso punto in pianta (`posizione`), la stanza che segue, la data e `verso`, la direzione del nord in pianta (vettore unitario). Vale anche come nord indicato a mano per quel piano; fra i due conta il più recente. `confini` contiene i contorni della proprietà e del giardino: nome, tipo (`proprieta`, `giardino`), data e `angoli` in ordine lungo il bordo, ognuno con latitudine, longitudine, errore in metri e fonte (`mappa`, `gps`). Come le bandierine sono coordinate private: non entrano nelle copie condivise, non creano una nuova revisione e i confini eliminati si recuperano. Migrazione da 17 a 18: campi assenti.

Dalla versione 19: `Piano.posto` dice rispetto a quale piano l'ha messo l'utente (`su`, identificatore di un altro piano dello stesso edificio) e quando (`creato`). Non contiene la posizione, che è già nelle stanze. Migrazione da 18 a 19: campo assente, cioè decide l'app.

Dalla versione 20: `Sito.scala` è la grandezza del disegno sopra la mappa, da 0,8 a 1,5; assente se è a misura vera; non cambia nessuna misura. `Impianto.casa` è il dispositivo di Home Assistant abbinato (`id`, oppure «entita:…» per un comando senza dispositivo, e `nome`). Tre tipi di impianto in più: `sensore`, `telecamera`, `rete`. Migrazione da 19 a 20: campi assenti. Accanto a `rilievo.json` può esserci `casa-connessa.json`, l'elenco dei dispositivi portato dal Mac: non fa parte del rilievo. Per ogni dispositivo può avere anche `alias`, `piano`, `marca`, `cosa`, `gruppo`, `fa`, `adesso` e `stanze` (gli `id` delle stanze del rilievo): tutti facoltativi, la versione dell'elenco resta 1.

Dalla versione 21: `Impianto.indicato` è vero se la posizione è stata toccata sulla pianta o in 3D; assente se l'ha misurata la fotocamera. `Impianto.altezzaTipica` è vero finché l'altezza è solo quella abituale per il tipo. Migrazione da 20 a 21: campi assenti.

Dalla versione 22: `Impianto.sulTetto` è vero se l'oggetto è stato messo sul tetto, sopra il piano `pianoID`; allora `stanzaID` è assente. Migrazione da 21 a 22: campo assente. Il tetto non è nel rilievo: si ricava dai muri.

Dalla versione 23: `Impianto.energia` dice con che cosa funziona una fonte di calore (`gas`, `gasolio`, `pellet`, `legna`, `elettrica`, `pompaCalore`), dichiarato dall'utente; assente se non lo sa o se il tipo lo dice già. `Impianto.tipo` ha undici valori in più: `caldaia`, `pompaCalore`, `stufa`, `camino`, `scaldabagno`, `solareTermico`, `accumulo`, `pavimentoRadiante`, `ventilconvettore`, `climatizzatore`, `scaldasalviette`. Migrazione da 22 a 23: campo assente. Un'app più vecchia rifiuta il file invece di perderli.

Dalla versione 24: `Piano.stratigrafie` contiene gli strati dei muri di quel piano: facce, lato da cui comincia l'elenco (stanza e direzione, come per i rivestimenti), strati in ordine (materiale, spessore in metri, origine `visto`, `documento` o `ipotesi`, conducibilità scritta dall'utente), data. Entra nella copia condivisa, come gli spessori. `Piano.tramezzi` descrive un tramezzo tipico del piano (spessore misurato, strati, data) ed entra nella copia condivisa. `Proprieta.annoCostruzione` è l'anno indicato dall'utente e non entra nella copia condivisa. Migrazione da 23 a 24: campi assenti.

Dalla versione 25: `Superficie.infisso` descrive una porta, una finestra o un varco: `genere` (`finestra`, `portafinestra`, `porta`, `portone`), `telaio`, `vetri` (0 se è cieca), `oscurante`, `coibentato`, `trasmittanza` in W/(m² K) scritta dall'utente, data; ciò che non si sa è assente. Se due stanze vedono la stessa porta il valore è su tutte e due le facce. Entra nella copia condivisa, come gli strati. `Proprieta.tetto` contiene gli strati del tetto, da fuori a dentro, ed entra nella copia condivisa. `Superficie.ruolo` può valere anche `perimetrale portante`. `Strato.materiale` ha sei valori in più: `fibraLegno`, `assito`, `tegoleCemento`, `tegoleLaterizio`, `tegoleGres`, `guaina`. Migrazione da 24 a 25: campi assenti. Un'app più vecchia rifiuta il file invece di perderli.
