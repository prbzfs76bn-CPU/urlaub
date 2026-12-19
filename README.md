# Mein digitaler Aufräumer

Räumt den Mac auf, sortiert Dokumente, Rechnungen und Fotos in eine feste Ordnerstruktur und protokolliert jede Änderung, damit sie sich rückgängig machen lässt.
**Die App bereitet nur vor. Du kontrollierst und bestätigst. Gelöscht wird nichts.**

Hauptordner: Verein · Firma (optional mit Geschäftszweig) · Fahrzeuge · Finanzen · Privat · Fotos und Videos · Archiv.
Die Namen von Verein und Firma gibst du beim ersten Start ein. Sie stehen nicht im Programmcode, sondern nur auf deinem Mac.

## Installieren (ohne Terminal)

1. Auf dem Mac in Safari **urlaub.adh24.de/aufraeumer** öffnen und auf **„Für Mac herunterladen“** klicken.
2. Die ZIP-Datei doppelklicken. Die App **„Mein digitaler Aufräumer“** in den Ordner **Programme** ziehen.
3. **Beim ersten Öffnen** meldet macOS, dass die App nicht von einem verifizierten Entwickler stammt. Das liegt daran, dass sie (noch) nicht bei Apple registriert ist (Apple-Developer-Konto, 99 €/Jahr).
   - Die App einmal öffnen und die Meldung mit „Fertig“ bzw. „OK“ schließen.
   - **Apple-Menü › Systemeinstellungen › Datenschutz & Sicherheit**: Ganz unten steht „Mein digitaler Aufräumer wurde blockiert“. Dort **„Dennoch öffnen“** klicken und bestätigen.
   - Danach öffnet sich die App ganz normal.

## iPhone

Die iPhone-App (Fotos prüfen, Alben, „Für den Mac“, Speicher) liegt im Ordner `iPhoneApp/`. Apple erlaubt Apps auf dem iPhone nur über den App Store, TestFlight (Apple-Developer-Konto, 99 €/Jahr) oder direkt aus Xcode auf einem Mac (mit kostenloser Apple-ID, dann 7 Tage gültig).

## Erster Start

1. Namen von Verein und Firma eintragen.
2. Ersten Benutzer mit Passwort anlegen. Ab dann fragt die App beim Öffnen nach Name und Passwort und sperrt sich nach 15 Minuten ohne Nutzung.
3. Weitere Benutzer unter **Benutzer & Namen**.

## Bedienung

1. **Ordner freigeben:** Schreibtisch, Downloads, Dokumente, Bilder, Filme, Musik, iCloud Drive oder eigene Ordner.
2. **Untersuchen:** Zeigt, was wo liegt und wie viel Platz es belegt. Es wird nichts verändert.
3. **Vorschläge erstellen:** Die App liest PDFs (auch Scans, per Texterkennung auf dem Mac), Word- und Excel-Dateien sowie Fotodaten. Für jede Datei schlägt sie Zielordner, neuen Namen, Grund und Sicherheit vor.
4. **Vorschau & Freigabe:** Häkchen setzen oder entfernen, Dokument ansehen, Ziel oder Namen ändern, dann **„Jetzt einsortieren“**.
5. **Protokoll:** Jede Änderung einzeln oder als ganzen Durchgang zurücklegen.

## Datenschutz

Alles läuft **auf deinem Mac**. Es werden keine Dokumente an fremde Server geschickt. Es gibt keine Kosten für KI-Dienste.

## Projektaufbau

| Ordner | Inhalt |
|---|---|
| `Kern/` | Gemeinsamer Swift-Kern für Mac und iPhone: Erkennung, Ordnerstruktur, Vorschau, Protokoll. Testen mit `swift test --package-path Kern` |
| `MacApp/` | Mac-App (SwiftUI) |
| `project.yml` | Xcode-Projekt (wird mit XcodeGen erzeugt) |
| `Gemeinsam/` | Gemeinsamer Code für Mac und iPhone (Design, Anmeldung, Fotoprüfung) |
| `iPhoneApp/` | iPhone-App |
| `Oberflaechentest/` | Beispieldateien und Skripte für den automatischen Gesamttest mit Bildschirmfotos |
| `.github/workflows/` | Baut und testet die App bei jeder Änderung auf einem Mac von GitHub und stellt sie unter „Releases“ bereit |
| `legacy/` | Erste Version (Node.js + Expo). Bleibt, bis die neue App alles kann |
