# Modifiche
## 0.45
- Progetto condiviso con versione (R58, R59, R60, R61): da Condividi si crea un file `.pianta` per un'altra persona, che lo guarda o ne fa una copia sua, o per un altro proprio dispositivo. Aprendolo si vede versione e differenze prima di confermare; quello di prima si recupera intero. Formato dati invariato (25).

## 0.44
- Porte e finestre (R56): telaio, vetri, oscuramento, coibentazione e trasmittanza, da indicare una volta per tutte quelle uguali del piano o della casa.
- Strati del tetto (R57), dalla pagina del tetto, con sei materiali in più.
- Un muro può essere insieme perimetrale e portante (M15); un comando segna così tutti i perimetrali del piano. Formato dati 25.

## 0.43
- Strati dei muri (M9, M10, M11, M12, M13, M14): per ogni muro segnato si elencano materiali e spessori, con l'origine di ognuno. L'app segnala se la somma non torna, stima la dispersione quando i dati bastano e, da anno e spessore, propone i muri diffusi in Italia come ipotesi. Gli stessi strati si possono dare a tutti i muri perimetrali del piano o della casa. I tramezzi si descrivono una volta sola. Se manca un solo spessore l'app dice quanto resta. Formato dati 24.

## 0.42
- Fonti di calore e apparecchi che scaldano le stanze si collocano come gli altri oggetti, con il tipo e, dove serve, con che cosa funzionano (R55). La scelta "Che cos'è?" è divisa in tre gruppi. Formato dati 23.

## 0.41
- La proprietà si può rinominare, dalla sua pagina (Altro > Rinomina proprietà) e dall'elenco (R54). Formato dati invariato (22).

## 0.40
- DXF per piano o per tutto il rilievo, tetto compreso (R53). Condividi elenca un file intero, uno per il tetto e uno per ogni piano. Nel file intero ogni piano è alla sua quota e ha i suoi livelli; il tetto è in 3D. Il file del singolo piano non cambia. Formato dati invariato (22).

## 0.39
- Copia dei dati, in Impostazioni: salva una copia completa di una proprietà in una cartella e la riporta in un'altra installazione di Pianta (R52). Non sostituisce una proprietà già presente e rifiuta una copia incompleta. Formato dati invariato (22); la copia ha un indice suo, `copia.json` versione 1.

## 0.38
- Preparata per TestFlight: manifesto della privacy (nessun dato raccolto, nessun tracciamento) e dichiarazione sulla crittografia. Il pacchetto archiviato non contiene percorsi del Mac (R50). Il nome d'esempio di una proprietà è inventato. Nessuna funzione nuova, formato dati invariato (22).

## Diorama, 28/12/2026
- In Home Assistant il diorama ha sole, ombre, cielo, meteo, stazione meteo e flussi di energia (R49).
- La pubblicazione si ferma se in Home Assistant trova un disegno o impostazioni che il progetto non conosce.

## 0.37
- Un muro aggiunto da Cosa manca prende l'altezza dei muri a cui si attacca (R48). Prima prendeva quella più comune nella stanza, sbagliata sotto un tetto inclinato.
- Cosa manca segnala i muri già completati così e li corregge con un tocco. Formato dati invariato (22).

## 0.36
- Il tetto è un piano anche nell'app (R47): si sceglie nella pagina della casa, con falde, pendenza, area, colmo e gronda, e nella Vista 3D, dove si toglie scegliendo il piano sotto.
- Vista 3D: un oggetto si può mettere sul tetto. I muri del sottotetto hanno la cima inclinata; prima erano rettangoli.
- Formato dati 22, solo per gli oggetti sul tetto. Il tetto non si salva: si ricava dai muri.

## Diorama, 2026-12-28
- Il tetto è un piano: ha la sua voce, si apre e si solleva quando si apre quello sotto (R47).
- I pannelli solari sono sulla falda, disposti come nel portale dell'impianto e colorati secondo la produzione; accanto potenza, energia di oggi e pannello per pannello per giorno, settimana, mese e anno (R46).

