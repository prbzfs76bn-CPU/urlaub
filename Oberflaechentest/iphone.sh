#!/bin/bash
# Startet die Testversion der iPhone-App im Simulator und macht Bildschirmfotos.
set -u
mkdir -p bilder
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
d=json.load(sys.stdin)["devices"]
l=[x["udid"] for k,v in sorted(d.items()) if "iOS" in k for x in v if x["name"].startswith("iPhone")]
print(l[-1])')
echo "Simulator: $UDID"
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" build-sim/Build/Products/Debug-iphonesimulator/Aufraeumer.app
xcrun simctl addmedia "$UDID" Oberflaechentest/Fotos/*.jpg
xcrun simctl privacy "$UDID" grant photos de.adh24.aufraeumer.iphone
for seite in einrichtung anmeldung start fotos mac benutzer; do
  SIMCTL_CHILD_AUFRAEUMER_DEMO="$seite" SIMCTL_CHILD_AUFRAEUMER_SEITE="$seite" \
    xcrun simctl launch --terminate-running-process "$UDID" de.adh24.aufraeumer.iphone
  if [ "$seite" = fotos ]; then sleep 30; else sleep 10; fi
  xcrun simctl io "$UDID" screenshot "bilder/iphone-$seite.png"
done
exit 0
