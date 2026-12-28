#!/bin/zsh
# Archivia Pianta con l'identificativo di TestFlight e la carica nell'account Apple di chi sviluppa.
# Pubblica qualcosa fuori da questo Mac: solo dopo l'autorizzazione dell'utente, versione per versione.
# La firma richiede il Portachiavi della sessione grafica: il lavoro gira lì una sola volta, come in installa.sh.
set -u
radice=${0:A:h:h}; cd $radice || exit 1
id=com.example.pianta dove=$radice/build-testflight nome=local.pianta.testflight
esito=$dove/esito.log
# Accesso ad App Store Connect: la chiave indicata in Locale.env (CHIAVE_APPSTORE=<file con ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH>), altrimenti l'account di Xcode.
# La chiave resta dov'è: qui non si copia e non si scrive nei registri.
accesso=()
[[ -r Locale.env ]] && source ./Locale.env
if [[ -n ${CHIAVE_APPSTORE:-} ]]; then
  source $CHIAVE_APPSTORE || exit 1
  accesso=(-authenticationKeyPath ${ASC_KEY_PATH/#\~/$HOME} -authenticationKeyID $ASC_KEY_ID -authenticationKeyIssuerID $ASC_ISSUER_ID)
fi

lavoro() {
  rm -rf $dove/Pianta.xcarchive $dove/esce
  xcodebuild archive -project Pianta.xcodeproj -scheme Pianta -configuration Release -destination 'generic/platform=iOS' -derivedDataPath $dove/dd \
    -archivePath $dove/Pianta.xcarchive PIANTA_ID=$id -allowProvisioningUpdates $accesso > $dove/archivia.log 2>&1 || { grep -E 'error|errSec' $dove/archivia.log | sort -u | head -5; echo "ESITO: archivio o firma non riusciti, niente caricato"; return; }
  app=$dove/Pianta.xcarchive/Products/Applications/Pianta.app
  # R50: né un altro identificativo né percorsi di questo Mac.
  [[ $(plutil -extract CFBundleIdentifier raw $app/Info.plist) == $id ]] || { echo "ESITO: identificativo sbagliato, niente caricato"; return; }
  LC_ALL=C grep -aq "$HOME/" $app/Pianta && { echo "ESITO: il programma contiene percorsi di questo Mac, niente caricato"; return; }
  squadra=$(sed -nE 's/^DEVELOPMENT_TEAM *= *([A-Z0-9]+).*/\1/p' Locale.xcconfig)
  cat > $dove/opzioni.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>method</key><string>app-store-connect</string><key>destination</key><string>upload</string>
<key>signingStyle</key><string>automatic</string><key>teamID</key><string>$squadra</string><key>manageAppVersionAndBuildNumber</key><false/></dict></plist>
P
  xcodebuild -exportArchive -archivePath $dove/Pianta.xcarchive -exportPath $dove/esce -exportOptionsPlist $dove/opzioni.plist -allowProvisioningUpdates $accesso > $dove/carica.log 2>&1 \
    || { grep -E 'error' $dove/carica.log | sort -u | head -5; echo "ESITO: caricamento non riuscito"; return; }
  echo "ESITO: caricata la $(plutil -extract CFBundleShortVersionString raw $app/Info.plist) ($(plutil -extract CFBundleVersion raw $app/Info.plist)), ora Apple la elabora"
}

if [[ ${1:-} == --lavoro ]]; then lavoro > $esito 2>&1; exit; fi
[[ ${1:-} == --carica ]] || { echo "Carica Pianta su TestFlight. Per farlo davvero: Strumenti/testflight.sh --carica"; exit 1; }

# Si carica solo ciò che è salvato in Git, nella versione indicata: --carica <commit provato>.
[[ -z $(git status --porcelain) ]] || { echo "Ci sono modifiche non salvate: niente caricato"; exit 1; }
[[ -n ${2:-} && $(git rev-parse HEAD) == $(git rev-parse -q --verify "$2^{commit}") ]] || { echo "Indica il commit provato, che deve essere quello attuale: niente caricato"; exit 1; }
mkdir -p $dove; rm -f $esito
plist=$dove/$nome.plist dominio=gui/$(id -u)
cat > $plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>Label</key><string>$nome</string><key>RunAtLoad</key><true/>
<key>ProgramArguments</key><array><string>/bin/zsh</string><string>$radice/Strumenti/testflight.sh</string><string>--lavoro</string></array></dict></plist>
P
trap 'launchctl bootout $dominio/$nome 2>/dev/null; rm -f $plist' EXIT
launchctl bootstrap $dominio $plist || exit 1
for i in {1..570}; do grep -q '^ESITO' $esito 2>/dev/null && break; sleep 1; done
cat $esito 2>/dev/null; grep -q '^ESITO: caricata' $esito 2>/dev/null
