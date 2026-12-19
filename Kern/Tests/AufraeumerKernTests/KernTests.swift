@testable import AufraeumerKern
import Foundation
import XCTest

final class TextanalyseTests: XCTestCase {
    func d(_ s: String) -> String { Dateiname.tag(Textanalyse.datumAusName(s)!) }

    // übernommen aus dem alten Projekt
    func testDatumAusDateinamen() {
        XCTAssertEqual(d("IMG_20230514_101530.jpg"), "2023-05-14")
        XCTAssertEqual(d("Rechnung 03.02.2024.pdf"), "2024-02-03")
        XCTAssertNil(Textanalyse.datumAusName("IMG_4711.jpg"))
        XCTAssertNil(Textanalyse.datumAusName("20231399.pdf"))
    }

    func testDatumAusText() {
        XCTAssertEqual(Textanalyse.datumAusText("Kunde 4711 Rechnungsdatum: 03.02.2024 Fällig 17.02.2024"),
                       .beschriftet(Textanalyse.gueltig(2024, 2, 3)!))
        XCTAssertEqual(Textanalyse.datumAusText("Datum: 15. März 2024"), .beschriftet(Textanalyse.gueltig(2024, 3, 15)!))
        XCTAssertEqual(Textanalyse.datumAusText("Gesendet am 1.4.2025 an alle"), .irgendwo(Textanalyse.gueltig(2025, 4, 1)!))
        XCTAssertNil(Textanalyse.datumAusText("kein Datum hier"))
    }

    func testWortanfang() {
        XCTAssertTrue(Textanalyse.enthaeltWort("Einladung zum Schützenfest", "schützen"))
        XCTAssertFalse(Textanalyse.enthaeltWort("Ihre Krankenkasse informiert", "kasse"))
        XCTAssertTrue(Textanalyse.enthaeltWort("SCHUETZENFEST 2024", "schützenfest"))
    }

    func testAbsender() {
        let t = """
        Müller Gartenbedarf GmbH · Hauptstraße 5 · 32479 Hille
        Firma Max Muster
        Blumengroßhandel
        """
        XCTAssertEqual(Textanalyse.absender(t, eigeneNamen: testProfil.eigeneNamen), "Müller Gartenbedarf GmbH")
        XCTAssertNil(Textanalyse.absender("Schützenverein Eintracht e.V.\nAn alle Mitglieder", eigeneNamen: testProfil.eigeneNamen))
    }

    func testFaktenpruefung() {
        let t = "Rechnungsdatum: 18.12.2026, Müller Gartenbedarf GmbH"
        XCTAssertTrue(Textanalyse.datumStehtImText(Textanalyse.gueltig(2026, 12, 18)!, t))
        XCTAssertFalse(Textanalyse.datumStehtImText(Textanalyse.gueltig(2026, 12, 19)!, t))
        XCTAssertTrue(Textanalyse.stehtImText("Müller Gartenbedarf", t))
        XCTAssertFalse(Textanalyse.stehtImText("Schmidt AG", t))
    }

    func testNameBereinigen() {
        XCTAssertEqual(Dateiname.bereinige("Schützenfest 2022-06-12 Umzug"), "Schützenfest-Umzug")
        XCTAssertTrue(Dateiname.istNichtssagend("IMG_0048.pdf"))
        XCTAssertTrue(Dateiname.istNichtssagend("Scan_001"))
        XCTAssertFalse(Dateiname.istNichtssagend("Mietvertrag Wohnung"))
    }
}

final class ErkennungTests: XCTestCase {
    let erkennung = Erkennung(struktur: .vorlage(testProfil), eigeneNamen: testProfil.eigeneNamen)
    let heute = Textanalyse.gueltig(2026, 12, 18)!
    let verein = testProfil.verein
    let firma = testProfil.firma

    func dok(_ name: String, _ text: String?, ordner: String = "") -> Vorschlag {
        erkennung.erkenne(Eingabe(name: name, ordnerRelativ: ordner, typ: .dokument, text: text, dateidatum: heute))
    }

