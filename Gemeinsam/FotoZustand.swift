import AufraeumerKern
import Foundation
import Photos

/// Fotoprüfung. Von Hand: Alben nach Bestätigung. Automatisch (wenn eingeschaltet): doppelte und
/// Serienbilder löschen (über Apples Rückfrage, 30 Tage wiederherstellbar) und Alben anlegen.
@MainActor
final class FotoZustand: ObservableObject {
    enum Zeitraum: String, CaseIterable, Identifiable {
        case monate3 = "Letzte 3 Monate", jahr = "Letztes Jahr", alles = "Alle Fotos"
        var id: String { rawValue }
        var seit: Date? {
            switch self {
            case .monate3: Calendar.current.date(byAdding: .month, value: -3, to: Date())
            case .jahr: Calendar.current.date(byAdding: .year, value: -1, to: Date())
            case .alles: nil
            }
        }
    }

    @Published var zeitraum: Zeitraum = .alles

    /// Was beim automatischen Aufräumen passiert (einmal eingestellt, gilt immer).
    struct Regeln: Codable, Equatable {
        var doppelteLoeschen = true
        var serienbilderLoeschen = true
        var unscharfeLoeschen = false
        var bildschirmfotosLoeschen = false
        var albenAnlegen = true
    }
    @Published var regeln: Regeln {
        didSet { if let d = try? JSONEncoder().encode(regeln) { UserDefaults.standard.set(d, forKey: "fotoRegeln") } }
    }
    @Published var erlaubt: Bool?
    @Published var laeuft = false
    @Published var fortschritt: Double = 0
    @Published var status = ""
    @Published var gruppen: [Fotogruppe] = []
    @Published var anzahlFotos = 0
    @Published var anzahlVideos = 0
    /// Ausgewählte Fotos je Gruppe
    @Published var auswahl: [String: Set<String>] = [:]
    @Published var erledigt: Set<String> = []
    private let abbruch = Abbruchschalter()

    static let pruefAlbum = "Aufräumer – bitte prüfen"
    static let macAlbum = "Für den Mac"

    init() {
        if let d = UserDefaults.standard.data(forKey: "fotoRegeln"), let r = try? JSONDecoder().decode(Regeln.self, from: d) {
            regeln = r
        } else {
            regeln = Regeln()
        }
    }

    func gruppen(_ art: Fotogruppe.Art) -> [Fotogruppe] { gruppen.filter { $0.art == art && !erledigt.contains($0.id) } }

    func abbrechen() { abbruch.setze(true) }

    func analysieren() { Task { await analysiereJetzt() } }

    /// Alles in einem Schritt: alle Fotos ansehen, dann nach den Regeln löschen und Alben anlegen.
    func automatischAufraeumen() async -> String {
        guard !laeuft else { return "Die Fotos werden gerade schon geprüft." }
        zeitraum = .alles
        await analysiereJetzt()
        guard erlaubt == true else { return status }
        let r = regeln
        var weg: [String] = []
        var gesehen = Set<String>()
        var arten: [Fotogruppe.Art] = []
        if r.doppelteLoeschen { arten.append(.doppelt) }
        if r.serienbilderLoeschen { arten.append(.aehnlich) }
        if r.unscharfeLoeschen { arten.append(.unscharf) }
        if r.bildschirmfotosLoeschen { arten.append(.screenshots) }
        let zuLoeschen = gruppen.filter { arten.contains($0.art) && !erledigt.contains($0.id) }
        for g in zuLoeschen {
            for id in g.fotos where id != g.bestes && gesehen.insert(id).inserted { weg.append(id) }
        }
        var teile: [String] = []
        if !weg.isEmpty {
            status = "\(weg.count) Fotos werden gelöscht – bitte Apples Rückfrage bestätigen …"
            do {
                try await FotoLeser.loeschen(ids: weg)
                for g in zuLoeschen { erledigt.insert(g.id) }
                teile.append("\(weg.count) doppelte oder überflüssige Fotos gelöscht (30 Tage unter „Zuletzt gelöscht“ wiederherstellbar)")
            } catch {
                teile.append("Löschen nicht ausgeführt: \(error.localizedDescription)")
            }
        }
        if r.albenAnlegen {
            var n = 0
            for g in gruppen where g.art == .ereignis && !erledigt.contains(g.id) {
                let ids = g.fotos.filter { !gesehen.contains($0) }
                guard !ids.isEmpty else { continue }
                if (try? await FotoLeser.album(g.titel, ids: ids)) != nil { erledigt.insert(g.id); n += 1 }
            }
            if n > 0 { teile.append("\(n) Alben angelegt") }
        }
        let text = teile.isEmpty ? "Fotos sind aufgeräumt – es gab nichts zu tun." : teile.joined(separator: ", ") + "."
        status = text
        return text
    }

