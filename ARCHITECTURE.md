# Architettura
RoomPlan e ARKit → `ConversioneRoomPlan` → modello `PiantaCore` → `Archivio` su disco → `Scambio` (HTML autonomo) → Studio → `Scambio.unisci`.

`Acquisizione` possiede la sessione AR e la registrazione. `ModelloApp` è l'unico punto che scrive nell'archivio. Lo Studio separa la logica pura (`logica.js`) dall'interfaccia.
Le copie HTML sono indipendenti: non esiste sincronizzazione.
