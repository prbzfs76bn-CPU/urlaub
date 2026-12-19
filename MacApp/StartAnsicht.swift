import AufraeumerKern
import SwiftUI

struct StartAnsicht: View {
    @EnvironmentObject var z: AppZustand

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Seitenkopf(titel: "Mein digitaler Aufräumer",
                           untertitel: "Die App bereitet alles vor – du kontrollierst und bestätigst. Ohne deine Bestätigung wird nichts verändert oder gelöscht.")

                HStack(alignment: .top, spacing: 16) {
                    schritt(1, "Ordner freigeben", "\(z.freigaben.count) Ordner freigegeben", "folder.badge.plus") {
                        Button("Ordner freigeben") { z.bereich = .freigaben }.buttonStyle(GrosseSchaltflaeche(gefuellt: z.freigaben.isEmpty))
                    }
                    schritt(2, "Untersuchen", z.analysen.isEmpty ? "Was liegt wo? Nur ansehen." : "\(z.analysen.reduce(0) { $0 + $1.gesamtAnzahl }) Dateien gefunden", "magnifyingglass") {
                        Button("Jetzt untersuchen") { z.analysieren() }
                            .buttonStyle(GrosseSchaltflaeche(gefuellt: !z.freigaben.isEmpty && z.analysen.isEmpty))
                            .disabled(z.freigaben.isEmpty || z.laeuft)
                    }
                    schritt(3, "Aufräumen vorbereiten", "Vorschläge ansehen, abwählen, bestätigen", "checklist") {
                        Button("Vorschläge erstellen") { z.vorschauErstellen() }
                            .buttonStyle(GrosseSchaltflaeche(gefuellt: !z.analysen.isEmpty))
                            .disabled(z.freigaben.isEmpty || z.laeuft)
                    }
                }

                if !z.analysen.isEmpty {
                    ForEach(z.analysen) { a in AnalyseKarte(analyse: a) }
                }

                Karte(titel: "Ablage", symbol: "tray.full") {
                    Text("Alles wird einsortiert in:").foregroundStyle(Farbe.textLeise)
                    Text(Format.pfad(z.zielPfad)).font(.system(size: 16, weight: .medium)).foregroundStyle(Farbe.text)
                    Text("Mit den Hauptordnern: " + z.struktur.hauptordner.map(\.name).joined(separator: " · "))
                        .foregroundStyle(Farbe.textLeise).font(.system(size: 13))
                }
            }
            .padding(28)
        }
    }

    func schritt<S: View>(_ nr: Int, _ titel: String, _ text: String, _ symbol: String, @ViewBuilder knopf: () -> S) -> some View {
        Karte {
            HStack(spacing: 10) {
                Text("\(nr)").font(.system(size: 20, weight: .bold)).foregroundStyle(Farbe.hintergrund)
                    .frame(width: 34, height: 34).background(Circle().fill(Farbe.akzent))
                Text(titel).font(.system(size: 19, weight: .semibold)).foregroundStyle(Farbe.text)
            }
            Text(text).foregroundStyle(Farbe.textLeise).frame(minHeight: 40, alignment: .topLeading)
            knopf()
        }
    }
}

struct AnalyseKarte: View {
    let analyse: Ordneranalyse
    struct TypName: Identifiable {
        let typ: Dateityp
        let name: String
        let symbol: String
        var id: String { typ.rawValue }
    }

    static let namen: [TypName] = [
        TypName(typ: .dokument, name: "Dokumente", symbol: "doc.text"), TypName(typ: .bild, name: "Bilder", symbol: "photo"),
        TypName(typ: .video, name: "Videos", symbol: "film"), TypName(typ: .musik, name: "Musik", symbol: "music.note"),
        TypName(typ: .installer, name: "Installationsdateien", symbol: "shippingbox"),
        TypName(typ: .archiv, name: "Archive (ZIP …)", symbol: "archivebox"), TypName(typ: .sonstiges, name: "Sonstiges", symbol: "questionmark.folder"),
    ]

    var body: some View {
        Karte(titel: Format.pfad(analyse.pfad), symbol: "folder") {
            HStack(alignment: .firstTextBaseline) {
                Text("\(analyse.gesamtAnzahl) Dateien").font(.system(size: 22, weight: .bold)).foregroundStyle(Farbe.text)
                Text(Format.groesse(analyse.gesamtGroesse)).font(.system(size: 18)).foregroundStyle(Farbe.textLeise)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(Self.namen) { t in
                    if let n = analyse.anzahl[t.typ], n > 0 {
                        Label("\(n) \(t.name) · \(Format.groesse(analyse.groesse[t.typ] ?? 0))", systemImage: t.symbol)
                            .foregroundStyle(Farbe.text)
                    }
                }
            }
            if !analyse.groessteDateien.isEmpty {
                DisclosureGroup("Größte Dateien") {
                    ForEach(analyse.groessteDateien, id: \.url) { d in
                        HStack {
                            Text(d.url.lastPathComponent).lineLimit(1)
                            Spacer()
                            Text(Format.groesse(d.groesse)).foregroundStyle(Farbe.textLeise)
                            Button { NSWorkspace.shared.activateFileViewerSelecting([d.url]) } label: { Image(systemName: "magnifyingglass") }
                                .buttonStyle(.plain).help("Im Finder zeigen")
                        }
                    }
                }
                .foregroundStyle(Farbe.text)
            }
        }
    }
}
