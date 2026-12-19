import Foundation

/// Phase 6: Speicher und Programme. Hier wird nur gemessen und empfohlen – verändert wird nichts.
public enum Speicher {
    /// Belegter Platz eines Ordners (rekursiv). Pakete und versteckte Dateien zählen mit.
    public static func groesse(von url: URL, abbrechen: () -> Bool = { false }) -> Int64 {
        let schluessel: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey]
        guard let en = FileManager.default.enumerator(at: url, includingPropertiesForKeys: schluessel, options: [], errorHandler: { _, _ in true }) else { return 0 }
        var summe: Int64 = 0
        var n = 0
        for case let u as URL in en {
            n += 1
            if n % 2000 == 0, abbrechen() { break }
            guard let w = try? u.resourceValues(forKeys: Set(schluessel)), w.isRegularFile == true else { continue }
            summe += Int64(w.totalFileAllocatedSize ?? w.fileAllocatedSize ?? w.fileSize ?? 0)
        }
        return summe
    }

    public struct OrdnerGroesse: Identifiable, Hashable, Sendable {
        public var id: String { url.path }
        public var url: URL
        public var groesse: Int64
    }

    /// Unterordner eines Ortes nach Größe sortiert (z. B. was im Benutzerordner am meisten Platz belegt).
    public static func groessteUnterordner(in url: URL, abbrechen: () -> Bool = { false }) -> [OrdnerGroesse] {
        let inhalt = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: [])) ?? []
        return inhalt
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .map { OrdnerGroesse(url: $0, groesse: groesse(von: $0, abbrechen: abbrechen)) }
            .sorted { $0.groesse > $1.groesse }
    }

    /// Große Dateien (Standard: ab 500 MB) in den freigegebenen Ordnern. Geschützte Orte werden übersprungen.
    public static func grosseDateien(in freigaben: [Freigabe], abMB: Int64 = 500, suche: Dateisuche = Dateisuche(maxTiefe: 12)) -> [GefundeneDatei] {
        var out: [GefundeneDatei] = []
        for f in freigaben {
            var mitUnter = f
            mitUnter.mitUnterordnern = true
            suche.durchsuche(mitUnter) { d in if d.groesse >= abMB * 1_000_000 { out.append(d) } }
        }
        return out.sorted { $0.groesse > $1.groesse }
    }

    /// Installationsdateien (.dmg/.pkg), älter als `alterTage`.
    public static func alteInstaller(in ordner: [URL], alterTage: Int = 14, jetzt: Date = Date()) -> [GefundeneDatei] {
        var out: [GefundeneDatei] = []
        for o in ordner {
            let inhalt = (try? FileManager.default.contentsOfDirectory(at: o, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .creationDateKey], options: [.skipsHiddenFiles])) ?? []
            for u in inhalt where Dateityp.von(endung: u.pathExtension) == .installer {
                let w = try? u.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .creationDateKey])
                let datum = w?.contentModificationDate ?? jetzt
                guard jetzt.timeIntervalSince(datum) >= Double(alterTage) * 86_400 else { continue }
                let groesse = Int64(w?.fileSize ?? 0) > 0 ? Int64(w?.fileSize ?? 0) : Speicher.groesse(von: u)
                out.append(GefundeneDatei(url: u, freigabe: o.path, typ: .installer, groesse: groesse, erstellt: w?.creationDate ?? datum, geaendert: datum))
            }
        }
        return out.sorted { $0.groesse > $1.groesse }
    }

    /// Temporäre Dateien (Caches): nur zur Anzeige. Bereinigen macht macOS bei Bedarf selbst.
    public static func caches(home: URL = FileManager.default.homeDirectoryForCurrentUser, abbrechen: () -> Bool = { false }) -> [OrdnerGroesse] {
        groessteUnterordner(in: home.appendingPathComponent("Library/Caches"), abbrechen: abbrechen)
    }
}

