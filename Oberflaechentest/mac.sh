#!/bin/bash
# Startet die Testversion der Mac-App mit Beispieldateien und macht Bildschirmfotos jeder Seite.
set -u
APP="build-debug/Build/Products/Debug/Mein digitaler Aufräumer.app/Contents/MacOS/MeinDigitalerAufraeumer"
mkdir -p bilder
for seite in einrichtung anmeldung start freigaben struktur analyse vorschau speicher fotos benutzer protokoll; do
  rm -rf ~/Aufraeumer-Beispiele ~/Aufraeumer-Ziel
  cp -R Oberflaechentest/Beispiele ~/Aufraeumer-Beispiele
  AUFRAEUMER_DEMO="$seite" AUFRAEUMER_SEITE="$seite" "$APP" > "bilder/mac-$seite.log" 2>&1 &
  PID=$!
  case "$seite" in
    vorschau|protokoll) sleep 40 ;;
    analyse|speicher) sleep 15 ;;
    *) sleep 8 ;;
  esac
  osascript -e 'tell application "System Events" to set frontmost of (first process whose unix id is '"$PID"') to true' 2>/dev/null
  sleep 1
  screencapture -x "bilder/mac-$seite.png"
  if [ "$seite" = protokoll ]; then
    { echo "== Ziel nach dem Einsortieren =="; find ~/Aufraeumer-Ziel -type f | sort; echo "== Was in den Beispielen blieb =="; find ~/Aufraeumer-Beispiele -type f | sort; } > bilder/mac-ergebnis.txt
  fi
  kill "$PID" 2>/dev/null; sleep 1; kill -9 "$PID" 2>/dev/null || true
done
exit 0
