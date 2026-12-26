import AppKit
import AufraeumerKern
import Foundation
import ServiceManagement
import SwiftUI

/// Gespeicherte Einstellungen (in ~/Library/Application Support/Mein digitaler Aufräumer).
struct Einstellungen: Codable {
    var freigaben: [Freigabe]
    var struktur: Ordnerstruktur
    var zielPfad: String
    /// Eigene Namen (Verein, Firma …). Fehlt bei der allerersten Version der Einstellungen.
    var profil: Profil?
    /// Automatisch aufräumen (vom Benutzer einmal eingeschaltet)
    var automatik: Bool?
}

/// Ein Standardort, den man mit einem Klick freigeben kann.
struct Standardort: Identifiable {
    var id: String { pfad }
    let name: String
    let symbol: String
    let pfad: String
    /// Empfehlung: Schreibtisch/Downloads komplett, Dokumente & iCloud nur lose Dateien (dort gibt es oft eigene Ordner).
    let mitUnterordnern: Bool
}

enum Bereich: Hashable {
    case start, freigaben, struktur, vorschau, protokoll, speicher, benutzer, fotos
}

@MainActor
final class AppZustand: ObservableObject {
    @Published var bereich: Bereich? = .start
    @Published var freigaben: [Freigabe] = []
    @Published var struktur: Ordnerstruktur = .vorlage
    @Published var zielPfad: String
    @Published var analysen: [Ordneranalyse] = []
    @Published var eintraege: [PlanEintrag] = []
    @Published var laeuft = false
    @Published var statusText = ""
    @Published var fortschritt: Double?
    @Published var meldung: String?
    @Published var protokollStand = 0
    @Published var profil: Profil?
    /// Übliche Orte und welche davon es gibt – im Hintergrund ermittelt, damit die Oberfläche nie hängt.
    @Published private(set) var standardorte: [Standardort] = []
    @Published private(set) var vorhandeneOrte: Set<String> = []
    /// Automatisch aufräumen: beim Start der App und danach alle 30 Minuten
    @Published private(set) var automatik = false
    @Published var automatikErgebnis: String?
    @Published var automatikZeit: Date?
    private var automatikTask: Task<Void, Never>?
    static let automatikMinuten: UInt64 = 30
    /// true, wenn eine gespeicherte (evtl. selbst angepasste) Struktur geladen wurde
    private var strukturGeladen = false

    var istEingerichtet: Bool { profil != nil }

    let appOrdner: URL
    let protokoll: Protokoll
    private let abbruch = Abbruchschalter()

    nonisolated static var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    static var appOrdnerURL: URL { Ablage.appOrdner }

