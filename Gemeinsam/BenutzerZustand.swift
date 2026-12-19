#if os(macOS)
import AppKit
#else
import UIKit
#endif
import AufraeumerKern
import Foundation

/// Anmeldung und Benutzerverwaltung. Die Benutzer stehen nur auf diesem Mac,
/// Passwörter werden nicht gespeichert, nur ein Prüfwert.
@MainActor
final class BenutzerZustand: ObservableObject {
    let verwaltung: Benutzerverwaltung
    @Published private(set) var angemeldet: Benutzer?
    @Published private(set) var liste: [Benutzer] = []
    @Published var pruefeGerade = false

    /// Nach so langer Zeit ohne Nutzung der App wird automatisch abgemeldet.
    static let sperreNachMinuten: Double = 15
    private var inaktivSeit: Date?

    init() {
        verwaltung = Benutzerverwaltung(datei: Ablage.appOrdner.appendingPathComponent("Benutzer.json"))
        liste = verwaltung.benutzer
        let nc = NotificationCenter.default
        #if os(macOS)
        let weg = NSApplication.didResignActiveNotification, zurueck = NSApplication.didBecomeActiveNotification
        #else
        let weg = UIApplication.didEnterBackgroundNotification, zurueck = UIApplication.willEnterForegroundNotification
        #endif
        nc.addObserver(forName: weg, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.inaktivSeit = Date() }
        }
        nc.addObserver(forName: zurueck, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.pruefeSperre() }
        }
    }

    var keineBenutzer: Bool { liste.isEmpty }

    private func pruefeSperre() {
        if let seit = inaktivSeit, Date().timeIntervalSince(seit) > Self.sperreNachMinuten * 60 { abmelden() }
        inaktivSeit = nil
    }

    /// Prüft das Passwort im Hintergrund (das Rechnen dauert absichtlich etwas). Gibt eine Fehlermeldung zurück.
    func anmelden(name: String, passwort: String) async -> String? {
        pruefeGerade = true
        defer { pruefeGerade = false }
        let v = verwaltung
        let ergebnis = await Task.detached(priority: .userInitiated) { () -> Result<Benutzer, Error> in
            Result { try v.anmelden(name: name, passwort: passwort) }
        }.value
        switch ergebnis {
        case let .success(b): angemeldet = b; return nil
        case let .failure(f): return f.localizedDescription
        }
    }

    func abmelden() { angemeldet = nil }

    /// Legt einen Benutzer an. Ist es der erste, wird er gleich angemeldet.
    func anlegen(name: String, passwort: String, wiederholung: String) async -> String? {
        guard passwort == wiederholung else { return "Die beiden Passwörter stimmen nicht überein." }
        pruefeGerade = true
        defer { pruefeGerade = false }
        let v = verwaltung
        let erster = keineBenutzer
        let fehler = await Task.detached(priority: .userInitiated) { () -> String? in
            do { try v.anlegen(name: name, passwort: passwort); return nil } catch { return error.localizedDescription }
        }.value
        liste = verwaltung.benutzer
        if fehler == nil, erster { angemeldet = liste.first }
        return fehler
    }

    func entfernen(_ b: Benutzer) -> String? {
        do { try verwaltung.entfernen(name: b.name) } catch { return error.localizedDescription }
        liste = verwaltung.benutzer
        if angemeldet?.id == b.id { angemeldet = nil }
        return nil
    }

    func passwortAendern(_ b: Benutzer, neu: String, wiederholung: String) async -> String? {
        guard neu == wiederholung else { return "Die beiden Passwörter stimmen nicht überein." }
        pruefeGerade = true
        defer { pruefeGerade = false }
        let v = verwaltung
        let fehler = await Task.detached(priority: .userInitiated) { () -> String? in
            do { try v.passwortAendern(name: b.name, neu: neu); return nil } catch { return error.localizedDescription }
        }.value
        liste = verwaltung.benutzer
        return fehler
    }

    #if DEBUG
    /// Nur Testversionen: Demo-Benutzer anlegen und anmelden.
    func demoAnmelden() async {
        if keineBenutzer {
            _ = await anlegen(name: "Max", passwort: "demo1234", wiederholung: "demo1234")
        } else {
            _ = await anmelden(name: "Max", passwort: "demo1234")
        }
    }
    #endif
}
