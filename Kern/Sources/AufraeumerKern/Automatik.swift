import Foundation

/// Automatisches Aufräumen, nachdem der Benutzer es einmal eingeschaltet hat:
/// - sichere und wahrscheinliche Zuordnungen werden einsortiert und umbenannt,
/// - unsichere kommen mit ihrem alten Namen nach „Unsortiert“ (es wird nichts erfunden),
/// - Dateien, die es mit gleichem Inhalt schon gibt, und alte Installationsdateien kommen in den Papierkorb.
/// Endgültig gelöscht wird nie: Der Papierkorb wird nicht geleert, und jede Änderung steht im Protokoll
/// und lässt sich rückgängig machen. Geschützte Orte bleiben unangetastet.
public struct Automatik: Sendable {
    public static let unsortiertName = "Unsortiert"

    public struct Ergebnis: Sendable {
        public var laufId: UUID
        public var einsortiert = 0
        public var unsortiert = 0
        public var papierkorb = 0
        public var papierkorbGroesse: Int64 = 0
        public var fehler: [(datei: String, meldung: String)] = []
        public var nichtsZuTun: Bool { einsortiert + unsortiert + papierkorb == 0 && fehler.isEmpty }

        public var zusammenfassung: String {
            if nichtsZuTun { return "Alles ist aufgeräumt – es gab nichts zu tun." }
            var teile: [String] = []
            if einsortiert > 0 { teile.append("\(einsortiert) Dateien einsortiert") }
            if unsortiert > 0 { teile.append("\(unsortiert) nach „\(Automatik.unsortiertName)“") }
            if papierkorb > 0 { teile.append("\(papierkorb) doppelte oder alte Dateien in den Papierkorb") }
            if !fehler.isEmpty { teile.append("\(fehler.count) Dateien ließen sich nicht verschieben") }
            return teile.joined(separator: ", ") + "."
        }
    }

    public let ausfuehrung: Ausfuehrung
    public let zielBasis: URL

    public init(ausfuehrung: Ausfuehrung, zielBasis: URL) {
        self.ausfuehrung = ausfuehrung
        self.zielBasis = zielBasis
    }

    static func siehtNachKopieAus(_ url: URL) -> Bool {
        let n = url.deletingPathExtension().lastPathComponent.lowercased()
        return n.contains("kopie") || n.contains("copy") || n.range(of: #"[ _-]\(?\d\)?$"#, options: .regularExpression) != nil
    }

    public var unsortiertOrdner: URL { zielBasis.appendingPathComponent(Self.unsortiertName, isDirectory: true) }

    /// Räumt alle Einträge des Plans auf und legt zusätzlich die angegebenen Dateien (z. B. alte Installer) in den Papierkorb.
    public func fuehreAus(_ eintraege: [PlanEintrag], papierkorb extra: [URL] = [],
                          fortschritt: (Int, Int) -> Void = { _, _ in }) -> Ergebnis {
        var erg = Ergebnis(laufId: UUID())
        let fm = FileManager.default
        /// in diesem Lauf abgelegte Dateien, nach Größe – um gleiche Dateien zu erkennen
        var abgelegt: [Int64: [URL]] = [:]
        let gesamt = eintraege.count + extra.count
        var i = 0

        func wegwerfen(_ url: URL, groesse: Int64) {
            do {
                _ = try ausfuehrung.inPapierkorb(url, laufId: erg.laufId)
                erg.papierkorb += 1
                erg.papierkorbGroesse += groesse
            } catch {
                erg.fehler.append((url.path, error.localizedDescription))
            }
        }

        // Originale zuerst: bei doppelten Dateien landet die „Kopie“ im Papierkorb, nicht das Original
        let reihenfolge = eintraege.enumerated().sorted { a, b in
            let ka = Self.siehtNachKopieAus(a.element.quelle), kb = Self.siehtNachKopieAus(b.element.quelle)
            return ka == kb ? a.offset < b.offset : !ka
        }.map(\.element)
        for e in reihenfolge {
            i += 1
            fortschritt(i, gesamt)
            guard fm.fileExists(atPath: e.quelle.path) else { continue }
            // gleicher Inhalt liegt schon am Ziel oder wurde gerade abgelegt → doppelt
            if e.duplikatVon != nil
                || (abgelegt[e.groesse] ?? []).contains(where: { fm.contentsEqual(atPath: $0.path, andPath: e.quelle.path) }) {
                wegwerfen(e.quelle, groesse: e.groesse)
                continue
            }
            let unsicher = e.vorschlag.sicherheit == .niedrig
            let ordner = unsicher ? unsortiertOrdner : e.zielOrdner
            let wunsch = unsicher ? e.quelle.lastPathComponent : e.zielName
            if ordner.standardizedFileURL == e.quelle.deletingLastPathComponent().standardizedFileURL,
               wunsch == e.quelle.lastPathComponent { continue } // liegt schon richtig
            // Liegt am Ziel schon eine Datei gleichen Namens mit gleichem Inhalt → doppelt
            let direkt = ordner.appendingPathComponent(wunsch)
            if fm.fileExists(atPath: direkt.path), fm.contentsEqual(atPath: direkt.path, andPath: e.quelle.path) {
                wegwerfen(e.quelle, groesse: e.groesse)
                continue
            }
            let name = Dateiname.freierName(wunsch) { fm.fileExists(atPath: ordner.appendingPathComponent($0).path) }
            let ziel = ordner.appendingPathComponent(name)
            do {
                try ausfuehrung.verschiebe(von: e.quelle, nach: ziel, laufId: erg.laufId)
                abgelegt[e.groesse, default: []].append(ziel)
                if unsicher { erg.unsortiert += 1 } else { erg.einsortiert += 1 }
            } catch {
                erg.fehler.append((e.quelle.path, error.localizedDescription))
            }
        }
        for u in extra {
            i += 1
            fortschritt(i, gesamt)
            guard fm.fileExists(atPath: u.path) else { continue }
            let g = Int64((try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            wegwerfen(u, groesse: g)
        }
        return erg
    }
}