    func analysiereJetzt() async {
        guard !laeuft else { return }
        laeuft = true
        fortschritt = 0
        status = "Zugriff auf Fotos wird erfragt …"
        abbruch.setze(false)
        let seit = zeitraum.seit
        let schalter = abbruch
        let ok = await FotoLeser.erlaubnis()
        erlaubt = ok
        guard ok else {
            laeuft = false
            status = "Kein Zugriff auf Fotos. Bitte in den Systemeinstellungen unter Datenschutz › Fotos erlauben."
            return
        }
        status = "Fotos werden angesehen … (es wird nichts verändert)"
        let ergebnis = await Task.detached(priority: .userInitiated) { [weak self] () -> ([FotoInfo], Bool) in
            let assets = FotoLeser.alleAssets(seit: seit)
            let gesamt = assets.count
            var infos: [FotoInfo] = []
            infos.reserveCapacity(gesamt)
            var abgebrochen = false
            for i in 0..<gesamt {
                if schalter.wert { abgebrochen = true; break }
                let a = assets.object(at: i)
                var info = FotoLeser.info(a)
                if a.mediaType == .image, !info.istScreenshot {
                    autoreleasepool {
                        if let bild = FotoLeser.miniaturSynchron(a, kante: 256) {
                            info.merkmale = FotoLeser.merkmale(bild)
                            info.schaerfe = FotoLeser.schaerfe(bild)
                        }
                    }
                }
                infos.append(info)
                if i % 20 == 0 {
                    let f = Double(i) / Double(max(gesamt, 1))
                    let text = "\(i) von \(gesamt) Fotos angesehen …"
                    Task { @MainActor in self?.fortschritt = f; self?.status = text }
                }
            }
            return (infos, abgebrochen)
        }.value
        let (infos, abgebrochen) = ergebnis
        let gefunden = Fotoanalyse().analysiere(infos)
        gruppen = gefunden
        erledigt = []
        anzahlFotos = infos.filter { !$0.istVideo }.count
        anzahlVideos = infos.filter(\.istVideo).count
        auswahl = Dictionary(uniqueKeysWithValues: gefunden.map { g in
            // Vorauswahl: bei doppelt/ähnlich alle außer dem besten; Alben: alle
            (g.id, Set(g.fotos.filter { $0 != g.bestes }))
        })
        laeuft = false
        fortschritt = 1
        status = (abgebrochen ? "Abgebrochen. " : "") +
            "\(anzahlFotos) Fotos und \(anzahlVideos) Videos angesehen, \(gefunden.count) Vorschläge. Es wurde nichts verändert."
    }

    func istAusgewaehlt(_ g: Fotogruppe, _ id: String) -> Bool { auswahl[g.id]?.contains(id) ?? false }

    /// Alle Fotos einer Gruppe auswählen oder keine.
    func setzeAlle(_ g: Fotogruppe, _ an: Bool) {
        auswahl[g.id] = an ? Set(g.fotos) : []
    }

    func umschalten(_ g: Fotogruppe, _ id: String) {
        var s = auswahl[g.id] ?? []
        if s.contains(id) { s.remove(id) } else { s.insert(id) }
        auswahl[g.id] = s
    }

    /// Legt die ausgewählten Fotos einer Gruppe in ein Album. Gibt eine Meldung zurück.
    func inAlbum(_ g: Fotogruppe, name: String) async -> String {
        let ids = g.fotos.filter { istAusgewaehlt(g, $0) }
        guard !ids.isEmpty else { return "Bitte zuerst Fotos auswählen." }
        do {
            try await FotoLeser.album(name, ids: ids)
            erledigt.insert(g.id)
            return "\(ids.count) Fotos liegen jetzt im Album „\(name)“. Die Fotos selbst wurden nicht verändert."
        } catch {
            return "Das Album konnte nicht angelegt werden: \(error.localizedDescription)"
        }
    }
}
