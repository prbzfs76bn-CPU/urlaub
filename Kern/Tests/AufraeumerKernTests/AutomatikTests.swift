@testable import AufraeumerKern
import XCTest

final class AutomatikTests: XCTestCase {
    var tmp: URL!
    var home: URL!

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent("auto-\(UUID().uuidString)")
        home = tmp.appendingPathComponent("home")
        try FileManager.default.createDirectory(at: home.appendingPathComponent("Downloads/Unterordner"), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: tmp) }

    func testdatei(_ name: String) -> URL { Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Testdateien")! }

    struct TestLeser: Textleser {
        let pdfTexte: [String: String]
        func text(von url: URL) -> String? { pdfTexte[url.lastPathComponent] ?? Grundtextleser().text(von: url) }
    }

    func testAutomatischAufraeumen() throws {
        let fm = FileManager.default
        let dl = home.appendingPathComponent("Downloads")
        // die Kopie liegt weiter oben und würde sonst zuerst gefunden
        try fm.copyItem(at: testdatei("Dokument1.docx"), to: dl.appendingPathComponent("Unterordner/../Dokument1.docx"))
        // dieselbe Datei noch einmal unter anderem Namen → doppelt
        try fm.copyItem(at: testdatei("Dokument1.docx"), to: dl.appendingPathComponent("Unterordner/Dokument1 Kopie.docx"))
        try Data("x".utf8).write(to: dl.appendingPathComponent("IMG_0048.pdf"))
        try Data("y".utf8).write(to: dl.appendingPathComponent("scan_unlesbar.pdf"))
        try Data("z".utf8).write(to: dl.appendingPathComponent("setup.dmg"))

        let ziel = home.appendingPathComponent("Documents/Mein Aufräumer")
        let papierkorb = tmp.appendingPathComponent("Papierkorb")
        let plan = Aufraeumplan(
            zielBasis: ziel,
            erkennung: Erkennung(struktur: .vorlage(testProfil), eigeneNamen: testProfil.eigeneNamen),
            textleser: TestLeser(pdfTexte: ["IMG_0048.pdf": "Müller Gartenbedarf GmbH\nFirma Max Muster Blumengroßhandel\nRechnung\nRechnungsdatum: 18.12.2026"]),
            suche: Dateisuche(zielOrdner: ziel, home: home, gesperrteWurzeln: [])
        )
        let eintraege = plan.erstelle(freigaben: [Freigabe(pfad: dl.path, mitUnterordnern: true)])
        let protokoll = Protokoll(datei: tmp.appendingPathComponent("protokoll.jsonl"))
        let aus = Ausfuehrung(protokoll: protokoll, gesperrteWurzeln: [], home: home, ersatzPapierkorb: papierkorb)
        let erg = Automatik(ausfuehrung: aus, zielBasis: ziel).fuehreAus(eintraege, papierkorb: [dl.appendingPathComponent("setup.dmg")])

        XCTAssertTrue(erg.fehler.isEmpty, "\(erg.fehler)")
        XCTAssertEqual(erg.einsortiert, 2, erg.zusammenfassung)
        XCTAssertEqual(erg.unsortiert, 1, "unsicher → Unsortiert")
        XCTAssertEqual(erg.papierkorb, 2, "Kopie und Installer")
        XCTAssertTrue(fm.fileExists(atPath: ziel.appendingPathComponent("\(testProfil.firma)/Blumengroßhandel/Rechnungen/2026/2026-12-18_Rechnung_Müller-Gartenbedarf-GmbH.pdf").path))
        XCTAssertTrue(fm.fileExists(atPath: ziel.appendingPathComponent("Unsortiert/scan_unlesbar.pdf").path), "alter Name bleibt")
        XCTAssertEqual(Set(try fm.contentsOfDirectory(atPath: papierkorb.path)), ["Dokument1 Kopie.docx", "setup.dmg"], "die Kopie geht, das Original bleibt")
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: dl.path).filter { !$0.hasPrefix(".") }, ["Unterordner"])

        // Zweiter Lauf: nichts mehr zu tun
        let zweiter = Automatik(ausfuehrung: aus, zielBasis: ziel).fuehreAus(plan.erstelle(freigaben: [Freigabe(pfad: dl.path, mitUnterordnern: true)]))
        XCTAssertTrue(zweiter.nichtsZuTun, zweiter.zusammenfassung)

        // Alles lässt sich rückgängig machen – auch der Papierkorb
        let r = aus.rueckgaengig(lauf: erg.laufId)
        XCTAssertEqual(r.fehler, 0)
        XCTAssertTrue(fm.fileExists(atPath: dl.appendingPathComponent("setup.dmg").path))
        XCTAssertTrue(fm.fileExists(atPath: dl.appendingPathComponent("Unterordner/Dokument1 Kopie.docx").path))
        XCTAssertTrue(fm.fileExists(atPath: dl.appendingPathComponent("IMG_0048.pdf").path))
    }

    func testGeschuetzteOrteBleiben() throws {
        let fm = FileManager.default
        let sys = home.appendingPathComponent("Library/x.dmg")
        try fm.createDirectory(at: sys.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("z".utf8).write(to: sys)
        let aus = Ausfuehrung(protokoll: Protokoll(datei: tmp.appendingPathComponent("p.jsonl")), home: home,
                              ersatzPapierkorb: tmp.appendingPathComponent("Papierkorb"))
        let erg = Automatik(ausfuehrung: aus, zielBasis: home.appendingPathComponent("Documents/Z")).fuehreAus([], papierkorb: [sys])
        XCTAssertEqual(erg.papierkorb, 0)
        XCTAssertEqual(erg.fehler.count, 1)
        XCTAssertTrue(fm.fileExists(atPath: sys.path))
    }
}
