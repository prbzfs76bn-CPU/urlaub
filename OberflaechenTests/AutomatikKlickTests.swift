import XCTest

/// Schaltet „Automatisch aufräumen“ ein und prüft, dass danach wirklich aufgeräumt wurde.
final class AutomatikKlickTests: XCTestCase {
    let app = XCUIApplication()

    override func setUp() { continueAfterFailure = false }

    func foto(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testAutomatischAufraeumen() {
        app.launchEnvironment["AUFRAEUMER_DEMO"] = "automatik"
        app.launchEnvironment["AUFRAEUMER_SEITE"] = "start"
        app.launch()
        app.activate()
        let schalter = app.descendants(matching: .any)["automatik-schalter"]
        XCTAssertTrue(schalter.waitForExistence(timeout: 120), "Schalter fehlt")
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        // Fotos hier nicht mit aufräumen (der Test-Mac hat keine Fotos-Mediathek)
        let fotos = app.descendants(matching: .any)["fotos-mit"]
        if fotos.exists, (fotos.value as? Int) == 1 || (fotos.value as? String) == "1" { fotos.click() }
        foto("01-vorher")
        schalter.click()
        let ja = app.buttons["Ja, automatisch aufräumen"].firstMatch
        XCTAssertTrue(ja.waitForExistence(timeout: 10), "Rückfrage fehlt")
        foto("02-rueckfrage")
        // Standardknopf der Rückfrage (der Knopf ist auch in der Touch Bar und dort nicht klickbar)
        app.typeKey(.return, modifierFlags: [])
        let ergebnis = app.descendants(matching: .any)["automatik-ergebnis"]
        XCTAssertTrue(ergebnis.waitForExistence(timeout: 180), "kein Ergebnis")
        foto("03-ergebnis")
        let text = [ergebnis.label, ergebnis.value as? String ?? ""].joined(separator: " ")
        XCTAssertTrue(text.contains("einsortiert"), text)
        XCTAssertTrue(text.contains("Papierkorb"), "die doppelte Datei muss in den Papierkorb: \(text)")
    }
}
