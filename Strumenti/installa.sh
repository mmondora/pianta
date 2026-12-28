#!/bin/zsh
# Compila, firma e installa Pianta sull'iPhone indicato in Locale.env (DISPOSITIVO=<UDID>).
# La firma richiede il Portachiavi della sessione grafica: il lavoro gira lì una sola volta, poi viene rimosso.
set -u
radice=${0:A:h:h}; cd $radice || exit 1
source ./Locale.env
app=build-firma/Build/Products/Release-iphoneos/Pianta.app
esito=$radice/build-firma/installa.log
nome=local.pianta.installa

# "chiusa" solo se il telefono ha risposto davvero: nel dubbio non si installa.
stato() {
  local v; v=$(xcrun devicectl device info processes --device $DISPOSITIVO 2>/dev/null) || { echo ignoto; return; }
  [[ $v == *"/Pianta.app/Pianta"* ]] && { echo aperta; return; }
  [[ $v == */launchd* ]] && echo chiusa || echo ignoto
}

lavoro() {
  # La versione finale: quella di sviluppo rende i calcoli decine di volte più lenti e blocca le schermate.
  xcodebuild -project Pianta.xcodeproj -scheme Pianta -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build-firma \
    -allowProvisioningUpdates build > build-firma/compila.log 2>&1 || { grep -E 'error|errSec' build-firma/compila.log | sort -u | head -5; echo "ESITO: compilazione o firma non riuscita"; return; }
  # Installare chiuderebbe l'app e farebbe perdere la stanza in corso.
  case $(stato) in
    aperta) echo "ESITO: Pianta è aperta sul telefono, non installata"; return;;
    ignoto) echo "ESITO: il telefono non dice se Pianta è aperta, non installata"; return;;
  esac
  xcrun devicectl device install app --device $DISPOSITIVO $app > build-firma/telefono.log 2>&1 || { tail -3 build-firma/telefono.log; echo "ESITO: installazione non riuscita"; return; }
  attesa="$(plutil -extract CFBundleShortVersionString raw $app/Info.plist) ($(plutil -extract CFBundleVersion raw $app/Info.plist))"
  presente=$(xcrun devicectl device info apps --device $DISPOSITIVO --bundle-id local.pianta.app 2>/dev/null | awk '/local.pianta.app/{print $3" ("$4")"}')
  [[ $attesa == $presente ]] && echo "ESITO: installata la $presente" || echo "ESITO: non installata, sul telefono c'è la ${presente:-sconosciuta}"
}

if [[ ${1:-} == --lavoro ]]; then lavoro > $esito 2>&1; exit; fi

mkdir -p build-firma; rm -f $esito
plist=$radice/build-firma/$nome.plist dominio=gui/$(id -u)
cat > $plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>Label</key><string>$nome</string><key>RunAtLoad</key><true/>
<key>ProgramArguments</key><array><string>/bin/zsh</string><string>$radice/Strumenti/installa.sh</string><string>--lavoro</string></array></dict></plist>
P
trap 'launchctl bootout $dominio/$nome 2>/dev/null; rm -f $plist' EXIT
launchctl bootstrap $dominio $plist || exit 1
for i in {1..240}; do grep -q '^ESITO' $esito 2>/dev/null && break; sleep 1; done
cat $esito 2>/dev/null; grep -q '^ESITO: installata' $esito 2>/dev/null || { grep -q '^ESITO' $esito 2>/dev/null || echo "ESITO: nessuna risposta in 4 minuti, forse c'è una finestra di consenso sul Mac"; exit 1; }
