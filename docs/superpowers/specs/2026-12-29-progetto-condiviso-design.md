# Progetto condiviso con versione

Stato: approvato il 29 dicembre 2026. Primo di quattro pezzi: 1. progetto condiviso; 2. app per Mac; 3. scenari, confronto A/B e sole; 4. gli altri simulatori.

## Perché
L'utente vuole passare un progetto a un'altra app Pianta senza sincronizzazione, sapendo sempre quale versione ha davanti. Serve anche a lui, per spostare il proprio progetto fra iPhone e Mac quando ci sarà l'app per Mac. I dati di una casa stanno solo nel suo progetto.

## Obiettivi
- Un file solo, `.pianta`, da mandare con AirDrop, File, Messaggi o posta e da aprire toccandolo.
- Ogni invio ha un numero di versione, una data e una nota facoltativa.
- Il rilievo ha un solo autore, che può avere più dispositivi. Chi altro lo riceve guarda, e può farne una copia sua.
- Niente si perde e niente si sovrascrive senza dirlo.
- Ciò che si esclude non è nel file.

## Non obiettivi
- Sincronizzazione, account, server, notifiche di versioni nuove.
- Unire modifiche fatte in parallelo. Proposte di modifica e condivisione separata di dati e risultati: ROADMAP, tappa 10.
- Scenari e simulatori: pezzo 3. Il formato deve poterli accogliere.
- Protezione contro chi vuole aggirare il ruolo di autore. È una regola dell'app per evitare confusione, non una difesa. Il file non è cifrato.

## Fallirebbe se
- aggiornando si perdesse una modifica o una mappa della fotocamera;
- un dato escluso fosse ancora leggibile nel file;
- due persone credessero di avere la stessa versione e non fosse vero.

## Strade considerate
1. **File `.pianta` autonomo (scelta).** Si manda come si vuole e funziona senza rete.
2. **Estendere «Copia dei dati».** È una cartella con tutto, anche audio e note private, e pesa centinaia di MB. Resta com'è: è la copia di sicurezza (R52).
3. **iCloud condiviso.** Comodo, ma mette i dati da Apple e lega a un account. L'utente ha escluso la sincronizzazione.

Decisioni dell'utente: un solo autore del rilievo; versione esplicita e nessuna sincronizzazione; app native per modificare e HTML per guardare; questo pezzo prima dell'app per Mac.

## Come si usa

### Inviare
In Condividi, prima voce: **Progetto per un'altra app Pianta**.

```
A chi lo mandi?
 (•) A un'altra persona
 ( ) A un altro mio dispositivo

Includi anche                (solo per un'altra persona)
 [ ] Posizione, confini e bandierine
 [ ] Prese, luci e impianti
 [ ] Wi-Fi e access point
 Le note autorizzate (2 su 5) ci sono sempre. L'audio mai.

Nota  [ finestre del primo piano            ]
Sarà la versione 5                 [Crea il file]
```

- **A un'altra persona:** le tre scelte partono spente a ogni invio.
- **A un altro mio dispositivo:** contiene tutto ciò che serve a continuare il lavoro, comprese tutte le note, l'audio e le scansioni originali. Lo schermo lo dice: «Contiene anche note private, audio e posizione: non mandarlo ad altri. Versioni precedenti, eliminati e mappe della fotocamera restano qui: per cambiare telefono usa Copia dei dati.»
- Se il rilievo non è cambiato dall'ultimo invio, il numero resta lo stesso, anche se cambiano nota o parti incluse. Il file dice sempre quali parti contiene.

### Ricevere
Toccando il file si apre Pianta con un riepilogo. Niente cambia finché non si conferma.

| Situazione | Che cosa si vede |
|---|---|
| Progetto mai visto | «Casa al lago, versione 5, 29 dic 2026». **Aggiungi** |
| Versione più nuova, niente cambiato qui | «Tu hai la 3». **Aggiorna** / **Tieni la 3** |
| Stessa versione, stesse parti | «Hai già la versione 5.» |
| Stessa versione, parti diverse | «Hai già la 5. Questo file aggiunge gli impianti.» o «non contiene più il Wi-Fi». **Aggiorna** / **Lascia com'è** |
| Stesso contenuto, mai scambiato prima | Le due storie si collegano senza chiedere: «È già uguale.» |
| File «per altri» su un dispositivo dell'autore | «Questo è il tuo progetto, in una copia ridotta. Non ho cambiato niente.» Non sostituisce mai |
| File «mio» dove il progetto era ricevuto | «Questo file ti rende autore del progetto.» Si conferma a parte |
| Versione più vecchia | «Hai già la 5, più recente di questa.» **Usa comunque questa** |
| Stessa versione, ma cambiata qui dopo | «Hai già la 5, ma qui il contenuto è diverso.» **Tieni com'è** / **Usa quella del file** |
| Cambiato qui e anche nel file | «Modificato su tutti e due.» **Usa quella arrivata** / **Tieni la mia** |
| File di un'app più recente | «Aggiorna Pianta e riprova.» |
| File rovinato o incompleto | «Il file è incompleto. Non ho cambiato niente.» |

Con **Aggiorna** e **Usa quella arrivata** il progetto di prima finisce in Versioni precedenti, segnato «prima di ricevere la 5». Da lì **Torna a com'era** lo riporta intero, compresi impianti, Wi-Fi e posizione: il ripristino di oggi invece tiene quelli attuali, e resta com'è per le altre versioni. Per l'autore tornare indietro è una modifica come le altre, e l'invio seguente prende un numero nuovo. Il riepilogo elenca che cosa cambia: stanze, piani, misure, infissi, muri, impianti, in numero.

