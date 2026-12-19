import AufraeumerKern
import SwiftUI

struct ProtokollAnsicht: View {
    @EnvironmentObject var z: AppZustand
    @State private var laufRueckgaengig: Lauf?

    var body: some View {
        let laeufe = z.protokollStand >= 0 ? z.protokoll.laeufe : []
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Seitenkopf(titel: "Protokoll",
                           untertitel: "Jede Verschiebung und Umbenennung steht hier. Einzelne Dateien oder ganze Durchgänge lassen sich zurücklegen.")
                if laeufe.isEmpty {
                    Karte { Text("Noch keine Änderungen.").foregroundStyle(Farbe.textLeise) }
                }
                ForEach(laeufe) { lauf in
                    Karte(titel: Format.datumZeit.string(from: lauf.zeit), symbol: "clock") {
                        HStack {
                            Text("\(lauf.bewegungen.count) Änderungen, davon \(lauf.offen) aktiv").foregroundStyle(Farbe.text)
                            Spacer()
                            if lauf.offen > 0 {
                                Button("Ganzen Durchgang rückgängig") { laufRueckgaengig = lauf }
                                    .buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                            }
                        }
                        DisclosureGroup("Einzelne Dateien anzeigen") {
                            ForEach(lauf.bewegungen) { b in BewegungZeile(b: b) }
                        }
                        .foregroundStyle(Farbe.text)
                    }
                }
            }
            .padding(28)
        }
        .confirmationDialog("Durchgang rückgängig machen?", isPresented: Binding(get: { laufRueckgaengig != nil }, set: { if !$0 { laufRueckgaengig = nil } })) {
            Button("Rückgängig machen") { if let l = laufRueckgaengig { z.rueckgaengig(lauf: l.id) } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Alle Dateien dieses Durchgangs werden an ihren alten Ort mit altem Namen zurückgelegt.")
        }
    }
}

struct BewegungZeile: View {
    @EnvironmentObject var z: AppZustand
    let b: Bewegung

    var body: some View {
        HStack(alignment: .top) {
            Image(systemName: symbol).foregroundStyle(b.rueckgaengig ? Farbe.textLeise : Farbe.akzent)
            VStack(alignment: .leading, spacing: 2) {
                if b.art == .ordnerAngelegt {
                    Text("Ordner angelegt: \(Format.pfad(b.nach))")
                } else {
                    Text(Format.pfad(b.von)).lineLimit(1)
                    Text("→ " + Format.pfad(b.nach)).lineLimit(1).foregroundStyle(Farbe.textLeise)
                }
            }
            .strikethrough(b.rueckgaengig)
            .font(.system(size: 13))
            Spacer()
            if b.rueckgaengig {
                Text("zurückgelegt").font(.caption).foregroundStyle(Farbe.textLeise)
            } else {
                Button("Zurücklegen") { z.rueckgaengig(b) }
            }
        }
        .padding(.vertical, 3)
    }

    var symbol: String {
        switch b.art {
        case .verschoben: "arrow.right.doc.on.clipboard"
        case .papierkorb: "trash"
        case .ordnerAngelegt: "folder.badge.plus"
        }
    }
}
