import XCTest

/// Prüft das Anhaken in „Vorschau & Freigabe“ mit den Beispieldateien.
final class AnhakenTests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    func foto(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// „x von y Dateien angehakt“ → y
    func gesamt() -> Int? {
        let t = app.staticTexts.matching(NSPredicate(format: "value CONTAINS 'Dateien angehakt' OR label CONTAINS 'Dateien angehakt'")).firstMatch
        guard t.exists else { return nil }
        let text = (t.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? t.label
        let w = text.split(separator: " ")
        return w.count > 2 ? Int(w[2]) : nil
    }

    /// „x von y Dateien angehakt“ → x
    func angehakt() -> Int? {
        let t = app.staticTexts.matching(NSPredicate(format: "value CONTAINS 'Dateien angehakt' OR label CONTAINS 'Dateien angehakt'")).firstMatch
        guard t.exists else { return nil }
        let text = (t.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? t.label
        return Int(text.split(separator: " ").first ?? "")
    }

    func erwarte(_ n: Int, _ schritt: String) {
        let ende = Date().addingTimeInterval(6)
        while angehakt() != n && Date() < ende { RunLoop.current.run(until: Date().addingTimeInterval(0.3)) }
        foto(schritt)
        XCTAssertEqual(angehakt(), n, schritt)
    }

    func testAnhakenInDerVorschau() {
        app.launchEnvironment["AUFRAEUMER_DEMO"] = "anhaken"
        app.launchEnvironment["AUFRAEUMER_SEITE"] = "vorschau"
        app.launch()
        app.activate()
        let knopf = app.buttons.matching(NSPredicate(format: "label CONTAINS 'jetzt einsortieren'")).firstMatch
        XCTAssertTrue(knopf.waitForExistence(timeout: 120), "Vorschau erscheint nicht")
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        guard let start = angehakt() else { foto("kein-zaehler"); return XCTFail("Zähler fehlt") }
        foto("01-start-\(start)")

        let haken = app.checkBoxes
        XCTAssertGreaterThan(haken.count, 0, "keine Häkchen gefunden")
        haken.element(boundBy: 0).click()
        erwarte(start - 1, "02-ersten-abgehakt")
        haken.element(boundBy: 0).click()
        erwarte(start, "03-ersten-wieder-angehakt")
        haken.element(boundBy: 2).click()
        erwarte(start - 1, "04-dritten-abgehakt")

        app.buttons["keine-auswaehlen"].click()
        erwarte(0, "05-keine")
        haken.element(boundBy: 1).click()
        erwarte(1, "06-einen-angehakt")
        app.buttons["alle-auswaehlen"].click()
        erwarte(gesamt() ?? -1, "07-alle")
    }
}
