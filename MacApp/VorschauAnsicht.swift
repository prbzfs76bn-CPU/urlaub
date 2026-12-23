import AufraeumerKern
import Quartz
import SwiftUI

enum VorschauFilter: String, CaseIterable, Identifiable {
    case alle = "Alle", sicher = "Sicher", pruefen = "Bitte prüfen", duplikate = "Doppelt"
    var id: String { rawValue }
}

struct VorschauAnsicht: View {
    @EnvironmentObject var z: AppZustand
    @State private var filter: VorschauFilter = .alle
    @State private var markiert: Set<UUID> = []
    @State private var bestaetigen = false

    var gefiltert: [PlanEintrag] {
        switch filter {
        case .alle: z.eintraege
        case .sicher: z.eintraege.filter { $0.vorschlag.sicherheit == .hoch && $0.duplikatVon == nil }
        case .pruefen: z.eintraege.filter(\.brauchtRueckfrage)
        case .duplikate: z.eintraege.filter { $0.duplikatVon != nil }
        }
    }

    var anzahlAuswahl: Int { z.eintraege.filter { $0.ausgewaehlt && $0.duplikatVon == nil }.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Seitenkopf(titel: "Vorschau & Freigabe",
                       untertitel: "Nur angehakte Dateien werden einsortiert. Unsichere Vorschläge sind nicht angehakt – bitte prüfen. „Alle auswählen“ hakt alle gerade gezeigten Dateien an. Gelöscht wird nichts.")

            if z.eintraege.isEmpty {
                Karte {
                    Text("Noch keine Vorschläge. Gib Ordner frei und klicke auf „Vorschläge erstellen“.").foregroundStyle(Farbe.textLeise)
                    Button("Vorschläge erstellen") { z.vorschauErstellen() }
                        .buttonStyle(GrosseSchaltflaeche()).disabled(z.freigaben.isEmpty || z.laeuft)
                }
                Spacer()
            } else {
                HStack(spacing: 12) {
                    Picker("", selection: $filter) {
                        ForEach(VorschauFilter.allCases) { f in Text("\(f.rawValue) (\(anzahl(f)))").tag(f) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 520)
                    Spacer()
                }
                HStack(spacing: 12) {
                    AlleKeineKnoepfe(alle: { setze(gefiltert, true) }, keine: { setze(gefiltert, false) })
                    Button { alleSicheren(true) } label: { Label("Nur sichere", systemImage: "checkmark.shield") }
                        .buttonStyle(GrosseSchaltflaeche(farbe: Farbe.gruen, gefuellt: false))
                    Spacer()
                }

                HSplitView {
                    Table(gefiltert, selection: $markiert) {
                        TableColumn("") { e in
                            Toggle("", isOn: z.binding(ausgewaehlt: e.id)).toggleStyle(.checkbox).labelsHidden()
                                .disabled(e.duplikatVon != nil)
                        }
                        .width(28)
                        TableColumn("Datei") { e in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.quelle.lastPathComponent).lineLimit(1)
                                Text(Format.pfad(e.quelle.deletingLastPathComponent().path)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        TableColumn("Neuer Name") { e in Text(e.duplikatVon != nil ? "– bleibt liegen (schon vorhanden) –" : e.zielName).lineLimit(1) }
                        TableColumn("Zielordner") { e in Text(z.relativerZiel(e)).lineLimit(2) }
                        TableColumn("Grund") { e in Text(e.vorschlag.gruende.first ?? "").lineLimit(2).foregroundStyle(.secondary) }
                        TableColumn("Sicherheit") { e in SicherheitsMarke(sicherheit: e.vorschlag.sicherheit) }.width(min: 120, ideal: 150)
                    }
                    .frame(minWidth: 620)

                    Detail(eintrag: z.eintraege.first { markiert.count == 1 && $0.id == markiert.first })
                        .frame(minWidth: 320, idealWidth: 380, maxWidth: 480)
                }

                HStack {
                    Text("\(anzahlAuswahl) von \(z.eintraege.count) Dateien angehakt").foregroundStyle(Farbe.text)
                    Spacer()
                    Button("Neu prüfen") { z.vorschauErstellen() }.buttonStyle(GrosseSchaltflaeche(gefuellt: false)).disabled(z.laeuft)
                    Button("\(anzahlAuswahl) Dateien jetzt einsortieren") { bestaetigen = true }
                        .buttonStyle(GrosseSchaltflaeche(farbe: Farbe.gruen))
                        .disabled(anzahlAuswahl == 0 || z.laeuft)
                }
            }
        }
        .padding(24)
        .confirmationDialog("\(anzahlAuswahl) Dateien einsortieren?", isPresented: $bestaetigen) {
            Button("Ja, einsortieren") { z.ausfuehren() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Die Dateien werden verschoben und umbenannt, nichts wird gelöscht. Jede Änderung steht im Protokoll und lässt sich rückgängig machen.")
        }
    }

    func anzahl(_ f: VorschauFilter) -> Int {
        switch f {
        case .alle: z.eintraege.count
        case .sicher: z.eintraege.filter { $0.vorschlag.sicherheit == .hoch && $0.duplikatVon == nil }.count
        case .pruefen: z.eintraege.filter(\.brauchtRueckfrage).count
        case .duplikate: z.eintraege.filter { $0.duplikatVon != nil }.count
        }
    }

    /// Nur die sicheren Vorschläge anhaken, alle anderen abwählen.
    func alleSicheren(_ an: Bool) {
        for i in z.eintraege.indices where z.eintraege[i].duplikatVon == nil {
            z.eintraege[i].ausgewaehlt = an && z.eintraege[i].vorschlag.sicherheit == .hoch
        }
    }

    /// Hakt alle gerade gezeigten Dateien an oder ab (bereits vorhandene Doppelte bleiben immer liegen).
    func setze(_ liste: [PlanEintrag], _ an: Bool) {
        let ids = Set(liste.map(\.id))
        for i in z.eintraege.indices where ids.contains(z.eintraege[i].id) && z.eintraege[i].duplikatVon == nil {
            z.eintraege[i].ausgewaehlt = an
        }
    }
}

/// Rechte Seite: Dokumentvorschau, alle Gründe, Name und Ziel ändern.
struct Detail: View {
    @EnvironmentObject var z: AppZustand
    let eintrag: PlanEintrag?
    @State private var name = ""

    var body: some View {
        if let e = eintrag {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    DateiVorschau(url: e.quelle).frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 12))
                    HStack {
                        SicherheitsMarke(sicherheit: e.vorschlag.sicherheit)
                        Spacer()
                        Button("Im Finder zeigen") { NSWorkspace.shared.activateFileViewerSelecting([e.quelle]) }
                    }
                    Text("Warum dieser Vorschlag?").font(.headline).foregroundStyle(Farbe.text)
                    ForEach(e.vorschlag.gruende, id: \.self) { g in
                        Label(g, systemImage: "checkmark.seal").foregroundStyle(Farbe.textLeise).font(.system(size: 13))
                    }
                    Divider()
                    Text("Neuer Name").font(.headline).foregroundStyle(Farbe.text)
                    TextField("Dateiname", text: $name, onCommit: { z.aendereName(e.id, name) })
                        .textFieldStyle(.roundedBorder)
                    Text("Zielordner").font(.headline).foregroundStyle(Farbe.text)
                    Menu(z.relativerZiel(e)) {
                        ForEach(z.struktur.allePfade, id: \.id) { p in
                            Button(p.pfad.joined(separator: " › ")) { z.aendereZiel(e.id, ordnerId: p.id) }
                        }
                    }
                    if let d = e.duplikatVon {
                        Text("Diese Datei liegt mit gleichem Inhalt schon hier: \(Format.pfad(d.path)). Sie wird nicht verschoben.")
                            .foregroundStyle(Farbe.gelb)
                    }
                }
                .padding(16)
            }
            .background(Farbe.flaeche)
            .onAppear { name = e.zielName }
            .onChange(of: e.id) { _ in name = e.zielName }
        } else {
            VStack {
                Spacer()
                Text("Eine Zeile anklicken, um das Dokument zu sehen und den Vorschlag zu ändern.")
                    .multilineTextAlignment(.center).foregroundStyle(Farbe.textLeise).padding()
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .background(Farbe.flaeche)
        }
    }
}

/// Dokumentvorschau mit QuickLook (zeigt PDFs, Bilder, Word, Excel …).
struct DateiVorschau: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let v = QLPreviewView(frame: .zero, style: .compact)!
        v.autostarts = true
        v.previewItem = url as NSURL
        return v
    }

    func updateNSView(_ v: QLPreviewView, context: Context) {
        if (v.previewItem as? NSURL) as URL? != url { v.previewItem = url as NSURL }
    }
}
