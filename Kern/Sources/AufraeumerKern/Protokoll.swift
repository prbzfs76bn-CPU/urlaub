import Foundation

/// Eine protokollierte Änderung. Alles, was die App tut, steht hier und lässt sich rückgängig machen.
public struct Bewegung: Codable, Identifiable, Hashable, Sendable {
    public enum Art: String, Codable, Sendable {
        case verschoben          // verschoben und/oder umbenannt
        case papierkorb          // nach Bestätigung in den Papierkorb gelegt
        case ordnerAngelegt      // leerer Ordner der Struktur angelegt
    }

    public var id: UUID
    public var laufId: UUID
    public var zeit: Date
    public var art: Art
    public var von: String
    public var nach: String
    public var rueckgaengig: Bool

    public var vonURL: URL { URL(fileURLWithPath: von) }
    public var nachURL: URL { URL(fileURLWithPath: nach) }
}

public struct Lauf: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var zeit: Date
    public var bewegungen: [Bewegung]
    public var offen: Int { bewegungen.filter { !$0.rueckgaengig }.count }
}

public struct Ausfuehrungsergebnis: Sendable {
    public var laufId: UUID
    public var verschoben = 0
    public var fehler: [(datei: String, meldung: String)] = []
}

public enum AufraeumerFehler: LocalizedError {
    case zielExistiert(String)
    case quelleFehlt(String)
    case geschuetzt(String)
    case nichtUnterstuetzt

    public var errorDescription: String? {
        switch self {
        case let .zielExistiert(p): "Am Ziel liegt bereits eine Datei: \(p)"
        case let .quelleFehlt(p): "Datei nicht mehr vorhanden: \(p)"
        case let .geschuetzt(p): "Geschützter Ort, wird nicht verändert: \(p)"
        case .nichtUnterstuetzt: "Auf diesem System nicht möglich"
        }
    }
}

/// Protokoll als Datei mit einer Zeile pro Ereignis (wird nur ergänzt, nie überschrieben → absturzsicher).
public final class Protokoll: @unchecked Sendable {
    public let datei: URL
    public private(set) var bewegungen: [Bewegung] = []
    private let lock = NSLock()

    struct Markierung: Codable { var rueckgaengigId: UUID }

    public init(datei: URL) {
        self.datei = datei
        laden()
    }

    func laden() {
        guard let text = try? String(contentsOf: datei, encoding: .utf8) else { return }
        let dec = Self.decoder
        var liste: [Bewegung] = []
        var index: [UUID: Int] = [:]
        for zeile in text.split(separator: "\n") {
            let d = Data(zeile.utf8)
            if let b = try? dec.decode(Bewegung.self, from: d) {
                index[b.id] = liste.count
                liste.append(b)
            } else if let m = try? dec.decode(Markierung.self, from: d), let i = index[m.rueckgaengigId] {
                liste[i].rueckgaengig = true
            }
        }
        bewegungen = liste
    }

    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return e }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    private func anhaengen<T: Encodable>(_ wert: T) throws {
        var data = try Self.encoder.encode(wert)
        data.append(0x0A)
        let fm = FileManager.default
        try fm.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !fm.fileExists(atPath: datei.path) { fm.createFile(atPath: datei.path, contents: nil) }
        let h = try FileHandle(forWritingTo: datei)
        defer { try? h.close() }
        try h.seekToEnd()
        try h.write(contentsOf: data)
    }

    public func notiere(_ b: Bewegung) throws {
        lock.lock(); defer { lock.unlock() }
        try anhaengen(b)
        bewegungen.append(b)
    }

    func markiereRueckgaengig(_ id: UUID) throws {
        lock.lock(); defer { lock.unlock() }
        try anhaengen(Markierung(rueckgaengigId: id))
        if let i = bewegungen.firstIndex(where: { $0.id == id }) { bewegungen[i].rueckgaengig = true }
    }

    /// Läufe, neueste zuerst.
    public var laeufe: [Lauf] {
        Dictionary(grouping: bewegungen, by: \.laufId)
            .map { Lauf(id: $0.key, zeit: $0.value.map(\.zeit).min() ?? Date(), bewegungen: $0.value) }
            .sorted { $0.zeit > $1.zeit }
    }
}

/// Führt bestätigte Änderungen aus und macht sie rückgängig.
public struct Ausfuehrung: Sendable {
    public let protokoll: Protokoll
    public var gesperrteWurzeln: [String]
    public var home: URL
    /// Nur für Tests (und Systeme ohne Papierkorb): statt in den Papierkorb hierhin verschieben.
    public var ersatzPapierkorb: URL?

    public init(protokoll: Protokoll, gesperrteWurzeln: [String] = Schutz.gesperrteWurzeln, home: URL = Geraet.home,
                ersatzPapierkorb: URL? = nil) {
        self.protokoll = protokoll
        self.gesperrteWurzeln = gesperrteWurzeln
        self.home = home
        self.ersatzPapierkorb = ersatzPapierkorb
    }

    /// Verschiebt nur ausgewählte Einträge ohne Duplikat. Es wird nichts gelöscht.
    public func fuehreAus(_ eintraege: [PlanEintrag], fortschritt: (Int, Int) -> Void = { _, _ in }) -> Ausfuehrungsergebnis {
        var erg = Ausfuehrungsergebnis(laufId: UUID())
        let auswahl = eintraege.filter { $0.ausgewaehlt && $0.duplikatVon == nil }
        for (i, e) in auswahl.enumerated() {
            fortschritt(i + 1, auswahl.count)
            do {
                try verschiebe(von: e.quelle, nach: e.ziel, laufId: erg.laufId)
                erg.verschoben += 1
            } catch {
                erg.fehler.append((e.quelle.path, error.localizedDescription))
            }
        }
        return erg
    }