    /// Das Beispiel aus dem Projektauftrag.
    func testBeispielIMG0048() {
        let v = dok("IMG_0048.pdf", """
        Müller Gartenbedarf GmbH · Hauptstraße 5 · 32479 Hille
        Firma Max Muster – Blumengroßhandel
        RECHNUNG Nr. 2026-117
        Rechnungsdatum: 18.12.2026
        200 Stück Schnittblumen
        """)
        XCTAssertEqual(v.zielPfad, [firma, "Blumengroßhandel", "Rechnungen", "2026"])
        XCTAssertEqual(v.neuerName, "2026-12-18_Rechnung_Müller-Gartenbedarf-GmbH.pdf")
        XCTAssertEqual(v.sicherheit, .hoch)
        XCTAssertEqual(v.datumsquelle, .inhaltBeschriftet)
    }

    func testPrivateRechnungLandetInFinanzen() {
        let v = dok("scan_001.pdf", "Telekom Deutschland GmbH\nHerrn Max Muster\nRechnung\nRechnungsdatum: 03.02.2024\nBetrag 39,95 EUR")
        XCTAssertEqual(v.zielPfad, ["Finanzen", "Rechnungen", "2024"])
        XCTAssertEqual(v.neuerName, "2024-02-03_Rechnung_Telekom-Deutschland-GmbH.pdf")
    }

    func testVereinsvorrangVorFinanzen() {
        let v = dok("Beitrag.pdf", "Schützenverein Eintracht-Musterdorf e.V.\nRechnung Mitgliedsbeitrag\nDatum: 15. März 2024\nSparkasse Minden")
        XCTAssertEqual(v.zielPfad, [verein, "Finanzen", "2024"])
        XCTAssertEqual(v.sicherheit, .hoch)
    }

    func testNichtLesbarerScanFragtNach() {
        let v = dok("IMG_0048.pdf", nil)
        XCTAssertEqual(v.sicherheit, .niedrig)
        XCTAssertEqual(v.neuerName, "IMG-0048.pdf") // kein erfundenes Datum
    }

    func testOrdnerSchuetzenfestFuerFoto() {
        let v = erkennung.erkenne(Eingabe(name: "IMG_4711.jpg", ordnerRelativ: "Schützenfest 2023", typ: .bild,
                                          aufnahmedatum: Textanalyse.gueltig(2023, 7, 8, h: 14, min: 22, s: 1), dateidatum: heute))
        XCTAssertEqual(v.zielPfad, [verein, "Schützenfeste", "2023"])
        XCTAssertEqual(v.neuerName, "2023-07-08_14-22-01_IMG-4711.jpg")
    }

    func testPrivatesFoto() {
        let v = erkennung.erkenne(Eingabe(name: "IMG_1.HEIC", typ: .bild, aufnahmedatum: Textanalyse.gueltig(2025, 8, 1), dateidatum: heute))
        XCTAssertEqual(v.zielPfad, ["Fotos und Videos", "2025", "2025-08"])
        XCTAssertEqual(v.sicherheit, .hoch)
    }

    func testFahrzeug() {
        let v = dok("Bericht.pdf", "TÜV Nord\nPrüfbericht Hauptuntersuchung\nKennzeichen MI-LH 123\nDatum: 02.05.2025")
        XCTAssertEqual(v.zielPfad.first, "Fahrzeuge")
    }

    func testNieInsArchiv() {
        let v = dok("Archiv alt.pdf", "Archiv")
        XCTAssertNotEqual(v.zielPfad.first, "Archiv")
    }
}

