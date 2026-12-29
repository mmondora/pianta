# Pianta
App per iPhone con LiDAR che rileva edifici interi: stanze, piani, scale, terrazzi, tetto, impianti e Wi-Fi. I rilievi restano sul telefono; si modificano nel browser con un solo file HTML. Contiene anche un diorama della casa per Home Assistant.

Progetto personale, in sviluppo. Non sostituisce un rilievo catastale. Tutti i dati di esempio sono simulati.

- Richieste da cui è nata: PROMPT_ORIGINALE.md
- Specifiche: PRODUCT_REQUIREMENTS.md, SEMANTIC_MODEL.md (regole, ciascuna con la sua prova), DATA_MODEL.md, SPATIAL_COORDINATES.md, CAPTURE_PIPELINE.md, API.md, PRIVACY.md
- Decisioni (ADR): DECISIONS.md
- Stato: CHANGELOG.md, LIMITATIONS.md, TEST_PLAN.md, ROADMAP.md, NEXT_STEPS.md

## Contenuto
- `PiantaCore/`: modello, geometria, archivio, scambio. Solo Foundation.
- `App/`: app iOS (SwiftUI, RoomPlan, ARKit, Speech).
- `Studio/`: editor web senza dipendenze, incorporato nell'app come file unico.
- `UITest/`: prova di modifica, chiusura e riapertura.

## Compilare
Servono Xcode 26 o successivo, XcodeGen e Node.

    node Studio/costruisci.mjs && xcodegen generate
    xcodebuild -project Pianta.xcodeproj -scheme Pianta -destination 'generic/platform=iOS' -derivedDataPath build CODE_SIGNING_ALLOWED=NO build

Per l'iPhone crea `Locale.xcconfig` con `DEVELOPMENT_TEAM = <il tuo team>`, rigenera il progetto e avvia da Xcode. Per gli aggiornamenti: `Strumenti/installa.sh`, con l'UDID del telefono in `Locale.env` (`DISPOSITIVO=...`). Non installa se Pianta è aperta. Il simulatore non ha LiDAR: apri i dati dimostrativi. Lo script installa la versione finale (Release); avviando da Xcode va sul telefono quella di sviluppo, che fa i calcoli molto più lentamente.

## Misure Wi-Fi
Su un Mac collegato al router via cavo e sempre sveglio durante le prove: `node Strumenti/server-wifi.mjs`. Serve anche a `testMisuraWifi` e `testWifiCamminando`. Dopo un aggiornamento va riavviato.

## Diorama in Home Assistant
`python3 Strumenti/diorama/pubblica.py rilievo.json` ricava il diorama e aggiorna la plancia sul server indicato in `Locale.diorama.json`; dice quali stanze collegate non trova più. Le stanze si riconoscono da "Piano/Nome": dopo un nuovo rilievo il collegamento resta se il nome è lo stesso. Se due stanze dello stesso piano hanno lo stesso nome, la chiave comprende l'inizio dell'identificatore, per esempio `P1/Bagno#1A2B3C4D`: un nome ambiguo ferma la pubblicazione ed elenca le chiavi possibili. Con `--prova cartella` scrive solo il file, senza pubblicare. `Strumenti/diorama/panorama.py` ricostruisce il panorama dai riquadri scaricati a parte.

`python3 Strumenti/diorama/elenco.py rilievo.json` porta sul telefono l'elenco dei dispositivi di Home Assistant, da abbinare agli oggetti messi in casa (R39). Pubblicando il diorama, quelli abbinati compaiono al loro posto con la misura del momento.

---

<img src="autore.png" alt="Avatar di Michele Mondora con una tazza di caffè" width="140" align="left">

**Michele Mondora · it-mikesoft**<br>
*working with systems, living with questions*

**Se ti è utile, offrimi un caffè.** Pianta non ha sponsor e non vende niente. Se ti serve, puoi contribuire. Se non ti va, usala lo stesso.

[**☕ Offrimi un caffè**](https://www.paypal.com/donate/?business=SGNE3B4JZUT9S&no_recurring=0&item_name=Pianta+non+ha+sponsor.+Se+ti+%C3%A8+utile%2C+questo+caff%C3%A8+la+tiene+accesa.&currency_code=EUR)

<br clear="left">

**Come nasce.** Codice e documentazione sono scritti con sistemi di intelligenza artificiale (modelli Claude di Anthropic), a partire dalle richieste dell'autore. Le regole hanno prove automatiche, ma possono restare errori: non usare le misure per forature, lavori o pratiche catastali.

**Licenza.** [MIT](LICENSE): puoi usare, modificare e ridistribuire il codice, conservando la nota di copyright. Senza garanzie.
