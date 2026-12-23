import AppKit
import AufraeumerKern
import SwiftUI

/// Speicher & Programme: zeigt, was Platz belegt. Verändert wird nur nach Bestätigung, und nur über den Papierkorb.
struct SpeicherAnsicht: View {
    @EnvironmentObject var z: AppZustand
    @EnvironmentObject var s: SpeicherZustand
    @State private var deinstallation: Deinstallation?
    @State private var installerBestaetigen = false
    @State private var installerAuswahl: Set<String> = []

    struct Deinstallation: Identifiable {
        var id: String { programm.id }
        var programm: Programm
        var teile: [URL]
        var auswahl: Set<URL>
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Seitenkopf(titel: "Speicher & Programme",
                           untertitel: "Hier siehst du, was Platz belegt. Gelöscht wird nichts – auf Wunsch kommt etwas nach deiner Bestätigung in den Papierkorb und steht im Protokoll.")
                HStack {
                    Button {
                        s.untersuche(freigaben: z.freigaben) { z.statusText = $0 }
                    } label: { Label(s.untersucht ? "Neu untersuchen" : "Speicher untersuchen", systemImage: "internaldrive") }
                        .buttonStyle(GrosseSchaltflaeche())
                        .disabled(s.laeuft)
                    if s.laeuft {
                        ProgressView().padding(.leading, 12)
                        Text("Das kann auf einem vollen Mac einige Minuten dauern.").foregroundStyle(Farbe.textLeise)
                    }
                }
                if s.untersucht {
                    ordnerKarte
                    programmKarte
                    installerKarte
                    grosseDateienKarte
                    cacheKarte
                }
            }
            .padding(28)
        }
        .sheet(item: $deinstallation) { d in
            DeinstallationsBlatt(d: d) { urls in
                let r = s.inPapierkorb(urls, protokoll: z.protokoll)
                z.protokollStand += 1
                z.statusText = "\(r.ok) Teile in den Papierkorb gelegt. Im Protokoll lässt sich das zurücklegen."
                z.meldung = r.fehler.first
                deinstallation = nil
            } abbrechen: { deinstallation = nil }
        }
        .confirmationDialog("Installationsdateien in den Papierkorb legen?", isPresented: $installerBestaetigen) {
            Button("In den Papierkorb (\(installerAuswahl.count))") {
                let r = s.inPapierkorb(installerAuswahl.map { URL(fileURLWithPath: $0) }, protokoll: z.protokoll)
                installerAuswahl = []
                z.protokollStand += 1
                z.statusText = "\(r.ok) Installationsdateien im Papierkorb. Im Protokoll lässt sich das zurücklegen."
                z.meldung = r.fehler.first
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Die Programme selbst bleiben installiert. Nur die heruntergeladenen Installationsdateien kommen in den Papierkorb.")
        }
    }

    var ordnerKarte: some View {
        Karte(titel: "Größte Ordner in deinem Benutzerordner", symbol: "folder") {
            let groesste = Swift.max(s.ordner.first?.groesse ?? 1, 1)
            ForEach(s.ordner.prefix(10)) { o in
                HStack {
                    Text(o.url.lastPathComponent).frame(width: 220, alignment: .leading)
                    ProgressView(value: Double(o.groesse), total: Double(groesste))
                    Text(Format.groesse(o.groesse)).frame(width: 100, alignment: .trailing)
                    zeigen(o.url)
                }
                .foregroundStyle(Farbe.text)
            }
        }
    }

    var programmKarte: some View {
        Karte(titel: "Programme", symbol: "app.badge") {
            if let w = s.warnung {
                Label(w, systemImage: "exclamationmark.triangle").foregroundStyle(Farbe.gelb)
            } else if s.empfehlungen.isEmpty {
                Text("Kein Programm ist seit über einem Jahr ungenutzt.").foregroundStyle(Farbe.textLeise)
            } else {
                Text("Diese Programme wurden lange nicht geöffnet. Prüfe selbst, ob du sie noch brauchst.")
                    .foregroundStyle(Farbe.textLeise)
                ForEach(s.empfehlungen) { e in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.programm.name).font(.system(size: 15, weight: .semibold))
                            Text("\(e.grund) · \(Format.groesse(e.programm.groesse))").foregroundStyle(Farbe.textLeise)
                        }
                        Spacer()
                        Button("Behalten") { s.behalte(e.programm) }
                        Button("Deinstallation vorbereiten") {
                            let teile = [e.programm.url] + Programme.reste(von: e.programm)
                            deinstallation = Deinstallation(programm: e.programm, teile: teile, auswahl: Set(teile))
                        }
                    }
                    .foregroundStyle(Farbe.text)
                    .padding(.vertical, 4)
                }
            }
            DisclosureGroup("Alle Programme (\(s.programme.count)) nach Größe") {
                ForEach(s.programme) { p in
                    HStack {
                        Text(p.name)
                        Spacer()
                        Text(p.zuletztGenutzt.map { "zuletzt " + Format.datumZeit.string(from: $0) } ?? "Nutzung unbekannt")
                            .foregroundStyle(Farbe.textLeise)
                        Text(Format.groesse(p.groesse)).frame(width: 90, alignment: .trailing)
                    }
                    .foregroundStyle(Farbe.text)
                }
            }
            .foregroundStyle(Farbe.text)
        }
    }

    var installerKarte: some View {
        Karte(titel: "Alte Installationsdateien (.dmg, .pkg)", symbol: "shippingbox") {
            if s.installer.isEmpty {
                Text("Keine gefunden.").foregroundStyle(Farbe.textLeise)
            } else {
                AlleKeineKnoepfe(alle: { installerAuswahl = Set(s.installer.map(\.url.path)) }, keine: { installerAuswahl = [] })
                ForEach(s.installer, id: \.url) { d in
                    Toggle(isOn: Binding(get: { installerAuswahl.contains(d.url.path) },
                                         set: { if $0 { installerAuswahl.insert(d.url.path) } else { installerAuswahl.remove(d.url.path) } })) {
                        HStack {
                            Text(d.url.lastPathComponent)
                            Spacer()
                            Text(Format.groesse(d.groesse)).foregroundStyle(Farbe.textLeise)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .foregroundStyle(Farbe.text)
                }
                Button("Ausgewählte in den Papierkorb …") { installerBestaetigen = true }
                    .buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                    .disabled(installerAuswahl.isEmpty)
            }
        }
    }

    var grosseDateienKarte: some View {
        Karte(titel: "Große Dateien über 500 MB in den freigegebenen Ordnern", symbol: "doc.zipper") {
            if s.grosseDateien.isEmpty {
                Text("Keine gefunden.").foregroundStyle(Farbe.textLeise)
            }
            ForEach(s.grosseDateien.prefix(30), id: \.url) { d in
                HStack {
                    Text(Format.pfad(d.url.path)).lineLimit(1)
                    Spacer()
                    Text(Format.groesse(d.groesse)).foregroundStyle(Farbe.textLeise)
                    zeigen(d.url)
                }
                .foregroundStyle(Farbe.text)
            }
        }
    }

    var cacheKarte: some View {
        Karte(titel: "Temporäre Dateien (Caches): \(Format.groesse(s.cacheSumme))", symbol: "clock.arrow.2.circlepath") {
            Text("macOS räumt diese Zwischenspeicher bei Platzmangel selbst auf. Die App zeigt sie nur an.")
                .foregroundStyle(Farbe.textLeise)
            ForEach(s.caches) { c in
                HStack {
                    Text(c.url.lastPathComponent).lineLimit(1)
                    Spacer()
                    Text(Format.groesse(c.groesse)).foregroundStyle(Farbe.textLeise)
                }
                .foregroundStyle(Farbe.text)
            }
        }
    }

    func zeigen(_ url: URL) -> some View {
        Button { NSWorkspace.shared.activateFileViewerSelecting([url]) } label: { Image(systemName: "magnifyingglass") }
            .buttonStyle(.plain)
            .help("Im Finder zeigen")
    }
}

/// Zeigt vor der Deinstallation genau an, was in den Papierkorb käme.
struct DeinstallationsBlatt: View {
    @State var d: SpeicherAnsicht.Deinstallation
    let bestaetigen: ([URL]) -> Void
    let abbrechen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("„\(d.programm.name)“ deinstallieren").font(.system(size: 22, weight: .bold))
            Text("Diese Teile kämen in den Papierkorb. Aus dem Papierkorb oder über das Protokoll lässt sich alles zurücklegen. Abgewählte Teile bleiben, wo sie sind.")
                .foregroundStyle(Farbe.textLeise)
            AlleKeineKnoepfe(alle: { d.auswahl = Set(d.teile) }, keine: { d.auswahl = [] })
            ForEach(d.teile, id: \.self) { u in
                Toggle(isOn: Binding(get: { d.auswahl.contains(u) },
                                     set: { if $0 { d.auswahl.insert(u) } else { d.auswahl.remove(u) } })) {
                    Text(Format.pfad(u.path)).lineLimit(1)
                }
                .toggleStyle(.checkbox)
            }
            HStack {
                Spacer()
                Button("Abbrechen", action: abbrechen).keyboardShortcut(.cancelAction)
                Button("In den Papierkorb legen") { bestaetigen(d.teile.filter { d.auswahl.contains($0) }) }
                    .buttonStyle(GrosseSchaltflaeche(farbe: Farbe.rot))
                    .disabled(d.auswahl.isEmpty)
            }
        }
        .padding(26)
        .frame(width: 620)
        .background(Farbe.hintergrund)
        .foregroundStyle(Farbe.text)
    }
}