### Da chi non è l'autore
Il progetto mostra «Versione 5, ricevuta il 29 dic» e i comandi che cambiano il rilievo non ci sono. Al loro posto: **Fai una copia mia**. La copia è un progetto nuovo, con un'altra identità, di cui si diventa autori; non riceve più gli aggiornamenti dell'originale e ricorda da quale versione viene. È di sola lettura per intero: anche note, Wi-Fi, impianti e posizione. Così un aggiornamento non deve mai unire niente. Chi riceve può tornare a una versione ricevuta prima, e quella nuova gli viene proposta di nuovo se riapre il file. Può esportare PDF, DXF e HTML, ma non rimandare il progetto come autore.

## Regole
Da scrivere in SEMANTIC_MODEL.md, ciascuna con la sua prova.
- **R58. Un progetto inviato ha una versione.** Il numero cresce di uno a ogni invio con modifiche. Due versioni sono la stessa solo se lo è il loro identificativo: il numero da solo non basta, perché due dispositivi possono creare tutti e due la 5.
- **R59. Il rilievo ha un solo autore.** È autore chi lo crea e ogni suo dispositivo che lo riceve come «mio». Gli altri guardano o ne fanno una copia.
- **R60. Ricevere non perde niente.** La versione di prima resta recuperabile; mappe della fotocamera, audio e file che esistono solo qui restano; se il rilievo è cambiato da tutte e due le parti decide l'utente. Fino alla conferma non si scrive niente. Un file ridotto non sostituisce mai il progetto dell'autore.
- **R61. Ciò che non si include non è nel file.** Vale anche per versioni precedenti, eliminati, audio, note non autorizzate e diario di posizione, che a un'altra persona non vanno mai.

## Dati
Il file è uno ZIP non compresso con: `progetto.json` (versione del formato, identificativo del progetto, numero, identificativo della versione, catena degli identificativi precedenti, data, nota, destinazione «mio» o «altri», parti incluse, elenco dei file con dimensione e SHA-256), `rilievo.json` e, se previsti, `Allegati/`.

Accanto al rilievo, sul dispositivo, un `condivisione.json` conserva: ruolo (autore o ricevuto), ultimo numero, ultimo identificativo, catena, impronta del rilievo a quel momento ed eventuale origine. Senza questo file si è autori e non si è mai inviato niente: i progetti di oggi restano validi e **il formato del rilievo non cambia**. Entra nella Copia dei dati come ogni altro file.

- **Capire se qui è cambiato qualcosa:** si confronta l'impronta del contenuto del rilievo, non `revisione`, perché impianti, Wi-Fi, posizione e nord si salvano senza cambiarla. `modificata` e `revisione` non contano nell'impronta.
- **Capire se è un seguito:** il file è un seguito se nella sua catena c'è l'ultimo identificativo noto qui. Se non c'è e nemmeno il contrario, le storie si sono divise, anche con numeri diversi.
- **Progetti già presenti su due dispositivi** con Copia dei dati: tutti e due autori, senza storia. Se il contenuto è uguale si collegano; se è diverso è un conflitto e decide l'utente. Chi riapre una Copia dei dati è autore, perché quella copia è privata.
- **Numero dopo una scelta:** la versione seguente vale uno più del massimo fra i due, e la catena contiene tutti e due gli identificativi.

### Che cosa entra

| | Altra persona | Mio dispositivo |
|---|---|---|
| Piani, stanze, muri, strati, infissi, tetto, scale | sì | sì |
| Nord | solo l'angolo | letture intere |
| Note | autorizzate, senza audio | tutte, con audio |
| Posizione, confini, bandierine | se scelto | sì |
| Impianti | se scelto, senza abbinamento a Home Assistant | sì |
| Wi-Fi e access point | se scelto | sì |
| Anno di costruzione | no | sì |
| Scansioni originali | no | sì |
| Elenco dei dispositivi di Home Assistant | no | sì, altrimenti gli abbinamenti arrivano senza elenco |
| Foto del paesaggio | no | no, si riscarica |
| Mappe della fotocamera | no | no, valgono solo per il telefono che le ha fatte |
| Versioni precedenti, eliminati, diario | no | no |

### Un file ricevuto non è fidato
Si accettano solo i nomi previsti, senza cartelle risalenti, collegamenti o doppioni; limiti a numero di file e dimensioni; impronte verificate; rilievo validato come ogni altro. Si prepara tutto in una cartella provvisoria, si rilegge e solo alla fine si sostituisce. Se l'app si chiude a metà, resta il progetto di prima.

## Prove
Nucleo: andata e ritorno per tutte e due le destinazioni; ogni riga della tabella «Ricevere»; modifica dei soli impianti riconosciuta; due versioni 5 diverse riconosciute; divisione e ripresa della storia; ogni dato escluso cercato nei byte del file; mappe e audio locali conservati; file tagliato, alterato, con percorsi ostili o troppo grande rifiutato senza cambiare niente; progetto senza `condivisione.json`. App: invio, ricezione, aggiornamento, conflitto, progetto ricevuto senza comandi di modifica, copia propria. Sul dispositivo, con l'utente: AirDrop fra due telefoni o fra la versione installata e quella di TestFlight, e apertura toccando il file.

## Scelte mie, da controllare
Il ricevente è in sola lettura completa. Il numero segue il rilievo e non le parti incluse. Una copia ridotta non tocca mai il progetto dell'autore. Le modifiche ai soli impianti, al Wi-Fi o alla posizione fanno crescere il numero anche se la persona che riceve non ha scelto quelle parti.

## Lasciato a chi costruisce
Nomi interni, disposizione fine delle schermate, limiti numerici, testo del riepilogo delle differenze, icona del documento.

## Limiti da dichiarare
Il file si può copiare e inoltrare: chi lo riceve può darlo ad altri. Una versione già mandata non si ritira. Il ruolo di autore è una convenzione.
