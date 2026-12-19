@testable import AufraeumerKern
import Foundation
import XCTest

final class FotoTests: XCTestCase {
    let start = Textanalyse.gueltig(2025, 8, 14)!.addingTimeInterval(10 * 3600)

    func foto(_ id: String, s: TimeInterval, m: [Float]? = nil, schaerfe: Double? = 100, screenshot: Bool = false,
              fav: Bool = false, b: Int = 4032, h: Int = 3024, ort: String? = nil) -> FotoInfo {
        FotoInfo(id: id, datum: start.addingTimeInterval(s), breite: b, hoehe: h, istScreenshot: screenshot,
                 istFavorit: fav, ort: ort, merkmale: m, schaerfe: schaerfe)
    }

    func testDoppeltAehnlichUndBestes() {
        let a: [Float] = [1, 0, 0, 0], fastA: [Float] = [0.98, 0.05, 0, 0], aeh: [Float] = [0.8, 0.3, 0, 0], anders: [Float] = [0, 1, 0, 0]
        let fotos = [
            foto("1", s: 0, m: a, schaerfe: 80),
            foto("2", s: 2, m: fastA, schaerfe: 150),       // doppelt zu 1, schärfer
            foto("3", s: 30, m: aeh),
            foto("4", s: 40, m: aeh),
            foto("5", s: 50, m: anders),
            foto("6", s: 5000, m: a),                       // gleiches Motiv, aber viel später: nicht doppelt
        ]
        let g = Fotoanalyse().analysiere(fotos)
        let doppelt = g.filter { $0.art == .doppelt }
        XCTAssertEqual(doppelt.map(\.fotos), [["1", "2"]])
        XCTAssertEqual(doppelt.first?.bestes, "2")
        let aehnlich = g.filter { $0.art == .aehnlich }
        XCTAssertEqual(aehnlich.count, 1)
        XCTAssertTrue(aehnlich[0].fotos.contains("3") && aehnlich[0].fotos.contains("4"))
        XCTAssertFalse(g.flatMap(\.fotos).contains("6") && g.contains { $0.art == .doppelt && $0.fotos.contains("6") })
    }

    func testFavoritIstBestesUndNieUnscharf() {
        let a: [Float] = [1, 0]
        let g = Fotoanalyse().analysiere([foto("1", s: 0, m: a, schaerfe: 500), foto("2", s: 1, m: a, schaerfe: 5, fav: true),
                                          foto("3", s: 9000, schaerfe: 3)])
        XCTAssertEqual(g.first { $0.art == .doppelt }?.bestes, "2")
        XCTAssertEqual(g.first { $0.art == .unscharf }?.fotos, ["3"])
    }

    func testScreenshotsUndVideos() {
        var v = FotoInfo(id: "v", datum: start, breite: 3840, hoehe: 2160, istVideo: true, dauer: 120)
        let kurz = FotoInfo(id: "k", datum: start, breite: 1920, hoehe: 1080, istVideo: true, dauer: 10)
        let g = Fotoanalyse().analysiere([foto("s", s: 0, screenshot: true), v, kurz])
        XCTAssertEqual(g.first { $0.art == .screenshots }?.fotos, ["s"])
        XCTAssertEqual(g.first { $0.art == .grosseVideos }?.fotos, ["v"])
        v.dauer = 10
        XCTAssertNil(Fotoanalyse().analysiere([v]).first { $0.art == .grosseVideos })
    }

    func testEreignisseUndAlbumname() {
        var fotos: [FotoInfo] = []
        for i in 0..<20 { fotos.append(foto("t\(i)", s: Double(i) * 3600 * 2, ort: "Hamburg")) }   // 14. 10 Uhr bis 16. 0 Uhr
        for i in 0..<5 { fotos.append(foto("x\(i)", s: 30 * 86_400 + Double(i) * 60)) }          // zu wenige
        let e = Fotoanalyse().analysiere(fotos).filter { $0.art == .ereignis }
        XCTAssertEqual(e.count, 1)
        XCTAssertEqual(e[0].fotos.count, 20)
        XCTAssertEqual(e[0].titel, "2025-08-14 bis 16. August 2025 Hamburg")
    }

    func testSchaerfe() {
        let b = 32, h = 32
        let glatt = [UInt8](repeating: 128, count: b * h)
        var kanten = glatt
        for y in 0..<h { for x in 0..<b where (x / 2 + y / 2) % 2 == 0 { kanten[y * b + x] = 255 } }
        XCTAssertEqual(Fotoanalyse.schaerfe(grau: glatt, breite: b, hoehe: h), 0, accuracy: 0.001)
        XCTAssertGreaterThan(Fotoanalyse.schaerfe(grau: kanten, breite: b, hoehe: h), 1000)
    }
}
