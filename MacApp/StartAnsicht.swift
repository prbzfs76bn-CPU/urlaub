import AufraeumerKern
import SwiftUI

struct StartAnsicht: View {
    @EnvironmentObject var z: AppZustand
    @EnvironmentObject var f: FotoZustand
    @AppStorage("fotosMitAufraeumen") private var fotosMit = true
    @State private var einschaltenFragen = false
    @State private var startMitMac = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Seitenkopf(titel: "Mein digitaler Aufräumer",
                           untertitel: "Gib einmal frei, welche Ordner aufgeräumt werden dürfen – danach räumt die App selbst auf.")

                automatikKarte

                Text("Selbst prüfen (Schritt für Schritt)").font(.system(size: 15, weight: .semibold)).foregroundStyle(Farbe.textLeise)
                    .padding(.top, 6)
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

    var automatikKarte: some View {
        Karte(titel: "Automatisch aufräumen", symbol: "wand.and.stars") {
            if z.freigaben.isEmpty {
                Text("Zuerst festlegen, welche Ordner aufgeräumt werden dürfen.").foregroundStyle(Farbe.text)
                Button("Ordner freigeben") { z.bereich = .freigaben }.buttonStyle(GrosseSchaltflaeche())
            } else {
                Toggle(isOn: Binding(get: { z.automatik }, set: { an in if an { einschaltenFragen = true } else { z.automatikSetzen(false) } })) {
                    Text(z.automatik ? "Ist eingeschaltet: räumt beim Start und alle \(AppZustand.automatikMinuten) Minuten auf" : "Ist ausgeschaltet")
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(Farbe.text)
                }
                .toggleStyle(.switch)
                .controlSize(.large)
                .accessibilityIdentifier("automatik-schalter")
                Text("In \(z.freigaben.count) freigegebenen Ordnern wird alles einsortiert und richtig benannt. Unklare Dateien kommen mit ihrem alten Namen in „\(Automatik.unsortiertName)“. Doppelte Dateien und alte Installationsdateien kommen in den Papierkorb. Der Papierkorb wird nie geleert – und alles lässt sich unter „Protokoll“ rückgängig machen.")
                    .foregroundStyle(Farbe.textLeise)
                Toggle("Beim Klick auf „Jetzt alles aufräumen“ auch die Fotos aufräumen", isOn: $fotosMit)
                    .foregroundStyle(Farbe.text)
                    .accessibilityIdentifier("fotos-mit")
                Toggle("App beim Start des Macs automatisch öffnen", isOn: Binding(get: { startMitMac }, set: { z.startMitMac($0); startMitMac = z.startetMitMac }))
                    .foregroundStyle(Farbe.text)
                HStack(spacing: 14) {
                    Button {
                        if z.automatik { allesAufraeumen() } else { einschaltenFragen = true }
                    } label: { Label("Jetzt alles aufräumen", systemImage: "sparkles") }
                        .buttonStyle(GrosseSchaltflaeche())
                        .disabled(z.laeuft || f.laeuft)
                        .accessibilityIdentifier("jetzt-aufraeumen")
                    if z.automatikZeit != nil {
                        Button("Rückgängig machen …") { z.bereich = .protokoll }
                            .buttonStyle(GrosseSchaltflaeche(farbe: Farbe.textLeise, gefuellt: false))
                    }
                }
                if let e = z.automatikErgebnis, let t = z.automatikZeit {
                    Text("Zuletzt \(Format.datumZeit.string(from: t)): \(e)")
                        .foregroundStyle(Farbe.gruen)
                        .accessibilityIdentifier("automatik-ergebnis")
                }
                if fotosMit, !f.status.isEmpty, f.laeuft || f.status.contains("Fotos") {
                    Text("Fotos: \(f.status)").foregroundStyle(Farbe.textLeise)
                }
            }
        }
        .onAppear { startMitMac = z.startetMitMac }
        .confirmationDialog("Automatisch aufräumen einschalten?", isPresented: $einschaltenFragen) {
            Button("Ja, automatisch aufräumen") {
                z.automatikSetzen(true)
                if fotosMit { Task { _ = await f.automatischAufraeumen() } }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Die App sortiert ab jetzt selbstständig alles in den freigegebenen Ordnern ein, benennt es um und legt Doppeltes in den Papierkorb – ohne weitere Nachfrage. Systemordner bleiben immer unangetastet. Alles steht im Protokoll und lässt sich rückgängig machen.")
        }
    }

    func allesAufraeumen() {
        z.automatischAufraeumen()
        if fotosMit { Task { _ = await f.automatischAufraeumen() } }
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
