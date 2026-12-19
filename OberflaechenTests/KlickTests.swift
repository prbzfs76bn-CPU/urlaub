import XCTest

/// Klickt die Mac-App so durch, wie es ein Mensch tut: einrichten, Benutzer anlegen,
/// Ordner freigeben – und danach jeden Menüpunkt anklicken.
final class KlickTests: XCTestCase {
    let app = XCUIApplication()
    let bilder = URL(fileURLWithPath: "/tmp/aufraeumer-klicktest", isDirectory: true)

    override func setUp() {
        continueAfterFailure = false
        try? FileManager.default.createDirectory(at: bilder, withIntermediateDirectories: true)
    }

    func foto(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? png.write(to: bilder.appendingPathComponent("\(name).png"))
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func tippe(_ feld: XCUIElement, _ text: String) {
        XCTAssertTrue(feld.waitForExistence(timeout: 10), "Eingabefeld fehlt")
        feld.click()
        feld.typeText(text)
    }

    /// Menüpunkt in der Seitenleiste anklicken.
    func menue(_ titel: String) {
        let knopf = app.descendants(matching: .any)["menue-\(titel)"]
        if knopf.exists {
            knopf.click()
        } else {
            app.outlines.firstMatch.staticTexts[titel].firstMatch.click()
        }
    }

    /// Ist gerade die Seite mit dieser Überschrift zu sehen?
    func seiteIst(_ titel: String, _ schritt: String) {
        let ende = Date().addingTimeInterval(8)
        var ok = false
        repeat {
            let kopf = app.staticTexts["seitentitel"]
            if kopf.exists {
                ok = kopf.label == titel || (kopf.value as? String) == titel
            } else if titel == "Mein digitaler Aufräumer" {
                ok = app.staticTexts["Alles wird einsortiert in:"].exists
            } else {
                ok = app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", titel, titel)).count >= 2
            }
            if ok { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        } while Date() < ende
        foto(schritt)
        XCTAssertTrue(ok, "Nach dem Klick auf „\(titel)“ ist die Seite nicht zu sehen (\(schritt)).")
    }

    func testErsterStartUndAlleMenuepunkte() {
        app.launch()
        app.activate()

        // Einrichtung, Schritt 1: Namen
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 20))
        tippe(app.textFields.element(boundBy: 0), "Testverein e.V.")
        tippe(app.textFields.element(boundBy: 1), "Firma Test")
        app.buttons["Weiter"].click()

        // Schritt 2: Benutzer
        XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 10))
        tippe(app.textFields.element(boundBy: 0), "Max")
        tippe(app.secureTextFields.element(boundBy: 0), "test1234")
        tippe(app.secureTextFields.element(boundBy: 1), "test1234")
        app.buttons["Benutzer anlegen und starten"].click()
        // Das Passwort wird absichtlich langsam geprüft (in der Testversion noch langsamer)
        let weg = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.secureTextFields.firstMatch)
        wait(for: [weg], timeout: 180)
        seiteIst("Mein digitaler Aufräumer", "01-uebersicht")

        // Ordner freigeben
        menue("Ordner freigeben")
        seiteIst("Ordner freigeben", "02-freigaben")
        let freigeben = app.buttons["Freigeben"].firstMatch
        XCTAssertTrue(freigeben.waitForExistence(timeout: 5))
        freigeben.click()
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        foto("03-nach-freigabe")

        // Danach muss jeder Menüpunkt weiter funktionieren
        for (titel, nr) in [("Ordnerstruktur", "04"), ("Übersicht", "05"), ("Protokoll", "06"), ("Benutzer & Namen", "07"),
                            ("Speicher & Programme", "08"), ("Vorschau & Freigabe", "09"), ("Ordner freigeben", "10")] {
            menue(titel)
            seiteIst(titel == "Übersicht" ? "Mein digitaler Aufräumer" : titel, "\(nr)-\(titel)")
        }

        // Neuer Knopf „Weiter“ auf der Freigabe-Seite (falls vorhanden)
        let weiter = app.buttons["weiter-untersuchen"]
        if weiter.exists {
            weiter.click()
            seiteIst("Mein digitaler Aufräumer", "11-weiter")
        }
    }
}
