# Pianta
Rilievo di edifici con iPhone (LiDAR) e modifica nel browser. App, documenti e messaggi in italiano.

## Comandi
- Progetto Xcode: `xcodegen generate` (la fonte è `project.yml`)
- Nucleo: `swift test --package-path PiantaCore`
- Studio: `node Studio/costruisci.mjs` dopo ogni modifica in `Studio/`, poi `node --test Studio/*.test.js`
- Regole, prove e strumenti di Home Assistant: `node --test Strumenti/*.test.mjs`
- Giro completo Swift, Chrome, Swift: `node Studio/prova-browser.mjs`
- Build: vedi README.md
- Installazione sull'iPhone, autorizzata dall'utente per le versioni già provate: `Strumenti/installa.sh`

## Regole
- `App/Risorse/Studio.html` è generato: non modificarlo a mano.
- Metri, Y in alto, matrici per colonne (SPATIAL_COORDINATES.md).
- Ogni cambio del formato salvato richiede nuova `versione`, migrazione e test (DATA_MODEL.md).
- Condividere significa eliminare i dati esclusi, mai nasconderli (PRIVACY.md).
- Ogni richiesta nuova dell'utente si aggiunge parola per parola a PROMPT_ORIGINALE.md, con la regola in cui è entrata.
- Un caso segnalato dall'utente diventa prima una regola generale in SEMANTIC_MODEL.md, con la sua prova, poi codice.
- Distinguere sempre compilato, simulato e verificato sul dispositivo.
- Mai nel repository: rilievi, audio, credenziali, `Locale.xcconfig`, `Locale.env`. Nessuna pubblicazione o servizio esterno senza autorizzazione.
- Per riprendere: NEXT_STEPS.md.
