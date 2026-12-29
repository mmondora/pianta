# Progetto condiviso con versione: piano

> **Per chi esegue:** usare superpowers:executing-plans, un compito alla volta. I passi hanno una casella (`- [ ]`).

**Scopo:** mandare un progetto a un'altra app Pianta in un file `.pianta` con versione, e riceverlo senza perdere niente.

**Architettura:** tutto ciò che decide sta in `PiantaCore` e si prova sul Mac: contenitore ZIP, contenuto del file, confronto fra versioni, scrittura nell'archivio. L'app aggiunge due schermate, l'apertura del file e la sola lettura. Lo stato sta in `condivisione.json`, accanto al rilievo.

**Strumenti:** Swift 6, Foundation, CryptoKit, SwiftUI, Swift Testing, XCUITest.

**Progetto:** `docs/superpowers/specs/2026-12-29-progetto-condiviso-design.md`

## Vincoli
- Il formato del rilievo resta 25. `condivisione.json` e `progetto.json` hanno una loro `versione`, 1.
- Nessuna rete, nessuna libreria nuova, solo API pubbliche. Dati di prova inventati.
- Testi in italiano. Regole R58–R61, ognuna con il nome della sua prova.
- Limiti del file ricevuto: 256 MB, 5000 file, nomi fino a 200 caratteri.

## Da tenere d'occhio
- Migrazione: un'app aggiornata non deve credere modificato un rilievo solo perché cambia il numero di formato (compito 2).
- Lo stesso file aperto due volte non deve creare copie inutili (compito 4).
- Un progetto rimandato dopo «Tieni la mia» deve risultare un seguito per chi aveva l'altra versione (compito 3).
- `condivisione.json` illeggibile: il progetto resta apribile (compito 4).
- Una nota in scrittura non deve finire in un progetto ricevuto con le stesse note (compito 5).

### 1. Contenitore
File: `PiantaCore/Sources/PiantaCore/Zip.swift`, `Cartografia.swift`; prova `ZipTests.swift`.
Produce: `enum Zip { static func scrivi(_ v: [(nome: String, dati: Data)]) -> Data; static func leggi(_ d: Data) throws -> [String: Data]; static func crc32(_ d: Data) -> UInt32 }`.
- [ ] Prove: andata e ritorno con più file e con un file vuoto; KMZ identico a prima; rifiutati file tagliato a ogni punto, un byte cambiato, nome doppio, `../x`, `/x`, `a\b`, file compresso, dimensioni false.
- [ ] Scrivere `Zip`; `Cartografia.kmz` lo usa. `swift test --filter "zip|kmz"` passa.

### 2. Contenuto del file
File: `Condivisione.swift`, `Nord.swift`; prova `RegoleCondivisioneTests.swift`.
Produce:
- `enum Destinazione: String { case mio, altri }`, `enum ParteCondivisa: String, CaseIterable { case posizione, impianti, wifi }`
- `struct Pacchetto { testa: Testa; proprieta: Proprieta; allegati: [String: Data]; casaConnessa: Data? }`, con `codifica() throws -> Data` e `static leggi(_:) throws -> Pacchetto`
- `Testa`: `versione, progetto, numero, identificativo, catena, creata, nota, destinazione, parti, file`
- `Proprieta.perAltri(_ parti: Set<ParteCondivisa>) -> Proprieta`, `Proprieta.impronta: String`
- [ ] Prove: per ogni dato escluso un testo segnaposto cercato nei byte del file; ogni parte scelta c'è; l'abbinamento a Home Assistant mai per altri; impronta uguale cambiando solo `revisione`, `modificata`, `versione`, diversa cambiando un impianto; file con allegati destinato ad altri rifiutato; formato futuro rifiutato.
- [ ] `nord(su:)` usa `orientamento` quando non c'è altro, così il nord si vede anche in un progetto ricevuto.

### 3. Confronto
Produce: `StatoCondivisione` (autore, numero, identificativo, catena, impronta, parti, data, nota, ricevuta, origine, prima) e `func confronta(_ p: Pacchetto, con locale: Proprieta?, stato: StatoCondivisione?) -> Situazione`, con i casi `nuovo, piuNuova, uguale, partiDiverse, giaUguale, piuVecchia, conflitto, ridotta, diventaAutore`; `differenze(da:a:) -> [String]`.
- [ ] Una prova per ogni riga della tabella «Ricevere», più: due versioni 5 diverse; seguito dopo «Tieni la mia».

### 4. Archivio
Produce, su `Archivio`: `stato(_:)`, `preparaInvio(_:a:parti:nota:adesso:) -> (Pacchetto, StatoCondivisione)`, `ricevi(_:adesso:)`, `tieniLaMia(_:)`, `tornaAPrima(_:di:)`, `copiaMia(_:nome:)`, `soloLettura(_:)`.
- [ ] Prove: invio ripetuto senza modifiche tiene il numero; modifica dei soli impianti lo aumenta; ricevere conserva mappe, audio, eliminati e diario; il ritorno riporta anche Wi-Fi e impianti; chi riceve torna alla 3 e la 5 gli viene riproposta; `condivisione.json` rovinato; Copia dei dati conserva il ruolo; nessuna scrittura prima della conferma.

### 5. App
File: `InviaProgettoView.swift`, `RiceviProgettoView.swift`, `ModelloApp`, `PiantaApp`, `Viste`, `CondividiView`, `ImpostazioniView`, `MappaView`, `TettoView`, `VistaCasaView`, `ImpiantiView`, `EliminatiView`, `project.yml`.
- [ ] Tipo di documento `local.pianta.progetto`, estensione `pianta`; apertura con `onOpenURL` e da «Apri un progetto ricevuto».
- [ ] La sola lettura è garantita in `ModelloApp`, dove passa ogni scrittura; le schermate tolgono i comandi.
- [ ] Prove dell'interfaccia: `testInviaProgetto`, `testRiceviProgetto`, `testAggiornaEConflitto`.

### 6. Chiusura
- [ ] R58–R61 in SEMANTIC_MODEL.md; DATA_MODEL, PRIVACY, DECISIONS, TEST_PLAN, CHANGELOG, ROADMAP, NEXT_STEPS, README; versione 0.45 (47).
- [ ] Revisione indipendente del ramo, correzioni, giro completo delle prove, commit, installazione sul telefono.
