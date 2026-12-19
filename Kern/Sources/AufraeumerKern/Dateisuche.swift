import Foundation

/// Ein vom Benutzer freigegebener Ordner.
public struct Freigabe: Codable, Hashable, Identifiable, Sendable {
    public var id: String { pfad }
    public var pfad: String
    /// true: mit allen Unterordnern. false: nur lose Dateien (vorhandene Ordnerstrukturen bleiben unberührt).
    public var mitUnterordnern: Bool
    public init(pfad: String, mitUnterordnern: Bool) {
        self.pfad = pfad
        self.mitUnterordnern = mitUnterordnern
    }
}

/// Eine gefundene Datei.
public struct GefundeneDatei: Hashable, Sendable {
    public var url: URL
    public var freigabe: String
    public var typ: Dateityp
    public var groesse: Int64
    public var erstellt: Date
    public var geaendert: Date
}

/// Schutzregeln: Diese Orte werden nie verändert – auch nicht, wenn sie freigegeben wurden.
public enum Schutz {
    public static let gesperrteWurzeln = ["/System", "/Library", "/usr", "/bin", "/sbin", "/private", "/etc", "/var", "/Applications", "/opt", "/cores", "/Volumes/Recovery"]
    static let gesperrteNamen: Set<String> = [
        "Library", ".Trash", "node_modules", ".git", ".svn", "Photos Library.photoslibrary",
    ]
    /// Pakete (sehen aus wie Dateien, sind Ordner) werden nie geöffnet.
    static let paketEndungen: Set<String> = [
        "app", "photoslibrary", "pages", "numbers", "key", "bundle", "framework", "xcodeproj", "xcworkspace",
        "musiclibrary", "tvlibrary", "fcpbundle", "logicx", "imovielibrary", "band", "rtfd", "playground", "kext", "plugin",
    ]
    static let icloudDrive = "Library/Mobile Documents/com~apple~CloudDocs"

    /// Darf an diesem Ort etwas verschoben werden?
    public static func istGeschuetzt(_ url: URL, home: URL = Geraet.home, wurzeln: [String] = gesperrteWurzeln) -> Bool {
        let p = url.standardizedFileURL.path
        if wurzeln.contains(where: { p == $0 || p.hasPrefix($0 + "/") }) { return true }
        let homeP = home.standardizedFileURL.path
        // ~/Library ist gesperrt – außer iCloud Drive.
        if p.hasPrefix(homeP + "/Library") && !p.hasPrefix(homeP + "/" + icloudDrive) { return true }
        // Dateien direkt im Benutzerordner (Ausweise, Schlüssel …) nicht anfassen
        if (p as NSString).deletingLastPathComponent == homeP { return true }
        return false
    }
}

/// Durchsucht freigegebene Ordner. Verändert nichts.
public struct Dateisuche: Sendable {
    public var maxTiefe: Int
    /// Bereits sortierte Struktur: deren Unterordner werden übersprungen, lose Dateien darin aber einsortiert.
    public var zielOrdner: URL?
    public var home: URL
    /// Gesperrte Systemorte. Nur Tests verwenden etwas anderes (Temp-Ordner liegen auf dem Mac unter /private).
    public var gesperrteWurzeln: [String]

    public init(maxTiefe: Int = 8, zielOrdner: URL? = nil, home: URL = Geraet.home, gesperrteWurzeln: [String] = Schutz.gesperrteWurzeln) {
        self.maxTiefe = maxTiefe
        self.zielOrdner = zielOrdner
        self.home = home
        self.gesperrteWurzeln = gesperrteWurzeln
    }

    public func durchsuche(_ freigabe: Freigabe, gefunden: (GefundeneDatei) -> Void) {
        let wurzel = URL(fileURLWithPath: freigabe.pfad, isDirectory: true)
        let schluessel: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isPackageKey, .isSymbolicLinkKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey]
        guard let en = FileManager.default.enumerator(at: wurzel, includingPropertiesForKeys: schluessel, options: [.skipsHiddenFiles]) else { return }
        let zielP = zielOrdner?.standardizedFileURL.path

        for case let url as URL in en {
            let name = url.lastPathComponent
            let werte = try? url.resourceValues(forKeys: Set(schluessel))
            let istOrdner = werte?.isDirectory ?? false
            let endung = url.pathExtension.lowercased()

            if werte?.isSymbolicLink == true { continue }
            if istOrdner {
                let paket = (werte?.isPackage ?? false) || Schutz.paketEndungen.contains(endung)
                if paket || Schutz.gesperrteNamen.contains(name) || !freigabe.mitUnterordnern
                    || en.level > maxTiefe || url.standardizedFileURL.path == zielP
                    // Ordner gilt als gesperrt, wenn sein Inhalt gesperrt wäre (Ordner direkt im Benutzerordner sind erlaubt).
                    || Schutz.istGeschuetzt(url.appendingPathComponent("_"), home: home, wurzeln: gesperrteWurzeln) {
                    en.skipDescendants()
                }
                continue
            }
            guard werte?.isRegularFile ?? true else { continue }
            if Schutz.istGeschuetzt(url, home: home, wurzeln: gesperrteWurzeln) { continue }
            if name == Aufraeumplan.regelDateiname { continue }
            gefunden(GefundeneDatei(
                url: url,
                freigabe: freigabe.pfad,
                typ: Dateityp.von(endung: endung),
                groesse: Int64(werte?.fileSize ?? 0),
                erstellt: werte?.creationDate ?? werte?.contentModificationDate ?? Date(),
                geaendert: werte?.contentModificationDate ?? Date()
            ))
        }
    }
}

/// Überblick über einen freigegebenen Ordner (Phase 1: Analyse ohne Veränderung).
public struct Ordneranalyse: Sendable, Identifiable {
    public var id: String { pfad }
    public var pfad: String
    public var anzahl: [Dateityp: Int] = [:]
    public var groesse: [Dateityp: Int64] = [:]
    public var gesamtGroesse: Int64 = 0
    public var gesamtAnzahl = 0
    public var groessteDateien: [GefundeneDatei] = []

    public init(pfad: String) { self.pfad = pfad }

    public mutating func nimmAuf(_ d: GefundeneDatei, maxGroesste: Int = 15) {
        anzahl[d.typ, default: 0] += 1
        groesse[d.typ, default: 0] += d.groesse
        gesamtGroesse += d.groesse
        gesamtAnzahl += 1
        if groessteDateien.count < maxGroesste || d.groesse > (groessteDateien.last?.groesse ?? 0) {
            groessteDateien.append(d)
            groessteDateien.sort { $0.groesse > $1.groesse }
            if groessteDateien.count > maxGroesste { groessteDateien.removeLast() }
        }
    }
}

/// Gerätebezogenes (läuft auf Mac, iPhone und Linux).
public enum Geraet {
    /// Benutzerordner. Auf dem iPhone ist das der Ordner der App.
    public static var home: URL { URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true) }
}
