import AufraeumerKern
import SwiftUI

extension Ordner {
    /// Für die Baumansicht: nil = keine Unterordner (kein Aufklapp-Pfeil).
    var kinder: [Ordner]? { unterordner.isEmpty ? nil : unterordner }
}

struct StrukturAnsicht: View {
    @EnvironmentObject var z: AppZustand
    @State private var auswahl: UUID?
    @State private var anlegenFragen = false
    @State private var loeschenFragen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Seitenkopf(titel: "Ordnerstruktur",
                       untertitel: "So wird aufgeräumt. Du kannst alles umbenennen, ergänzen und entfernen. Die Ordner werden erst angelegt, wenn du es bestätigst.")
            HStack(spacing: 12) {
                Button("Ordner auf dem Mac anlegen") { anlegenFragen = true }.buttonStyle(GrosseSchaltflaeche())
                Button("Neuer Hauptordner") { neuerOrdner(in: nil) }.buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                Button("Speicherort ändern …") { z.zielWaehlen() }.buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                Spacer()
            }
            Text("Speicherort: \(Format.pfad(z.zielPfad))").foregroundStyle(Farbe.textLeise)

            HStack(alignment: .top, spacing: 16) {
                List(selection: $auswahl) {
                    OutlineGroup(z.struktur.hauptordner, children: \.kinder) { o in
                        Label(o.name, systemImage: o.nurNachRueckfrage ? "archivebox" : "folder")
                            .font(.system(size: 15))
                            .padding(.vertical, 2)
                            .tag(Optional(o.id))
                    }
                }
                .scrollContentBackground(.hidden)
                .background(RoundedRectangle(cornerRadius: 16).fill(Farbe.flaeche))
                .frame(minWidth: 360)

                Group {
                    if let id = auswahl, let o = z.struktur.ordner(id: id) {
                        OrdnerEditor(ordner: o, aendern: { neu in
                            z.struktur.aendere(id: id) { $0 = neu }
                            z.speichern()
                        }, unterordner: { neuerOrdner(in: id) }, entfernen: { loeschenFragen = true })
                    } else {
                        Karte { Text("Wähle links einen Ordner, um ihn zu bearbeiten.").foregroundStyle(Farbe.textLeise) }
                    }
                }
                .frame(width: 380)
            }
        }
        .padding(28)
        .confirmationDialog("Ordnerstruktur jetzt anlegen?", isPresented: $anlegenFragen) {
            Button("Anlegen") { z.ordnerAnlegen() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Es werden nur fehlende, leere Ordner in \(Format.pfad(z.zielPfad)) angelegt. Das lässt sich im Protokoll rückgängig machen.")
        }
        .confirmationDialog("Ordner aus der Struktur entfernen?", isPresented: $loeschenFragen) {
            Button("Aus der Struktur entfernen", role: .destructive) {
                if let id = auswahl { z.struktur.entferne(id: id); z.speichern(); auswahl = nil }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Der Ordner wird nur aus der Planung entfernt. Auf dem Mac wird nichts gelöscht.")
        }
    }

    func neuerOrdner(in eltern: UUID?) {
        let neu = Ordner(name: "Neuer Ordner")
        z.struktur.fuegeUnterordnerHinzu(neu, in: eltern)
        z.speichern()
        auswahl = neu.id
    }
}

struct OrdnerEditor: View {
    let ordner: Ordner
    let aendern: (Ordner) -> Void
    let unterordner: () -> Void
    let entfernen: () -> Void
    @State private var name = ""
    @State private var woerter = ""

    var body: some View {
        Karte(titel: "Ordner bearbeiten", symbol: "pencil") {
            Text("Name").foregroundStyle(Farbe.textLeise)
            TextField("Name", text: $name, onCommit: uebernehmen).textFieldStyle(.roundedBorder).font(.system(size: 15))
            Text("Erkennungswörter (mit Komma trennen)").foregroundStyle(Farbe.textLeise)
            TextField("z. B. Steuernummer der Firma, Lieferantenname", text: $woerter, axis: .vertical)
                .lineLimit(3...6).textFieldStyle(.roundedBorder)
            Text("Kommt eines dieser Wörter im Dokument, Dateinamen oder Ordner vor, wird die Datei hier vorgeschlagen.")
                .font(.system(size: 12)).foregroundStyle(Farbe.textLeise)
            Toggle("Jahresordner anlegen (…/2026)", isOn: Binding(get: { ordner.jahresordner }, set: { var o = ordner; o.jahresordner = $0; aendern(o) }))
                .toggleStyle(.checkbox).foregroundStyle(Farbe.text)
            if !ordner.arten.isEmpty {
                Text("Zuständig für: " + ordner.arten.map(\.bezeichnung).joined(separator: ", "))
                    .font(.system(size: 12)).foregroundStyle(Farbe.textLeise)
            }
            HStack {
                Button("Übernehmen", action: uebernehmen).buttonStyle(GrosseSchaltflaeche())
            }
            HStack {
                Button("Unterordner hinzufügen", action: unterordner).buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                Button("Entfernen", action: entfernen).buttonStyle(GrosseSchaltflaeche(farbe: Farbe.rot, gefuellt: false))
            }
        }
        .onAppear(perform: laden)
        .onChange(of: ordner.id) { _ in laden() }
    }

    func laden() {
        name = ordner.name
        woerter = ordner.stichwoerter.joined(separator: ", ")
    }

    func uebernehmen() {
        var o = ordner
        let n = name.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/", with: "-")
        if !n.isEmpty { o.name = n }
        o.stichwoerter = woerter.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        aendern(o)
    }
}