final class AblaufTests: XCTestCase {
    var tmp: URL!
    var home: URL!

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent("kern-\(UUID().uuidString)")
        home = tmp.appendingPathComponent("home")
        try FileManager.default.createDirectory(at: home.appendingPathComponent("Downloads/Eintracht"), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: tmp) }

    func testdatei(_ name: String) -> URL { Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Testdateien")! }

    /// Textleser für Tests: PDFs bekommen festen Text, Word/Excel werden echt gelesen.
    struct TestLeser: Textleser {
        let pdfTexte: [String: String]
        func text(von url: URL) -> String? { pdfTexte[url.lastPathComponent] ?? Grundtextleser().text(von: url) }
    }

    func testWordUndExcelWerdenGelesen() {
        let w = Grundtextleser().text(von: testdatei("Dokument1.docx"))
        XCTAssertTrue(w?.contains("Protokoll der Jahreshauptversammlung") ?? false, w ?? "nil")
        let x = Grundtextleser().text(von: testdatei("Mappe1.xlsx"))
        XCTAssertTrue(x?.contains("Kassenbericht") ?? false, x ?? "nil")
    }

    func testVorschauAusfuehrenDuplikatRueckgaengig() throws {
        let fm = FileManager.default
        let dl = home.appendingPathComponent("Downloads")
        try fm.copyItem(at: testdatei("Dokument1.docx"), to: dl.appendingPathComponent("Dokument1.docx"))
        try fm.copyItem(at: testdatei("Mappe1.xlsx"), to: dl.appendingPathComponent("Eintracht/Mappe1.xlsx"))
        try Data("x".utf8).write(to: dl.appendingPathComponent("IMG_0048.pdf"))
        try Data("y".utf8).write(to: dl.appendingPathComponent("scan_unlesbar.pdf"))
        try Data("z".utf8).write(to: dl.appendingPathComponent("setup.dmg"))

        let ziel = home.appendingPathComponent("Documents/Mein Aufräumer")
        let plan = Aufraeumplan(
            zielBasis: ziel,
            erkennung: Erkennung(struktur: .vorlage(testProfil), eigeneNamen: testProfil.eigeneNamen),
            textleser: TestLeser(pdfTexte: ["IMG_0048.pdf": "Müller Gartenbedarf GmbH\nFirma Max Muster Blumengroßhandel\nRechnung\nRechnungsdatum: 18.12.2026"]),
            suche: Dateisuche(zielOrdner: ziel, home: home, gesperrteWurzeln: [])
        )
        let eintraege = plan.erstelle(freigaben: [Freigabe(pfad: dl.path, mitUnterordnern: true)])
        let rel: (PlanEintrag) -> String = { String($0.ziel.path.dropFirst(ziel.path.count + 1)) }
        let nachName = Dictionary(uniqueKeysWithValues: eintraege.map { ($0.quelle.lastPathComponent, $0) })

        XCTAssertEqual(eintraege.count, 4, "dmg wird nicht einsortiert")
        XCTAssertEqual(rel(nachName["IMG_0048.pdf"]!), "\(testProfil.firma)/Blumengroßhandel/Rechnungen/2026/2026-12-18_Rechnung_Müller-Gartenbedarf-GmbH.pdf")
        XCTAssertEqual(rel(nachName["Dokument1.docx"]!), "\(testProfil.verein)/Protokolle/2024-01-12_Protokoll.docx")
        XCTAssertTrue(rel(nachName["Mappe1.xlsx"]!).hasPrefix("\(testProfil.verein)/Finanzen/2024/"), rel(nachName["Mappe1.xlsx"]!))
        XCTAssertFalse(nachName["scan_unlesbar.pdf"]!.ausgewaehlt, "unsicher → nicht vorgewählt")
        XCTAssertTrue(nachName["scan_unlesbar.pdf"]!.brauchtRueckfrage)

        // Ausführen: nur ausgewählte
        let protokoll = Protokoll(datei: tmp.appendingPathComponent("protokoll.jsonl"))
        let aus = Ausfuehrung(protokoll: protokoll, gesperrteWurzeln: [], home: home)
        let erg = aus.fuehreAus(eintraege)
        XCTAssertEqual(erg.verschoben, 3)
        XCTAssertTrue(erg.fehler.isEmpty)
        XCTAssertTrue(fm.fileExists(atPath: dl.appendingPathComponent("scan_unlesbar.pdf").path), "nicht gewählt → bleibt liegen")
        XCTAssertTrue(fm.fileExists(atPath: dl.appendingPathComponent("setup.dmg").path))

        // Gleiche Datei erneut → Duplikat, wird nicht verschoben
        try fm.copyItem(at: nachName["Dokument1.docx"]!.ziel, to: dl.appendingPathComponent("Dokument1.docx"))
        let zweiter = plan.erstelle(freigaben: [Freigabe(pfad: dl.path, mitUnterordnern: true)])
        XCTAssertNotNil(zweiter.first { $0.quelle.lastPathComponent == "Dokument1.docx" }?.duplikatVon)
        try fm.removeItem(at: dl.appendingPathComponent("Dokument1.docx"))

        // Protokoll überlebt Neustart, Rückgängig stellt alles wieder her
        let neu = Protokoll(datei: protokoll.datei)
        XCTAssertEqual(neu.bewegungen.count, 3)
        let r = Ausfuehrung(protokoll: neu, gesperrteWurzeln: [], home: home).rueckgaengig(lauf: erg.laufId)
        XCTAssertEqual(r.ok, 3)
        XCTAssertTrue(fm.fileExists(atPath: dl.appendingPathComponent("Eintracht/Mappe1.xlsx").path))
        XCTAssertTrue(fm.fileExists(atPath: dl.appendingPathComponent("IMG_0048.pdf").path))
        XCTAssertEqual(Protokoll(datei: protokoll.datei).bewegungen.filter { !$0.rueckgaengig }.count, 0)
    }

    func testEinzelneDateiRueckgaengig() throws {
        let fm = FileManager.default
        let a = home.appendingPathComponent("Downloads/a.txt")
        try Data("a".utf8).write(to: a)
        let p = Protokoll(datei: tmp.appendingPathComponent("p.jsonl"))
        let aus = Ausfuehrung(protokoll: p, gesperrteWurzeln: [], home: home)
        try aus.verschiebe(von: a, nach: home.appendingPathComponent("Documents/x/a.txt"), laufId: UUID())
        XCTAssertFalse(fm.fileExists(atPath: a.path))
        try aus.rueckgaengig(p.bewegungen[0])
        XCTAssertTrue(fm.fileExists(atPath: a.path))
    }

    func testOrdnerAnlegenUndRueckgaengig() throws {
        let p = Protokoll(datei: tmp.appendingPathComponent("p.jsonl"))
        let aus = Ausfuehrung(protokoll: p, gesperrteWurzeln: [], home: home)
        let basis = home.appendingPathComponent("Documents/Mein Aufräumer")
        let n = try aus.legeOrdnerAn(.vorlage(testProfil), in: basis)
        XCTAssertGreaterThan(n, 30)
        XCTAssertTrue(FileManager.default.fileExists(atPath: basis.appendingPathComponent("\(testProfil.firma)/Blumengroßhandel/Rechnungen").path))
        XCTAssertEqual(try aus.legeOrdnerAn(.vorlage(testProfil), in: basis), 0, "vorhandene Ordner bleiben")
        let r = aus.rueckgaengig(lauf: p.bewegungen[0].laufId)
        XCTAssertEqual(r.fehler, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: basis.appendingPathComponent(testProfil.firma).path))
    }

    func testSchutz() {
        let h = URL(fileURLWithPath: "/Users/lars")
        XCTAssertTrue(Schutz.istGeschuetzt(URL(fileURLWithPath: "/System/Library/x"), home: h))
        XCTAssertTrue(Schutz.istGeschuetzt(URL(fileURLWithPath: "/Applications/Safari.app"), home: h))
        XCTAssertTrue(Schutz.istGeschuetzt(URL(fileURLWithPath: "/Users/lars/Library/Preferences/x.plist"), home: h))
        XCTAssertTrue(Schutz.istGeschuetzt(URL(fileURLWithPath: "/Users/lars/geheim.txt"), home: h))
        XCTAssertFalse(Schutz.istGeschuetzt(URL(fileURLWithPath: "/Users/lars/Library/Mobile Documents/com~apple~CloudDocs/a.pdf"), home: h))
        XCTAssertFalse(Schutz.istGeschuetzt(URL(fileURLWithPath: "/Users/lars/Downloads/a.pdf"), home: h))
    }

    func testStrukturBearbeiten() {
        var s = Ordnerstruktur.vorlage(testProfil)
        let firmaId = s.hauptordner(namens: testProfil.firma)!.id
        s.fuegeUnterordnerHinzu(Ordner(name: "Fuhrpark"), in: firmaId)
        XCTAssertTrue(s.allePfade.contains { $0.pfad == [testProfil.firma, "Fuhrpark"] })
        let id = s.allePfade.first { $0.pfad == [testProfil.firma, "Fuhrpark"] }!.id
        s.aendere(id: id) { $0.name = "Fahrzeuge der Firma" }
        XCTAssertEqual(s.pfad(zu: id), [testProfil.firma, "Fahrzeuge der Firma"])
        s.entferne(id: id)
        XCTAssertNil(s.pfad(zu: id))
    }
}