/// Ein installiertes Programm.
public struct Programm: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public var url: URL
    public var name: String
    public var bundleId: String?
    public var groesse: Int64
    public var zuletztGenutzt: Date?
    public var hinzugefuegt: Date?

    public init(url: URL, name: String, bundleId: String?, groesse: Int64, zuletztGenutzt: Date?, hinzugefuegt: Date?) {
        self.url = url
        self.name = name
        self.bundleId = bundleId
        self.groesse = groesse
        self.zuletztGenutzt = zuletztGenutzt
        self.hinzugefuegt = hinzugefuegt
    }

    /// Apple-Programme und Programme außerhalb von /Applications bzw. ~/Applications werden nie vorgeschlagen.
    public var istGeschuetzt: Bool {
        if bundleId?.hasPrefix("com.apple.") == true { return true }
        let p = url.path
        return p.hasPrefix("/System/") || !(p.hasPrefix("/Applications/") || p.contains("/Applications/"))
    }

    public func tageUnbenutzt(jetzt: Date = Date()) -> Int? {
        guard let bezug = zuletztGenutzt ?? hinzugefuegt else { return nil }
        return Int(jetzt.timeIntervalSince(bezug) / 86_400)
    }
}

public struct ProgrammEmpfehlung: Identifiable, Hashable, Sendable {
    public var id: String { programm.id }
    public var programm: Programm
    public var grund: String
}

public enum Programme {
    /// Empfiehlt lange ungenutzte Programme zur Prüfung. Entfernt nichts.
    /// Liefert Spotlight für die meisten Programme kein Nutzungsdatum, wird zur Sicherheit nichts empfohlen.
    public static func empfehlungen(
        _ alle: [Programm], unbenutztTage: Int = 365, behalten: [String] = [], laufend: [String] = [], jetzt: Date = Date()
    ) -> (empfehlungen: [ProgrammEmpfehlung], warnung: String?) {
        let behaltenKlein = Set(behalten.map { $0.lowercased() })
        let fremde = alle.filter { !$0.istGeschuetzt }
        let ohneDaten = fremde.filter { $0.zuletztGenutzt == nil }.count
        if fremde.count >= 4, Double(ohneDaten) / Double(fremde.count) > 0.6 {
            return ([], "Spotlight liefert für die meisten Programme kein Nutzungsdatum. Zur Sicherheit wird nichts empfohlen.")
        }
        var out: [ProgrammEmpfehlung] = []
        for p in fremde {
            if behaltenKlein.contains(p.name.lowercased()) || (p.bundleId.map { behaltenKlein.contains($0.lowercased()) } ?? false) { continue }
            if laufend.contains(where: { $0 == p.url.path || $0.hasPrefix(p.url.path + "/") }) { continue }
            guard let tage = p.tageUnbenutzt(jetzt: jetzt), tage >= unbenutztTage else { continue }
            let grund = p.zuletztGenutzt != nil
                ? "Seit \(tage) Tagen nicht geöffnet"
                : "Seit der Installation vor \(tage) Tagen nie geöffnet"
            out.append(ProgrammEmpfehlung(programm: p, grund: grund))
        }
        return (out.sorted { $0.programm.groesse > $1.programm.groesse }, nil)
    }

    /// Orte in ~/Library, an denen Programme Einstellungen und Zwischenspeicher ablegen.
    static let restOrte = [
        "Library/Application Support", "Library/Caches", "Library/Preferences", "Library/Containers",
        "Library/Saved Application State", "Library/Logs", "Library/HTTPStorages", "Library/WebKit",
    ]

    /// Deinstallation vorbereiten: das Programm und seine Reste, die tatsächlich vorhanden sind.
    /// Gesucht wird nur nach dem exakten Bundle-Namen (z. B. com.firma.app) oder dem exakten Programmnamen.
    public static func reste(von p: Programm, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        let fm = FileManager.default
        var namen: [String] = []
        if let b = p.bundleId, !b.isEmpty {
            namen += [b, "\(b).plist", "\(b).savedState", "\(b).binarycookies"]
        }
        if p.name.count >= 3 { namen.append(p.name) }
        var out: [URL] = []
        for ort in restOrte {
            let basis = home.appendingPathComponent(ort)
            for n in namen {
                let u = basis.appendingPathComponent(n)
                if fm.fileExists(atPath: u.path), !out.contains(u) { out.append(u) }
            }
        }
        return out
    }

    /// Darf dieser Pfad als Programmrest in den Papierkorb? Nur direkte Einträge der bekannten Rest-Orte.
    public static func istErlaubterRest(_ url: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let eltern = url.deletingLastPathComponent().standardizedFileURL.path
        return restOrte.contains { home.appendingPathComponent($0).standardizedFileURL.path == eltern }
    }
}
