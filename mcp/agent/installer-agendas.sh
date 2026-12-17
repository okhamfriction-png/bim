#!/bin/bash
# Installe (ou retire avec « retirer ») l'accord entre Bim et les agendas Google sur ce Mac, chaque
# minute. « autoriser » redemande le droit d'écrire dans le Calendrier.
# Tant qu'il n'est pas installé, rien de Google n'arrive dans Bim, et rien ne part vers Google.
set -euo pipefail
ICI="$(cd "$(dirname "$0")" && pwd)"
PLIST="$HOME/Library/LaunchAgents/com.bim.agendas.plist"
CHEZ_LUI="$HOME/Library/Application Support/Bim"
APP="$CHEZ_LUI/Bim Agenda.app"

autoriser() {
  local rep; rep="$(mktemp -d)/reponse.json"
  echo "Une fenêtre du Mac demande l'accès au calendrier : clique sur « Autoriser »."
  open -n "$APP" --args --autoriser "$rep"
  for _ in $(seq 600); do [ -f "$rep" ] && break; sleep 1; done
  case "$(cat "$rep" 2>/dev/null)" in
    *complet*) echo "Bim peut écrire dans ton Calendrier." ;;
    *) echo "Pas encore autorisé. Réglages Système → Confidentialité et sécurité → Calendriers → Bim Agenda." ;;
  esac
  rm -rf "$(dirname "$rep")"
}

if [ "${1:-}" = "autoriser" ]; then autoriser; exit 0; fi
launchctl bootout "gui/$(id -u)" "$PLIST" 2>/dev/null || true
if [ "${1:-}" = "retirer" ]; then rm -rf "$PLIST" "$APP"; echo "Agendas Google retirés de ce Mac."; exit 0; fi

# L'outil qui écrit dans le Calendrier : une petite application, pour que le Mac lui donne ce droit à
# elle seule. Reconstruite seulement si son code a changé : le Mac redemanderait l'autorisation.
SOMME="$(shasum -a 256 "$ICI/bim-agenda.swift" | cut -d' ' -f1)"
if [ "$(cat "$APP/Contents/Resources/somme" 2>/dev/null)" != "$SOMME" ]; then
  mkdir -p "$CHEZ_LUI"; rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
  cat > "$APP/Contents/Info.plist" <<INFO
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>com.bim.agenda</string>
  <key>CFBundleName</key><string>Bim Agenda</string>
  <key>CFBundleExecutable</key><string>bim-agenda</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Pour ajouter, modifier et supprimer dans Google les événements que tu changes depuis Bim.</string>
</dict></plist>
INFO
  swiftc -O "$ICI/bim-agenda.swift" -o "$APP/Contents/MacOS/bim-agenda"
  echo "$SOMME" > "$APP/Contents/Resources/somme"
  codesign --force --sign - "$APP" 2>/dev/null
fi

mkdir -p "$HOME/Library/Logs"
cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.bim.agendas</string>
  <key>ProgramArguments</key><array><string>/usr/bin/python3</string><string>$ICI/agendas.py</string></array>
  <key>StartInterval</key><integer>60</integer>
  <key>EnvironmentVariables</key><dict>
    <key>PATH</key><string>$HOME/.local/bin:$HOME/development/flutter/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
  </dict>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/bim-agendas.log</string>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/bim-agendas.log</string>
</dict></plist>
PLIST
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Agendas Google installés, relevés chaque minute. Journal : ~/Library/Logs/bim-agendas.log"
echo "Pour écrire dans Google : $0 autoriser"