## Diorama, 2026-12-27
- Gli strumenti si accendono e si spengono dal diorama, e si può scrivere un'istruzione a Home Assistant o una domanda a un assistente esterno (R44). Serrature, cancelli e tapparelle restano fuori.
- Il diorama ha il tetto, ricavato dai muri inclinati dell'ultimo piano, e attorno strada, case vicine, giardino e confini (R45).
- Il file per il televisore contiene anche tetto, dintorni, strumenti e crediti.

## 0.35
- La scelta dei dispositivi di Home Assistant dice che cos'è ognuno, dove sta, che cosa fa e quanto segnava (R43). Prima quelli della stanza, poi per gruppi; i computer in rete si aprono a parte.
- Via i doppioni, le porte del router e i vecchi indirizzi senza nome; al posto del nome di fabbrica quello scritto in Home Assistant o sul router.
- Diorama: i cartellini degli strumenti hanno il nome e non si coprono; accanto c'è l'elenco del piano.

## 0.34
- Prese, interruttori e luci si segnano toccando la pianta, senza fotocamera (R41). "Misura con la fotocamera" resta come alternativa.
- Corretto: la ripresa si fermava su "Inquadra il pavimento davanti a te". L'app lo cercava solo in verticale sotto il telefono e ad almeno 90 cm. Ora lo cerca anche dove si inquadra, e se non lo vede si va avanti lo stesso (R40).
- Per dire dove si è c'è un passaggio in meno (R42).
- Formato dati 21.

## 0.33
- Colloca la casa: il disegno si ingrandisce e si rimpicciolisce, e si vedono tutti i piani (R36). Le misure non cambiano.
- Livello dei mobili, sulla pianta e in 3D (R37).
- Vista 3D: si cammina dentro, si guarda dall'alto e si mettono gli strumenti toccando dove stanno (R38).
- Gli oggetti si abbinano ai dispositivi di Home Assistant e compaiono nel diorama con la loro misura (R39). L'elenco si porta sul telefono con `Strumenti/diorama/elenco.py`.
- Formato dati 20.

## 0.32
Colloca la casa sulla mappa non si blocca più. La correzione della 0.31 non bastava: finché il GPS non rispondeva, la mappa si inquadrava sulla pianta e la pianta seguiva la mappa, senza fine. Ora la pianta è disegnata sopra la mappa, ferma al centro. La casa si può confermare solo da vicino. Formato dati invariato (19).

## 0.31
Vista 3D: si vedono anche i piani interrati, attraverso il terreno vicino alla casa; dal menu Terreno e paesaggio si può tenere il terreno pieno. Mappa: Colloca la casa e Segna gli angoli non si bloccano più con una casa grande, perché l'allineamento dei piani non si ricalcola a ogni movimento. Sul telefono si installa la versione finale (Release), che fa i calcoli decine di volte più in fretta. Formato dati invariato (19).

## 0.30
La pagina della casa è in ordine: restano in vista piano, pianta, Cosa manca e stanze. Gli altri comandi stanno in tre menu, Correggi la pianta, Aggiungi al rilievo e Casa intera; note, impianti, eliminati e versioni in una pagina a parte; rinomina, aggiungi o elimina piano e importa nel menu in alto. Nessun comando è stato tolto. Formato dati invariato (19).

## 0.29
Allinea piani: un piano si può mettere a mano. Si tocca un suo bordo e poi il muro dell'altro piano su cui deve stare, una volta per direzione; si può anche trascinare o girare. Il nord è in alto. L'app non lo sposta più da lì e i due piani si muovono insieme, anche in Vista 3D e nel diorama. Formato dati 19.