    func pruefe(_ url: URL) throws {
        if Schutz.istGeschuetzt(url, home: home, wurzeln: gesperrteWurzeln) { throw AufraeumerFehler.geschuetzt(url.path) }
    }

    func verschiebe(von: URL, nach: URL, laufId: UUID, art: Bewegung.Art = .verschoben) throws {
        let fm = FileManager.default
        try pruefe(von)
        try pruefe(nach)
        guard fm.fileExists(atPath: von.path) else { throw AufraeumerFehler.quelleFehlt(von.path) }
        guard !fm.fileExists(atPath: nach.path) else { throw AufraeumerFehler.zielExistiert(nach.path) }
        try fm.createDirectory(at: nach.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.moveItem(at: von, to: nach)
        try protokoll.notiere(Bewegung(id: UUID(), laufId: laufId, zeit: Date(), art: art, von: von.path, nach: nach.path, rueckgaengig: false))
    }

    /// Legt die Ordner der Struktur an (nur fehlende, nur nach Bestätigung).
    public func legeOrdnerAn(_ struktur: Ordnerstruktur, in basis: URL) throws -> Int {
        let laufId = UUID()
        var n = 0
        let fm = FileManager.default
        for (_, pfad) in struktur.allePfade {
            let url = pfad.reduce(basis) { $0.appendingPathComponent($1, isDirectory: true) }
            if fm.fileExists(atPath: url.path) { continue }
            try pruefe(url)
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
            try protokoll.notiere(Bewegung(id: UUID(), laufId: laufId, zeit: Date(), art: .ordnerAngelegt, von: "", nach: url.path, rueckgaengig: false))
            n += 1
        }
        return n
    }

    /// Legt eine Datei/App in den Papierkorb (nur macOS). Im Finder ist „Zurücklegen“ möglich.
    public func inPapierkorb(_ url: URL, laufId: UUID = UUID()) throws -> URL {
        if let ersatz = ersatzPapierkorb {
            try pruefeFuerPapierkorb(url)
            let fm = FileManager.default
            try fm.createDirectory(at: ersatz, withIntermediateDirectories: true)
            let name = Dateiname.freierName(url.lastPathComponent) { fm.fileExists(atPath: ersatz.appendingPathComponent($0).path) }
            let nach = ersatz.appendingPathComponent(name)
            try fm.moveItem(at: url, to: nach)
            try protokoll.notiere(Bewegung(id: UUID(), laufId: laufId, zeit: Date(), art: .papierkorb, von: url.path, nach: nach.path, rueckgaengig: false))
            return nach
        }
        #if os(macOS)
        try pruefeFuerPapierkorb(url)
        var ergebnis: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &ergebnis)
        let nach = (ergebnis as URL?) ?? url
        try protokoll.notiere(Bewegung(id: UUID(), laufId: laufId, zeit: Date(), art: .papierkorb, von: url.path, nach: nach.path, rueckgaengig: false))
        return nach
        #else
        throw AufraeumerFehler.nichtUnterstuetzt
        #endif
    }

    /// Was darf (nach Bestätigung) in den Papierkorb?
    /// - Programme direkt in /Applications oder ~/Applications, aber nie Apple-Programme
    /// - Programmreste direkt in den bekannten Orten von ~/Library (siehe `Programme.reste`)
    /// - sonst nur, was auch verschoben werden dürfte
    func pruefeFuerPapierkorb(_ url: URL) throws {
        let u = url.standardizedFileURL
        let eltern = u.deletingLastPathComponent().path
        if u.pathExtension == "app", eltern == "/Applications" || eltern == home.appendingPathComponent("Applications").standardizedFileURL.path {
            if Ausfuehrung.istAppleProgramm(u) { throw AufraeumerFehler.geschuetzt(u.path) }
            return
        }
        if Programme.istErlaubterRest(u, home: home) { return }
        try pruefe(u)
    }

    static func istAppleProgramm(_ app: URL) -> Bool {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        guard let d = try? Data(contentsOf: plist),
              let dict = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any],
              let id = dict["CFBundleIdentifier"] as? String else { return false }
        return id.hasPrefix("com.apple.")
    }

    public func rueckgaengig(_ b: Bewegung) throws {
        guard !b.rueckgaengig else { return }
        let fm = FileManager.default
        switch b.art {
        case .verschoben, .papierkorb:
            guard fm.fileExists(atPath: b.nach) else { throw AufraeumerFehler.quelleFehlt(b.nach) }
            guard !fm.fileExists(atPath: b.von) else { throw AufraeumerFehler.zielExistiert(b.von) }
            try fm.createDirectory(at: b.vonURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: b.nachURL, to: b.vonURL)
        case .ordnerAngelegt:
            // nur entfernen, wenn noch leer
            let inhalt = (try? fm.contentsOfDirectory(atPath: b.nach)) ?? []
            if inhalt.filter({ !$0.hasPrefix(".") }).isEmpty { try? fm.removeItem(atPath: b.nach) }
        }
        try protokoll.markiereRueckgaengig(b.id)
    }

    /// Macht einen ganzen Lauf rückgängig (in umgekehrter Reihenfolge).
    public func rueckgaengig(lauf laufId: UUID) -> (ok: Int, fehler: Int) {
        var ok = 0, fehler = 0
        for b in protokoll.bewegungen.filter({ $0.laufId == laufId && !$0.rueckgaengig }).reversed() {
            do { try rueckgaengig(b); ok += 1 } catch { fehler += 1 }
        }
        return (ok, fehler)
    }
}
