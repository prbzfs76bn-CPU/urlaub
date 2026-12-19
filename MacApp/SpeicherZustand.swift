import AppKit
import AufraeumerKern
import CoreServices
import Foundation

/// Phase 6: Speicher und Programme. Untersucht nur. In den Papierkorb kommt etwas erst nach Bestätigung.
@MainActor
final class SpeicherZustand: ObservableObject {
    @Published var ordner: [Speicher.OrdnerGroesse] = []
    @Published var grosseDateien: [GefundeneDatei] = []
    @Published var installer: [GefundeneDatei] = []
    @Published var caches: [Speicher.OrdnerGroesse] = []
    @Published var programme: [Programm] = []
    @Published var empfehlungen: [ProgrammEmpfehlung] = []
    @Published var warnung: String?
    @Published var laeuft = false
    @Published var untersucht = false
    @Published var behalten: [String] = UserDefaults.standard.stringArray(forKey: "programmeBehalten") ?? []

    var cacheSumme: Int64 { caches.reduce(0) { $0 + $1.groesse } }

    func untersuche(freigaben: [Freigabe], status: @escaping @MainActor (String) -> Void) {
        guard !laeuft else { return }
        laeuft = true
        status("Speicher wird untersucht … (es wird nichts verändert)")
        let home = FileManager.default.homeDirectoryForCurrentUser
        let laufend = NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path }
        let behaltenListe = behalten
        Task.detached(priority: .userInitiated) { [weak self] in
            let ordner = Speicher.groessteUnterordner(in: home).filter { $0.url.lastPathComponent != "Library" }
            let gross = Speicher.grosseDateien(in: freigaben, abMB: 500)
            let inst = Speicher.alteInstaller(in: [home.appendingPathComponent("Downloads"), home.appendingPathComponent("Desktop")])
            let caches = Array(Speicher.caches(home: home).prefix(15))
            let programme = SpeicherZustand.leseProgramme(home: home)
            let (empf, warnung) = Programme.empfehlungen(programme, unbenutztTage: 365, behalten: behaltenListe, laufend: laufend)
            await MainActor.run {
                guard let self else { return }
                self.ordner = ordner
                self.grosseDateien = gross
                self.installer = inst
                self.caches = caches
                self.programme = programme.sorted { $0.groesse > $1.groesse }
                self.empfehlungen = empf
                self.warnung = warnung
                self.laeuft = false
                self.untersucht = true
                status("Speicher untersucht. Es wurde nichts verändert.")
            }
        }
    }

    nonisolated static func leseProgramme(home: URL) -> [Programm] {
        let orte = [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")]
        var out: [Programm] = []
        for ort in orte {
            let inhalt = (try? FileManager.default.contentsOfDirectory(at: ort, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            for url in inhalt where url.pathExtension == "app" {
                let bundle = Bundle(url: url)
                let name = (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? url.deletingPathExtension().lastPathComponent
                var genutzt: Date?
                var hinzu: Date?
                if let item = MDItemCreateWithURL(nil, url as CFURL) {
                    genutzt = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
                    hinzu = MDItemCopyAttribute(item, kMDItemDateAdded) as? Date
                }
                out.append(Programm(url: url, name: name, bundleId: bundle?.bundleIdentifier,
                                    groesse: Speicher.groesse(von: url), zuletztGenutzt: genutzt, hinzugefuegt: hinzu))
            }
        }
        return out
    }

    func behalte(_ p: Programm) {
        behalten.append(p.bundleId ?? p.name)
        UserDefaults.standard.set(behalten, forKey: "programmeBehalten")
        empfehlungen.removeAll { $0.programm == p }
    }

    /// Legt die bestätigten Einträge gemeinsam in den Papierkorb (ein Durchgang im Protokoll).
    func inPapierkorb(_ urls: [URL], protokoll: Protokoll) -> (ok: Int, fehler: [String]) {
        let aus = Ausfuehrung(protokoll: protokoll)
        let lauf = UUID()
        var ok = 0
        var fehler: [String] = []
        for u in urls {
            do { _ = try aus.inPapierkorb(u, laufId: lauf); ok += 1 } catch {
                fehler.append("\(u.lastPathComponent): \(error.localizedDescription)")
            }
        }
        let weg = Set(urls.map(\.path))
        installer.removeAll { weg.contains($0.url.path) }
        programme.removeAll { weg.contains($0.url.path) }
        empfehlungen.removeAll { weg.contains($0.programm.url.path) }
        return (ok, fehler)
    }
}