## 0.28
Allinea piani: mette da solo i piani uno sopra l'altro, con un solo nord, scale in colonna, muri e altezze che tornano. Si vede prima il risultato in 3D, com'è ora e allineato, e per ogni piano si legge che cosa cambia; un piano si può lasciare fermo. Vista 3D: tutta la casa con i piani allineati, da girare con le dita e da aprire piano per piano, sulla foto dall'alto e con il paesaggio vero all'orizzonte. Mappa: la casa si colloca sovrapponendola al tetto, e quel giro diventa il nord; gli angoli della proprietà e del giardino si segnano dalla mappa o con il GPS. Foto e paesaggio sono spenti finché non si accendono in Impostazioni. KML, KMZ e GeoJSON comprendono i confini. Formato dati 18.
Diorama per la domotica (R27): plancia di Home Assistant con la casa a piani, temperature, luci e termostati e il panorama della zona. `Strumenti/diorama/pubblica.py` la aggiorna quando cambia il rilievo.

## 0.27
Cosa manca segnala due errori fra un piano e l'altro. Altezza: piani che si sovrappongono, o diversi da quanto dice la scala misurata; toccando la riga si usa il dislivello della scala o, se manca, si allontanano i piani finché si toccano. Nord: letture di due piani che non concordano, perché una è sbagliata o un piano è girato. Una scala si segna anche sulla pianta, senza fotocamera: si tocca la rampa riconosciuta dalla scansione, oppure gradino, verso e punti in cui gira, come serve quando c'è un pianerottolo intermedio. In Scale si leggono larghezza, lunghezza e salita delle rampe viste. Formato dati invariato.

## 0.25
Studio. Più elementi insieme: stessa altezza o larghezza, stesso spostamento, scegliendoli uno a uno o tutti quelli uguali della stanza o del piano. Muri, porte e finestre si spostano trascinandoli o con le frecce; la calamita li ferma su angoli e linee dei muri vicini, e le porte restano nel loro muro. Livelli separati per pavimenti, muri, porte e finestre, oggetti, scale, misure, nomi e note. Sezione verticale della casa, lungo i muri, di traverso o tracciata a mano, su un piano o tutti. Versioni con nome, da confrontare e riprendere; entrano nella copia HTML solo se richiesto. Nuovi file: STL, PLY e IFC4 dal 3D, JPEG da pianta, 3D e sezione. Dall'app: KMZ insieme a KML e GeoJSON. Corretto: cambiando vista mentre si preparava, un'immagine 3D poteva prendere il nome della pianta. Formato dati invariato.

## 0.24
Altri file. Dallo Studio: CSV con stanze, superfici, misure e loro fonte; SVG in scala 1:50 e PNG della pianta; PNG della vista 3D. Dall'app: KML e GeoJSON con la casa sulla mappa, solo su richiesta ogni volta. Formato dati invariato.

## 0.23
Studio in 3D: prospettiva, assonometria, dall'alto e da dentro, camminando; pieno, trasparente, solo linee o senza i muri davanti; taglio in altezza, un piano o tutti. Toccando un elemento lo si corregge come in pianta. Esporta GLB e OBJ con le correzioni fatte, vuoti di porte e finestre, misure e provenienza (GLB). Nell'app si può eliminare un piano: torna da solo dalle versioni precedenti, senza toccare il resto della casa, e ciò che conteneva dagli eliminati. Formato dati invariato.

## 0.22
Durante la ripresa una piccola mappa mostra le pareti viste (linea verde continua), viste in parte (arancione tratteggiata) e da vedere (rossa a puntini), e una freccia dice dove girarsi: anche in alto, in basso o dove non è stata riconosciuta una parete. Ciò che sta dietro un mobile non viene chiesto. Se si tocca Fine stanza e manca qualcosa, l'app dice che cosa e fa scegliere. Quanto è stata vista ogni superficie resta nel rilievo, con il metodo usato: sensore di profondità, se disponibile durante la ripresa, oppure semplice inquadratura. Cosa manca elenca le pareti viste solo in parte. Se la ripresa si interrompe, ciò che era già stato ripreso viene salvato. Formato dati 17. Provata nel simulatore, con ripresa finta. La mappa di una stanza interrotta non blocca più quelle precedenti, e un'interruzione durante l'elaborazione non fa perdere la stanza.

