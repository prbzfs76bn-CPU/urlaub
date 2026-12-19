import AufraeumerKern
import SwiftUI

struct FreigabenAnsicht: View {
    @EnvironmentObject var z: AppZustand

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Seitenkopf(titel: "Ordner freigeben",
                           untertitel: "Nur freigegebene Ordner werden untersucht. Beim ersten Zugriff fragt macOS selbst noch einmal nach – bitte „Erlauben“ wählen.")

                Karte(titel: "Übliche Orte", symbol: "folder") {
                    if z.standardorte.isEmpty {
                        HStack { ProgressView().controlSize(.small); Text("Ordner werden gesucht …").foregroundStyle(Farbe.textLeise) }
                    }
                    ForEach(z.standardorte) { ort in
                        OrtZeile(name: ort.name, symbol: ort.symbol, pfad: ort.pfad, empfehlungUnterordner: ort.mitUnterordnern)
                        if ort.id != z.standardorte.last?.id { Divider().overlay(Farbe.linie) }
                    }
                }

                let weitere = z.freigaben.filter { f in !z.standardorte.contains { $0.pfad == f.pfad } }
                Karte(titel: "Weitere Ordner", symbol: "folder.badge.plus") {
                    ForEach(weitere) { f in
                        OrtZeile(name: URL(fileURLWithPath: f.pfad).lastPathComponent, symbol: "folder", pfad: f.pfad, empfehlungUnterordner: true)
                    }
                    Button("Weiteren Ordner wählen …") { z.weiterenOrdnerWaehlen() }
                        .buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                }

                Karte(titel: "Wie geht es weiter?", symbol: "arrow.right.circle") {
                    Text(z.freigaben.isEmpty
                         ? "Gib mindestens einen Ordner frei. Danach geht es hier weiter."
                         : "\(z.freigaben.count) Ordner freigegeben. Als Nächstes schaut die App nur nach, was darin liegt – verändert wird dabei nichts.")
                        .foregroundStyle(Farbe.textLeise)
                    HStack(spacing: 14) {
                        Button("Weiter: Ordner untersuchen") {
                            z.bereich = .start
                            z.analysieren()
                        }
                        .buttonStyle(GrosseSchaltflaeche())
                        .disabled(z.freigaben.isEmpty || z.laeuft)
                        .accessibilityIdentifier("weiter-untersuchen")
                        Button("Zur Übersicht") { z.bereich = .start }
                            .buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                    }
                }

                Karte(titel: "Immer geschützt", symbol: "lock.shield") {
                    Text("Systemordner, Programme, die Fotomediathek, ~/Library und Dateien direkt in deinem Benutzerordner werden nie verändert – auch wenn ein übergeordneter Ordner freigegeben ist.")
                        .foregroundStyle(Farbe.textLeise)
                }
            }
            .padding(28)
        }
        .onAppear { z.orteAktualisieren() }
    }
}

struct OrtZeile: View {
    @EnvironmentObject var z: AppZustand
    let name: String
    let symbol: String
    let pfad: String
    let empfehlungUnterordner: Bool

    var freigabe: Freigabe? { z.freigaben.first { $0.pfad == pfad } }
    /// Im Hintergrund ermittelt (siehe AppZustand.orteAktualisieren). Der iPhone-Eingang wird beim Freigeben angelegt.
    var vorhanden: Bool { z.vorhandeneOrte.contains(pfad) || pfad == AppZustand.iphoneEingang.path || freigabe != nil }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 22)).frame(width: 32).foregroundStyle(Farbe.akzent)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.system(size: 17, weight: .semibold)).foregroundStyle(Farbe.text)
                Text(Format.pfad(pfad)).font(.system(size: 12)).foregroundStyle(Farbe.textLeise)
            }
            Spacer()
            if let f = freigabe {
                Picker("", selection: Binding(
                    get: { f.mitUnterordnern },
                    set: { z.freigeben(pfad, mitUnterordnern: $0) }
                )) {
                    Text("Alles, auch Unterordner").tag(true)
                    Text("Nur lose Dateien").tag(false)
                }
                .labelsHidden()
                .frame(width: 210)
                .help("„Nur lose Dateien“: vorhandene Ordner bleiben, wie sie sind.")
                Button("Freigabe entfernen") { z.freigabeEntfernen(pfad) }
                    .buttonStyle(GrosseSchaltflaeche(farbe: Farbe.textLeise, gefuellt: false))
            } else {
                Button("Freigeben") { z.freigeben(pfad, mitUnterordnern: empfehlungUnterordner) }
                    .buttonStyle(GrosseSchaltflaeche())
                    .disabled(!vorhanden)
            }
        }
        .padding(.vertical, 6)
    }
}
