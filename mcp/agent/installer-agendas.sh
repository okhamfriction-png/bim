#!/bin/bash
# Installe (ou retire avec « retirer ») la lecture des agendas Google sur ce Mac, toutes les 5 minutes.
# Tant qu'elle n'est pas installée, rien de Google n'arrive dans Bim.
set -euo pipefail
ICI="$(cd "$(dirname "$0")" && pwd)"
PLIST="$HOME/Library/LaunchAgents/com.bim.agendas.plist"
launchctl bootout "gui/$(id -u)" "$PLIST" 2>/dev/null || true
if [ "${1:-}" = "retirer" ]; then rm -f "$PLIST"; echo "Lecture des agendas retirée."; exit 0; fi
mkdir -p "$HOME/Library/Logs"
cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.bim.agendas</string>
  <key>ProgramArguments</key><array><string>/usr/bin/python3</string><string>$ICI/agendas.py</string></array>
  <key>StartInterval</key><integer>300</integer>
  <key>EnvironmentVariables</key><dict>
    <key>PATH</key><string>$HOME/.local/bin:$HOME/development/flutter/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
  </dict>
  <key>StandardOutPath</key><string>$HOME/Library/Logs/bim-agendas.log</string>
  <key>StandardErrorPath</key><string>$HOME/Library/Logs/bim-agendas.log</string>
</dict></plist>
PLIST
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Lecture des agendas installée. Journal : ~/Library/Logs/bim-agendas.log"