## 0.21
Chiuse le tre lacune dichiarate nelle regole. Acquisisci stanze: se il riconoscimento non riesce si indica sulla pianta dove si è, mirando i due angoli di un muro, e la stanza nuova va al suo posto; la ripresa parte quando si è nella stanza nuova, non appena l'app sa dov'è. Il nord è in alto anche in PDF e Studio, e nel DXF c'è una freccia: nei file entra solo l'angolo, e si può togliere. Eliminati: bandierine, misure Wi-Fi, access point, impianti, letture del nord e scale si recuperano, e tornano al loro posto anche se la stanza si è spostata. Corretto: una stanza con posizione incerta poteva risultare certa. Una stanza ripresa vicino a un muro con spessore si controlla anche se la ripresa è un'altra. Nei file il nord dice se è magnetico o preso da un altro piano. Formato dati 16. Provata nel simulatore, con ripresa finta; aggancio a mano da provare sul telefono.

## 0.20
Lo spessore di un muro è un dato di quel piano: misurato o stimato, anche solo "almeno", con isolante o controparete e il lato in cui si trova. Una stima si annota e non sposta le stanze. Il valore di un altro piano si vede per confronto e non si copia più. I piani si confrontano sul nucleo del muro. Se il confronto non dice quale lato spostare, sceglie l'utente. Le regole generali dell'app sono in SEMANTIC_MODEL.md, ciascuna con la sua prova. Per rispettarle: se le proposte di sovrapposizione si equivalgono sceglie l'utente; se bussola, bandierine e indicazione a mano non concordano l'app lo dice; una scala senza gradini non è completa; il ripristino tiene note e spessori aggiunti dopo. Formato dati 15.

## 0.19
Cosa manca: tratti senza parete, stanze senza porta o senza pavimento, pareti incerte, posizioni provvisorie, pezzi doppi, spessori, scale e nord. Un tratto senza parete si completa indicando muro, vetrata o aperto: resta segnato come dichiarato. Una stanza si può eliminare, scorrendo sulla sua riga: ciò che conteneva passa a quella che sta nello stesso posto. A fine ripresa l'app dice quanti metri di pareti non ha visto. Formato dati invariato.

## 0.18
Spessore di un muro portante, da Muri perimetrali e portanti: le stanze di un lato si allontanano insieme, con l'anteprima e il confronto con l'altro piano. In Dividi una stanza si toglie il pezzo che un'altra stanza comprende già, così non si conta due volte. Formato dati 14. Provata nel simulatore e, per il calcolo, su una copia di un rilievo vero.

## 0.17
Dividi una stanza: gli ambienti rilevati insieme si separano lungo i muri interni; si possono unire o tagliare a mano. Muri, porte, oggetti, note, misure e scale passano all'ambiente giusto. Formato dati 13. Provata nel simulatore e, per il calcolo, su una copia di un rilievo vero.

## 0.16
Piante con il nord in alto. Il nord viene dalla bussola, appoggiando il telefono a un muro indicato sulla pianta, dalle bandierine GPS o da un giro a mano. Ogni lettura segue la sua stanza. In Allinea stanze la pianta non gira: c'è una freccia. Formato dati 12. Bussola simulata: da provare sul telefono.

## 0.15
Nomi delle stanze dall'app, con la pianta accanto. Censimento dei muri perimetrali e portanti: l'app propone, l'utente corregge; i muri di un piano si vedono in grigio sugli altri e servono a sovrapporre i piani, anche ruotati di un quarto di giro. Formato dati 11. Provata solo nel simulatore e, per il calcolo, su una copia di un rilievo vero.

