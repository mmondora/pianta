# Prossimi passi
Copia ripulita: gli appunti di lavoro su una casa vera non sono qui.

## Da fare
- Tetto nello Studio e nei file esportati (HTML, GLB, OBJ, STL, PLY, IFC) e nella sezione.
- `Acquisizione.rilocalizza` legge la mappa AR (decine di MB) sul thread principale e ferma lo schermo un momento: usare `MappaAR` in `Task.detached` come `CamminoWifi`, ricontrollando la fase dopo l'attesa.
- Pausa voluta e unione di due riprese della stessa stanza.
- Soffitti, anche inclinati.
- Riconoscere i muri guardandosi attorno, al posto dei due angoli.
- Letture dal vivo di Home Assistant sul telefono: oggi si vedono solo nel diorama.
- Riaprire l'IFC in FreeCAD e il KMZ in Google Earth.
- Versione web privata con collegamenti revocabili, grafi degli impianti, ricostruzione fotorealistica, acquisizione dal Mac.

## Da sapere
- Se cambia la foto del panorama va rigenerata la linea dell'orizzonte (`orizzonte` nella configurazione locale).
- L'energia dei singoli pannelli dipende dall'integrazione dell'impianto in Home Assistant.
- Ciò che è stato provato solo nel simulatore è scritto in CHANGELOG.md e LIMITATIONS.md.
