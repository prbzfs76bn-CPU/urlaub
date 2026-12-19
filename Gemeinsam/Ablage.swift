import AufraeumerKern
import Foundation

/// Hier speichert die App Einstellungen, Benutzer und Protokoll – nur auf diesem Gerät.
enum Ablage {
    static var appOrdner: URL {
        #if DEBUG
        if Demo.aktiv {
            try? FileManager.default.createDirectory(at: Demo.ordner, withIntermediateDirectories: true)
            return Demo.ordner
        }
        #endif
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let ordner = support.appendingPathComponent("Mein digitaler Aufräumer", isDirectory: true)
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        return ordner
    }
}

/// Thread-sicherer Schalter zum Abbrechen langer Läufe.
final class Abbruchschalter: @unchecked Sendable {
    private let lock = NSLock()
    private var _wert = false
    var wert: Bool { lock.lock(); defer { lock.unlock() }; return _wert }
    func setze(_ w: Bool) { lock.lock(); _wert = w; lock.unlock() }
}

#if DEBUG
/// Nur in Testversionen (nie in der heruntergeladenen App): automatischer Ablauf für Bildschirmfotos.
enum Demo {
    static var umgebung: [String: String] { ProcessInfo.processInfo.environment }
    static var aktiv: Bool { umgebung["AUFRAEUMER_DEMO"] != nil }
    /// welche Seite gezeigt wird
    static var seite: String { umgebung["AUFRAEUMER_SEITE"] ?? "start" }
    /// eigener, leerer Datenordner je Lauf
    static var ordner: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("AufraeumerDemo-\(umgebung["AUFRAEUMER_DEMO"] ?? "x")", isDirectory: true)
    }
    static let profil = Profil(verein: "Schützenverein Eintracht-Musterdorf e.V.", firma: "Firma Max Muster",
                               inhaber: "Max Muster", zweig: "Blumengroßhandel", firmenStichwoerter: ["blumen muster"])
}
#endif