## 0.14
Scale fra i piani: partenza e arrivo si segnano da fermi, ognuna dal suo piano; con gradini e altezza di un gradino si ricava il dislivello vero, solaio compreso. In pianta, PDF, DXF e Studio. Terrazzo e bandierine GPS sono due comandi separati, con passi numerati e una guida; gli angoli non salvati restano come bozza. Formato dati 10. Provata solo nel simulatore.

## 0.13
Prese, interruttori, luci e altri oggetti: si toccano nell'immagine della fotocamera e l'app chiede cosa sono; posizione e altezza da terra sono misurate. Formato dati 9. Provata solo nel simulatore.

## 0.12
Terrazzo: per partire si tocca sulla pianta dove si è e si mirano i due angoli di un muro, al posto del riconoscimento automatico che sul telefono non riusciva. Un omino mostra la posizione; se è sbagliata si rifà. Persa la posizione, gli angoli segnati restano. Provata solo nel simulatore.

## 0.11
Terrazzi e spazi aperti segnati angolo per angolo; bandierine GPS che situano la casa; schermata Mappa, con le mappe di Apple solo se accese nelle nuove Impostazioni (spente in partenza); icona dell'app. Formato dati 8. Provata solo nel simulatore, con posizione e GPS finti.

## 0.10
Access point in pianta, colore di ogni stanza secondo la ricezione tipica, confronto fra camminate. "Buono" parte da 50 Mbit/s. Formato dati 7. I punti presi fuori dalle stanze scansionate non contano per la stanza accanto. Ripristinare una versione non tocca più misure e access point. Eliminare una camminata chiede conferma. Corretto: dopo una camminata alcuni punti non rispondevano al tocco.

## 0.9
Wi-Fi misurato camminando: la fotocamera riconosce le stanze già acquisite e segue la posizione; in alternativa bastano due tocchi sulla pianta. Formato dati 6. Provato sul dispositivo.

## 0.8
Misura il Wi-Fi: ricezione, invio e ritardo verso un computer di casa, nei punti toccati sulla pianta. Formato dati 5.

## 0.7.1
RoomPlan azzera l'origine a ogni stanza: l'app misura lo spostamento e posiziona da sola la stanza nuova rispetto alla precedente. Da verificare sul dispositivo.

## 0.7
Riallineare è facoltativo: un piano vuoto parte subito, negli altri casi si può continuare senza. In Allinea stanze: rotazione, "Raddrizza", altro piano in trasparenza e spostamento di tutto il piano. Formato dati 4.

## 0.6.1
Versione visibile in fondo all'elenco delle proprietà.

## 0.6
Piani sopra o sotto quello mostrato, con nome a scelta, e piani rinominabili.

## 0.5
Calamita in Allinea stanze: attira la stanza mentre si trascina su muri, angoli, estremità e porte, con linee guida e vibrazione. Si accende e si spegne dal suo pulsante.

## 0.4
Allinea stanze si fa a mano: si trascina la stanza, i muri vicini si agganciano, frecce per rifinire. Le porte in comune sono solo suggerimenti.

## 0.3
Allinea stanze: riaccosta le stanze con le porte in comune. Avviso quando la posizione si perde tra due stanze, diario della posizione, sigle che non si coprono più. Formato dati 3.

## 0.2
Misure con il metro separate dalla scansione e confronto di precisione; sigle di muri, porte e finestre; esportazione PDF, DXF e USDZ; formato dati 2 con migrazione.

## 0.1
Nucleo, app di acquisizione, note vocali, Studio 2D, scambio HTML con controllo dei conflitti.

Correzioni dopo la revisione: riallineamento dopo un'interruzione, note salvate se la stanza finisce da sola, esito della stanza sempre visibile, rientro dal browser che non cancella dati, versioni ripristinabili, testi in modifica salvati prima di condividere, altezza corretta dalla base, protezione delle modifiche non salvate nello Studio.