    init() {
        let fm = FileManager.default
        appOrdner = Self.appOrdnerURL
        try? fm.createDirectory(at: appOrdner, withIntermediateDirectories: true)
        protokoll = Protokoll(datei: appOrdner.appendingPathComponent("Protokoll.jsonl"))
        zielPfad = Self.home.appendingPathComponent("Documents/Mein Aufräumer").path
        laden()
        orteAktualisieren()
        if automatik {
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                self?.automatischAufraeumen()
            }
            automatikPlanen()
        }
    }

    // MARK: Einstellungen

    var einstellungsDatei: URL { appOrdner.appendingPathComponent("Einstellungen.json") }

    func laden() {
        guard let data = try? Data(contentsOf: einstellungsDatei),
              let e = try? JSONDecoder().decode(Einstellungen.self, from: data) else { return }
        freigaben = e.freigaben
        struktur = e.struktur
        zielPfad = e.zielPfad
        profil = e.profil
        automatik = e.automatik ?? false
        strukturGeladen = true
    }

    /// Erste Einrichtung oder spätere Namensänderung.
    func einrichten(_ neu: Profil) {
        if let alt = profil {
            struktur.uebernehme(profil: neu, statt: alt)
        } else if strukturGeladen {
            struktur.uebernehme(profil: neu, statt: .leer)
        } else {
            struktur = .vorlage(neu)
        }
        profil = neu
        speichern()
    }

    func speichern() {
        let e = Einstellungen(freigaben: freigaben, struktur: struktur, zielPfad: zielPfad, profil: profil, automatik: automatik)
        if let data = try? JSONEncoder().encode(e) { try? data.write(to: einstellungsDatei, options: .atomic) }
    }

    var zielURL: URL { URL(fileURLWithPath: zielPfad, isDirectory: true) }

    nonisolated static var icloudDrive: URL { home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true) }
    /// Hierhin legt man auf dem iPhone Dateien („In Dateien sichern“), die der Mac einsortieren soll.
    nonisolated static let iphoneEingangName = "Vom iPhone"
    nonisolated static var iphoneEingang: URL { icloudDrive.appendingPathComponent(iphoneEingangName, isDirectory: true) }
    nonisolated static var hatICloudDrive: Bool { FileManager.default.fileExists(atPath: icloudDrive.path) }

    /// Prüft im Hintergrund, welche üblichen Orte es gibt. (Zugriffe auf Ordner wie iCloud Drive
    /// können dauern oder eine Rückfrage von macOS auslösen – das darf die Oberfläche nie blockieren.)
    func orteAktualisieren() {
        Task.detached(priority: .userInitiated) { [weak self] in
            let orte = Self.ermittleStandardorte()
            let da = Set(orte.map(\.pfad).filter { FileManager.default.fileExists(atPath: $0) })
            await MainActor.run {
                self?.standardorte = orte
                self?.vorhandeneOrte = da
            }
        }
    }

    nonisolated static func ermittleStandardorte() -> [Standardort] {
        let h = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        var orte = [
            Standardort(name: "Schreibtisch", symbol: "menubar.dock.rectangle", pfad: h.appendingPathComponent("Desktop").path, mitUnterordnern: true),
            Standardort(name: "Downloads", symbol: "arrow.down.circle", pfad: h.appendingPathComponent("Downloads").path, mitUnterordnern: true),
            Standardort(name: "Dokumente", symbol: "doc.text", pfad: h.appendingPathComponent("Documents").path, mitUnterordnern: false),
            Standardort(name: "Bilder", symbol: "photo", pfad: h.appendingPathComponent("Pictures").path, mitUnterordnern: false),
            Standardort(name: "Filme", symbol: "film", pfad: h.appendingPathComponent("Movies").path, mitUnterordnern: false),
            Standardort(name: "Musik", symbol: "music.note", pfad: h.appendingPathComponent("Music").path, mitUnterordnern: false),
        ]
        if hatICloudDrive {
            orte.append(Standardort(name: "iCloud Drive", symbol: "icloud", pfad: Self.icloudDrive.path, mitUnterordnern: false))
            orte.append(Standardort(name: "Vom iPhone (iCloud Drive › \(iphoneEingangName))", symbol: "iphone.and.arrow.forward",
                                    pfad: iphoneEingang.path, mitUnterordnern: true))
        }
        return orte
    }

    func istFreigegeben(_ pfad: String) -> Bool { freigaben.contains { $0.pfad == pfad } }

    func freigeben(_ pfad: String, mitUnterordnern: Bool) {
        // Den Eingangsordner für das iPhone erst anlegen, wenn er freigegeben wird.
        if pfad == Self.iphoneEingang.path {
            let ordner = Self.iphoneEingang
            Task.detached { [weak self] in
                try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
                await MainActor.run { self?.orteAktualisieren() }
            }
        }
        freigaben.removeAll { $0.pfad == pfad }
        freigaben.append(Freigabe(pfad: pfad, mitUnterordnern: mitUnterordnern))
        speichern()
    }

    func freigabeEntfernen(_ pfad: String) {
        freigaben.removeAll { $0.pfad == pfad }
        speichern()
    }

    func weiterenOrdnerWaehlen() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Freigeben"
        panel.message = "Welche Ordner darf der Aufräumer untersuchen?"
        if panel.runModal() == .OK {
            for url in panel.urls {
                if Schutz.istGeschuetzt(url) {
                    meldung = "„\(url.lastPathComponent)“ ist ein Systemordner und wird zum Schutz nicht angefasst."
                } else {
                    freigeben(url.path, mitUnterordnern: true)
                }
            }
        }
    }

    func zielWaehlen() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Hier ablegen"
        panel.message = "Wo soll die aufgeräumte Ordnerstruktur liegen?"
        if panel.runModal() == .OK, let url = panel.url {
            zielPfad = url.appendingPathComponent("Mein Aufräumer").path
            speichern()
        }
    }

    // MARK: Hintergrundarbeit

    func abbrechen() { abbruch.setze(true) }

    private func starte(_ text: String) -> Bool {
        guard !laeuft else { return false }
        laeuft = true
        abbruch.setze(false)
        statusText = text
        fortschritt = nil
        meldung = nil
        return true
    }

    private func fertig(_ text: String) {
        laeuft = false
        statusText = text
        fortschritt = nil
    }

    /// Phase 1: Analyse ohne Veränderung.
    func analysieren() {
        guard starte("Ordner werden untersucht …") else { return }
        let liste = freigaben
        let suche = Dateisuche(zielOrdner: zielURL)
        Task.detached(priority: .userInitiated) { [weak self] in
            var ergebnis: [Ordneranalyse] = []
            var n = 0
            for f in liste {
                var a = Ordneranalyse(pfad: f.pfad)
                suche.durchsuche(f) { d in
                    a.nimmAuf(d)
                    n += 1
                    if n % 500 == 0 { let k = n; Task { @MainActor in self?.statusText = "\(k) Dateien untersucht …" } }
                }
                ergebnis.append(a)
            }
            let fertigeListe = ergebnis
            let anzahl = n
            await MainActor.run {
                self?.analysen = fertigeListe
                self?.fertig("\(anzahl) Dateien untersucht. Es wurde nichts verändert.")
            }
        }
    }

    func neuerPlan() -> Aufraeumplan {
        Aufraeumplan(
            zielBasis: zielURL,
            erkennung: Erkennung(struktur: struktur, eigeneNamen: (profil ?? .leer).eigeneNamen),
            textleser: MacTextleser(),
            metadaten: MacMetadaten(),
            suche: Dateisuche(zielOrdner: zielURL)
        )
    }

    // MARK: Automatisch aufräumen

    func automatikSetzen(_ an: Bool) {
        automatik = an
        speichern()
        automatikPlanen()
        if an { automatischAufraeumen() }
    }

    private func automatikPlanen() {
        automatikTask?.cancel()
        automatikTask = nil
        guard automatik else { return }
        automatikTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: Self.automatikMinuten * 60 * 1_000_000_000)
                if Task.isCancelled { break }
                self?.automatischAufraeumen()
            }
        }
    }

    /// Liest alles in den freigegebenen Ordnern und räumt sofort auf (siehe `Automatik`).
    /// Doppelte und alte Installationsdateien kommen in den Papierkorb – der wird nie geleert.
    func automatischAufraeumen() {
        guard !freigaben.isEmpty, profil != nil, starte("Es wird automatisch aufgeräumt …") else { return }
        let plan = neuerPlan()
        let liste = freigaben
        let schalter = abbruch
        let auto = Automatik(ausfuehrung: Ausfuehrung(protokoll: protokoll), zielBasis: zielURL)
        Task.detached(priority: .utility) { [weak self] in
            let eintraege = plan.erstelle(
                freigaben: liste,
                fortschritt: { n, url in
                    if n % 10 == 0 {
                        let name = url.lastPathComponent
                        Task { @MainActor in self?.statusText = "Aufräumen: \(n) Dateien gelesen – \(name)" }
                    }
                },
                abbrechen: { schalter.wert }
            )
            if schalter.wert {
                await MainActor.run { self?.fertig("Aufräumen abgebrochen.") }
                return
            }
            let installer = Speicher.alteInstaller(in: liste.map { URL(fileURLWithPath: $0.pfad, isDirectory: true) }).map(\.url)
            let erg = auto.fuehreAus(eintraege, papierkorb: installer) { i, n in
                if i % 5 == 0 || i == n { Task { @MainActor in self?.fortschritt = Double(i) / Double(max(n, 1)) } }
            }
            await MainActor.run {
                guard let self else { return }
                self.eintraege = []
                self.protokollStand += 1
                self.automatikErgebnis = erg.zusammenfassung
                self.automatikZeit = Date()
                self.fertig(erg.zusammenfassung + (erg.nichtsZuTun ? "" : " Alles lässt sich im Protokoll rückgängig machen."))
                if let f = erg.fehler.first { self.meldung = "\(Format.pfad(f.datei)): \(f.meldung)" }
            }
        }
    }

    /// Die App beim Anmelden am Mac von selbst öffnen (damit das Aufräumen auch ohne Klick startet).
    var startetMitMac: Bool { SMAppService.mainApp.status == .enabled }

    func startMitMac(_ an: Bool) {
        do {
            if an { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            meldung = "Automatischer Start ließ sich nicht einstellen: \(error.localizedDescription). Alternativ: Systemeinstellungen › Allgemein › Anmeldeobjekte."
        }
        objectWillChange.send()
    }

    /// Phase 3/4: Vorschläge erstellen. Verändert nichts.
    func vorschauErstellen() {
        guard starte("Dokumente werden gelesen und zugeordnet …") else { return }
        let plan = neuerPlan()
        let liste = freigaben
        let schalter = abbruch
        Task.detached(priority: .userInitiated) { [weak self] in
            let ergebnis = plan.erstelle(
                freigaben: liste,
                fortschritt: { n, url in
                    if n % 10 == 0 {
                        let name = url.lastPathComponent
                        Task { @MainActor in self?.statusText = "\(n) Dateien geprüft – \(name)" }
                    }
                },
                abbrechen: { schalter.wert }
            )
            await MainActor.run {
                guard let self else { return }
                self.eintraege = ergebnis
                let rueckfrage = ergebnis.filter(\.brauchtRueckfrage).count
                self.fertig("\(ergebnis.count) Vorschläge erstellt, \(rueckfrage) davon brauchen deine Entscheidung. Es wurde noch nichts verändert.")
                self.bereich = .vorschau
            }
        }
    }

    /// Führt nur die angehakten Vorschläge aus. Alles wird protokolliert.
    func ausfuehren() {
        let auswahl = eintraege.filter { $0.ausgewaehlt && $0.duplikatVon == nil }
        guard !auswahl.isEmpty, starte("Dateien werden einsortiert …") else { return }
        let aus = Ausfuehrung(protokoll: protokoll)
        Task.detached(priority: .userInitiated) { [weak self] in
            let erg = aus.fuehreAus(auswahl) { i, gesamt in
                if i % 5 == 0 || i == gesamt {
                    Task { @MainActor in self?.fortschritt = Double(i) / Double(gesamt) }
                }
            }
            await MainActor.run {
                guard let self else { return }
                let erledigt = Set(auswahl.map(\.id))
                let fehlerDateien = Set(erg.fehler.map { $0.datei })
                self.eintraege.removeAll { erledigt.contains($0.id) && !fehlerDateien.contains($0.quelle.path) }
                self.protokollStand += 1
                var text = "\(erg.verschoben) Dateien einsortiert. Alles lässt sich im Protokoll rückgängig machen."
                if !erg.fehler.isEmpty { text += " \(erg.fehler.count) Dateien konnten nicht verschoben werden." }
                self.fertig(text)
                if let f = erg.fehler.first { self.meldung = "\(Format.pfad(f.datei)): \(f.meldung)" }
            }
        }
    }

    func ordnerAnlegen() {
        do {
            let n = try Ausfuehrung(protokoll: protokoll).legeOrdnerAn(struktur, in: zielURL)
            protokollStand += 1
            meldung = n == 0 ? "Alle Ordner sind schon vorhanden." : "\(n) Ordner angelegt in \(Format.pfad(zielPfad))."
        } catch {
            meldung = error.localizedDescription
        }
    }

    func rueckgaengig(_ b: Bewegung) {
        do {
            try Ausfuehrung(protokoll: protokoll).rueckgaengig(b)
            meldung = "Zurückgelegt: \(URL(fileURLWithPath: b.von).lastPathComponent)"
        } catch {
            meldung = error.localizedDescription
        }
        protokollStand += 1
    }

    func rueckgaengig(lauf: UUID) {
        let r = Ausfuehrung(protokoll: protokoll).rueckgaengig(lauf: lauf)
        meldung = "\(r.ok) Änderungen rückgängig gemacht" + (r.fehler > 0 ? ", \(r.fehler) nicht möglich (Datei wurde inzwischen verändert oder verschoben)." : ".")
        protokollStand += 1
    }

    // MARK: Vorschau bearbeiten

    func binding(ausgewaehlt id: UUID) -> Binding<Bool> {
        Binding(
            get: { self.eintraege.first { $0.id == id }?.ausgewaehlt ?? false },
            set: { neu in
                if let i = self.eintraege.firstIndex(where: { $0.id == id }), self.eintraege[i].duplikatVon == nil {
                    self.eintraege[i].ausgewaehlt = neu
                }
            }
        )
    }

    func aendereZiel(_ id: UUID, ordnerId: UUID) {
        guard let i = eintraege.firstIndex(where: { $0.id == id }), let pfad = struktur.pfad(zu: ordnerId),
              let ordner = struktur.ordner(id: ordnerId) else { return }
        var komplett = pfad
        if ordner.jahresordner {
            komplett.append(String(Calendar.current.component(.year, from: eintraege[i].vorschlag.datum)))
        }
        eintraege[i].zielOrdner = komplett.reduce(zielURL) { $0.appendingPathComponent($1, isDirectory: true) }
        eintraege[i].vorschlag.zielOrdnerId = ordnerId
        eintraege[i].ausgewaehlt = true
        eintraege[i].vorschlag.gruende.insert("Von dir festgelegt: \(pfad.joined(separator: " › "))", at: 0)
    }

    func aendereName(_ id: UUID, _ name: String) {
        guard let i = eintraege.firstIndex(where: { $0.id == id }) else { return }
        let sauber = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        eintraege[i].zielName = sauber.isEmpty ? eintraege[i].quelle.lastPathComponent : sauber
    }

    func relativerZiel(_ e: PlanEintrag) -> String {
        let basis = zielURL.path
        let p = e.zielOrdner.path
        return p.hasPrefix(basis) ? String(p.dropFirst(basis.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/")).replacingOccurrences(of: "/", with: " › ") : Format.pfad(p)
    }
}
