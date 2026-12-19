@testable import AufraeumerKern
import Foundation
import XCTest

final class SpeicherTests: XCTestCase {
    var tmp: URL!
    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent("speicher-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: tmp) }

    func schreibe(_ pfad: String, bytes: Int, alter: TimeInterval = 0) throws -> URL {
        let u = tmp.appendingPathComponent(pfad)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(count: bytes).write(to: u)
        if alter > 0 { try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-alter)], ofItemAtPath: u.path) }
        return u
    }

    func testOrdnergroessenSortiert() throws {
        _ = try schreibe("Klein/a.bin", bytes: 10_000)
        _ = try schreibe("Gross/b.bin", bytes: 500_000)
        _ = try schreibe("Gross/Unter/c.bin", bytes: 500_000)
        let l = Speicher.groessteUnterordner(in: tmp)
        XCTAssertEqual(l.map { $0.url.lastPathComponent }, ["Gross", "Klein"])
        XCTAssertGreaterThanOrEqual(l[0].groesse, 1_000_000)
    }

    func testGrosseDateienUndInstaller() throws {
        _ = try schreibe("Downloads/neu.dmg", bytes: 1000)
        _ = try schreibe("Downloads/alt.pkg", bytes: 2000, alter: 40 * 86_400)
        _ = try schreibe("Downloads/film.mov", bytes: 3_000_000)
        let inst = Speicher.alteInstaller(in: [tmp.appendingPathComponent("Downloads")], alterTage: 14)
        XCTAssertEqual(inst.map { $0.url.lastPathComponent }, ["alt.pkg"])
        let gross = Speicher.grosseDateien(in: [Freigabe(pfad: tmp.path, mitUnterordnern: false)], abMB: 2,
                                           suche: Dateisuche(maxTiefe: 5, home: tmp, gesperrteWurzeln: []))
        XCTAssertEqual(gross.map { $0.url.lastPathComponent }, ["film.mov"])
    }

    func prog(_ name: String, id: String?, genutzt: Int?, hinzu: Int? = 800, groesse: Int64 = 100) -> Programm {
        let jetzt = Date()
        return Programm(url: URL(fileURLWithPath: "/Applications/\(name).app"), name: name, bundleId: id, groesse: groesse,
                        zuletztGenutzt: genutzt.map { jetzt.addingTimeInterval(-Double($0) * 86_400) },
                        hinzugefuegt: hinzu.map { jetzt.addingTimeInterval(-Double($0) * 86_400) })
    }

    func testEmpfehlungen() {
        let alle = [
            prog("Alt", id: "de.x.alt", genutzt: 500, groesse: 900),
            prog("Neu", id: "de.x.neu", genutzt: 3),
            prog("Safari", id: "com.apple.Safari", genutzt: 900),
            prog("Behalten", id: "de.x.behalten", genutzt: 700),
            prog("Laeuft", id: "de.x.laeuft", genutzt: 700),
            prog("NieGeoeffnet", id: "de.x.nie", genutzt: nil, hinzu: 400, groesse: 50),
        ]
        let (e, warnung) = Programme.empfehlungen(alle, unbenutztTage: 365, behalten: ["Behalten"],
                                                  laufend: ["/Applications/Laeuft.app/Contents/MacOS/Laeuft"])
        XCTAssertNil(warnung)
        XCTAssertEqual(e.map { $0.programm.name }, ["Alt", "NieGeoeffnet"])
        XCTAssertTrue(e[1].grund.contains("nie geöffnet"))
    }

    func testOhneSpotlightDatenKeineEmpfehlung() {
        let alle = (1...5).map { prog("P\($0)", id: "de.p\($0)", genutzt: $0 == 1 ? 900 : nil) }
        let (e, warnung) = Programme.empfehlungen(alle)
        XCTAssertTrue(e.isEmpty)
        XCTAssertNotNil(warnung)
    }

    func testResteNurExakt() throws {
        let home = tmp!
        for p in ["Library/Application Support/de.x.alt", "Library/Preferences/de.x.alt.plist",
                  "Library/Caches/de.x.alt", "Library/Caches/de.x.alternativ", "Library/Application Support/Alt"] {
            try FileManager.default.createDirectory(at: home.appendingPathComponent(p), withIntermediateDirectories: true)
        }
        let r = Programme.reste(von: prog("Alt", id: "de.x.alt", genutzt: 500), home: home)
        XCTAssertEqual(Set(r.map { $0.path.replacingOccurrences(of: home.path + "/", with: "") }),
                       ["Library/Application Support/de.x.alt", "Library/Preferences/de.x.alt.plist",
                        "Library/Caches/de.x.alt", "Library/Application Support/Alt"])
        XCTAssertTrue(r.allSatisfy { Programme.istErlaubterRest($0, home: home) })
        XCTAssertFalse(Programme.istErlaubterRest(home.appendingPathComponent("Library/Preferences"), home: home))
        XCTAssertFalse(Programme.istErlaubterRest(home.appendingPathComponent("Documents/x"), home: home))
    }
}

final class PapierkorbPruefungTests: XCTestCase {
    func testPapierkorbRegeln() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("pk-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let fm = FileManager.default
        func app(_ name: String, id: String) throws -> URL {
            let u = home.appendingPathComponent("Applications/\(name).app/Contents")
            try fm.createDirectory(at: u, withIntermediateDirectories: true)
            let d = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": id], format: .xml, options: 0)
            try d.write(to: u.appendingPathComponent("Info.plist"))
            return u.deletingLastPathComponent()
        }
        let a = Ausfuehrung(protokoll: Protokoll(datei: home.appendingPathComponent("p.jsonl")), gesperrteWurzeln: [], home: home)
        XCTAssertNoThrow(try a.pruefeFuerPapierkorb(try app("Fremd", id: "de.x.fremd")))
        XCTAssertThrowsError(try a.pruefeFuerPapierkorb(try app("Pages", id: "com.apple.iWork.Pages")))
        XCTAssertNoThrow(try a.pruefeFuerPapierkorb(home.appendingPathComponent("Library/Caches/de.x.fremd")))
        XCTAssertThrowsError(try a.pruefeFuerPapierkorb(home.appendingPathComponent("Library/Keychains/login.keychain-db")))
        XCTAssertThrowsError(try a.pruefeFuerPapierkorb(home.appendingPathComponent("Library/Caches")))
        XCTAssertThrowsError(try a.pruefeFuerPapierkorb(home.appendingPathComponent("geheim.txt")))
    }
}
