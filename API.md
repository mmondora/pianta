# Interfacce
Nessuna API su Internet. Il file di scambio è HTML con il JSON del modello in `<script id="pianta-dati" type="application/json">`; `<` è codificato come `\u003c`. È accettato anche il JSON puro.

Esportazioni dall'app:
- PDF A4 del piano: pianta in scala, tabella delle misure, note autorizzate.
- DXF ASCII R12, in millimetri; Y del disegno è -Z. Di un piano, a quota zero: livelli PAVIMENTI, MURI, MURI_PERIMETRALI, MURI_PORTANTI, PORTE, FINESTRE, APERTURE, OGGETTI, SCALE, QUOTE, NOMI, NORD. Del tetto: TETTO_FALDE (3DFACE), TETTO_CONTORNI, TETTO_NOMI. Di tutto il rilievo: gli stessi livelli con davanti numero e nome del piano, dal basso (per esempio `2_PIANO_TERRA_MURI`), Z alla quota del piano, più quelli del tetto.
- KML, KMZ (ZIP non compresso con `doc.kml`) e GeoJSON, solo su richiesta: contengono la posizione della casa.
- USDZ di una stanza, generato da RoomPlan dalla scansione originale.

Esportazioni dallo Studio: HTML, JSON, CSV, SVG, PNG, JPEG, GLB, OBJ, STL (millimetri, Z in alto), PLY (metri, Z in alto) e IFC4 (metri, Z in alto; proprietà `Pianta_Rilievo` con provenienza e fonte delle misure; GlobalId ricavato dall'identificatore dell'elemento).
Nel file HTML, `<script id="pianta-versioni">` contiene le versioni dello Studio, se richieste: `[{ nome, creata, stato }]`. L'app non le legge.

Unica eccezione, le misure Wi-Fi: TCP sulla porta 47800 di un computer di casa, annunciato come `_pianta-wifi._tcp`. Il telefono invia `PIANTA1 ritardo|giu|su|flusso` e a capo; il server rimanda i byte, li invia di continuo, oppure ogni 100 ms comunica quanti ne ha ricevuti. Solo indirizzi locali, solo byte casuali.
