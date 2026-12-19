@testable import AufraeumerKern
import Foundation
import XCTest

final class BenutzerTests: XCTestCase {
    func hex(_ d: [UInt8]) -> String { d.map { String(format: "%02x", $0) }.joined() }

    func testSHA256UndPBKDF2Pruefwerte() {
        XCTAssertEqual(hex(Kryptografie.sha256(Array("abc".utf8))), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(hex(Kryptografie.sha256([])), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        let salz = Data("salt".utf8)
        XCTAssertEqual(hex(Array(Kryptografie.pbkdf2(passwort: "password", salz: salz, runden: 1))),
                       "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b")
        XCTAssertEqual(hex(Array(Kryptografie.pbkdf2(passwort: "password", salz: salz, runden: 2))),
                       "ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43")
        XCTAssertEqual(hex(Array(Kryptografie.pbkdf2(passwort: "password", salz: salz, runden: 4096))),
                       "c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a")
    }

    func testBenutzerAnlegenAnmeldenEntfernen() throws {
        let datei = FileManager.default.temporaryDirectory.appendingPathComponent("benutzer-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: datei) }
        let v = Benutzerverwaltung(datei: datei, runden: 500)
        XCTAssertTrue(v.istLeer)
        XCTAssertThrowsError(try v.anlegen(name: "Max", passwort: "kurz")) { XCTAssertEqual($0 as? BenutzerFehler, .passwortZuKurz) }
        try v.anlegen(name: "Max", passwort: "geheim123")
        XCTAssertThrowsError(try v.anlegen(name: " max ", passwort: "anderes123")) { XCTAssertEqual($0 as? BenutzerFehler, .nameVergeben) }
        XCTAssertEqual(try v.anmelden(name: "MAX", passwort: "geheim123").name, "Max")
        XCTAssertThrowsError(try v.anmelden(name: "Max", passwort: "falsch123"))
        XCTAssertThrowsError(try v.anmelden(name: "Erika", passwort: "geheim123"))
        XCTAssertThrowsError(try v.entfernen(name: "Max")) { XCTAssertEqual($0 as? BenutzerFehler, .letzterBenutzer) }

        // Datei enthält kein Passwort im Klartext und wird beim nächsten Start gelesen
        XCTAssertFalse(String(decoding: try Data(contentsOf: datei), as: UTF8.self).contains("geheim123"))
        let neu = Benutzerverwaltung(datei: datei, runden: 500)
        try neu.anlegen(name: "Erika", passwort: "blumen2026")
        try neu.passwortAendern(name: "Max", neu: "neuesPasswort")
        XCTAssertThrowsError(try neu.anmelden(name: "Max", passwort: "geheim123"))
        XCTAssertNoThrow(try neu.anmelden(name: "Max", passwort: "neuesPasswort"))
        try neu.entfernen(name: "Max")
        XCTAssertEqual(neu.benutzer.map(\.name), ["Erika"])
    }

    func testProfilErzeugtStichwoerter() {
        let p = Profil(verein: "Schützenverein Eintracht-Musterdorf e.V.", firma: "Firma Max Muster", inhaber: "Max Muster", zweig: "")
        XCTAssertTrue(p.vereinStichwoerter.contains("eintracht"))
        XCTAssertTrue(p.vereinStichwoerter.contains("musterdorf"))
        XCTAssertFalse(p.vereinStichwoerter.contains("e.v."))
        XCTAssertFalse(p.firmaStichwoerter.contains("max muster"), "Inhabername allein ist kein Firmenmerkmal")
        XCTAssertTrue(p.eigeneNamen.contains("max muster"))
        let s = Ordnerstruktur.vorlage(p)
        XCTAssertNil(s.hauptordner.first { $0.name == "Firma Max Muster" }?.unterordner.first { $0.name.isEmpty })
        XCTAssertEqual(s.hauptordner.first { $0.name == "Firma Max Muster" }?.unterordner.count, 7, "ohne Zweig kein Zusatzordner")
        XCTAssertEqual(Ordnerstruktur.vorlage(testProfil).hauptordner.first { $0.name == "Firma Max Muster" }?.unterordner.count, 8)
    }
}

final class ProfilAendernTests: XCTestCase {
    func testNamenNachtraeglichAendern() {
        var s = Ordnerstruktur.vorlage(.leer)
        let eigener = Ordner(name: "Mein Extra")
        s.fuegeUnterordnerHinzu(eigener, in: s.hauptordner.first { $0.name == "Verein" }!.id)
        s.uebernehme(profil: testProfil, statt: .leer)
        let verein = s.hauptordner.first { $0.name == testProfil.verein }
        XCTAssertNotNil(verein)
        XCTAssertTrue(verein!.unterordner.contains { $0.name == "Mein Extra" }, "eigene Ordner bleiben")
        XCTAssertTrue(verein!.stichwoerter.contains("eintracht"))
        let firma = s.hauptordner.first { $0.name == testProfil.firma }!
        XCTAssertTrue(firma.unterordner.contains { $0.name == "Blumengroßhandel" })
        XCTAssertFalse(firma.stichwoerter.contains("firma"))
        // Erkennung funktioniert danach wie mit der frischen Vorlage
        let e = Erkennung(struktur: s, eigeneNamen: testProfil.eigeneNamen)
        let v = e.erkenne(Eingabe(name: "IMG_0048.pdf", typ: .dokument, text: "Müller Gartenbedarf GmbH\nFirma Max Muster – Blumengroßhandel\nRechnung\nRechnungsdatum: 18.12.2026", dateidatum: Date()))
        XCTAssertEqual(Array(v.zielPfad.prefix(3)), [testProfil.firma, "Blumengroßhandel", "Rechnungen"])
    }
}
