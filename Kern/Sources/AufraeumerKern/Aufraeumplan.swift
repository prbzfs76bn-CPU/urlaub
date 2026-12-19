import Foundation

/// Eine Zeile der Vorschau.
public struct PlanEintrag: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var quelle: URL
    public var groesse: Int64
    public var vorschlag: Vorschlag
    /// Ordner, in den verschoben wird (Zielbasis + Vorschlagspfad). Vom Benutzer änderbar.
    public var zielOrdner: URL
    /// Neuer Dateiname. Vom Benutzer änderbar.
    public var zielName: String
    /// Häkchen in der Vorschau. Unsichere Vorschläge und Duplikate sind nicht vorgewählt.
    public var ausgewaehlt: Bool
    /// Liegt mit gleichem Inhalt schon am Ziel → wird nicht verschoben.
    public var duplikatVon: URL?

    public var ziel: URL { zielOrdner.appendingPathComponent(zielName) }
    public var brauchtRueckfrage: Bool { vorschlag.sicherheit == .niedrig && duplikatVon == nil }
}

/// Erstellt die Vorschau. Verändert nichts auf der Festplatte.
public struct Aufraeumplan: Sendable {
    public static let regelDateiname = "Aufräumer-Regeln.json"

    public var zielBasis: URL
    public var erkennung: Erkennung
    public var textleser: Textleser
    public var metadaten: Metadatenleser
    public var suche: Dateisuche

    public init(zielBasis: URL, erkennung: Erkennung, textleser: Textleser = Grundtextleser(),
                metadaten: Metadatenleser = KeineMetadaten(), suche: Dateisuche? = nil) {
        self.zielBasis = zielBasis
        self.erkennung = erkennung
        self.textleser = textleser
        self.metadaten = metadaten
        self.suche = suche ?? Dateisuche(zielOrdner: zielBasis)
    }

    public func erstelle(
        freigaben: [Freigabe],
        fortschritt: (Int, URL) -> Void = { _, _ in },
        abbrechen: () -> Bool = { false }
    ) -> [PlanEintrag] {
        var eintraege: [PlanEintrag] = []
        var vergeben = Set<String>()
        var n = 0
        // Lose Dateien direkt im Zielordner (z. B. vom iPhone in iCloud Drive abgelegt) gehören dazu.
        var alle = freigaben
        if !alle.contains(where: { $0.pfad == zielBasis.path }) {
            alle.append(Freigabe(pfad: zielBasis.path, mitUnterordnern: false))
        }

        for f in alle {
            var gefunden: [GefundeneDatei] = []
            suche.durchsuche(f) { gefunden.append($0) }
            for d in gefunden where d.typ.wirdEinsortiert {
                if abbrechen() { return eintraege }
                n += 1
                fortschritt(n, d.url)
                var e = eintrag(fuer: d)
                // Eindeutiger Name (auch zwischen Dateien desselben Laufs)
                if let original = vorhandenesDuplikat(e) {
                    e.duplikatVon = original
                    e.ausgewaehlt = false
                } else {
                    e.zielName = Dateiname.freierName(e.zielName) { kandidat in
                        let pfad = e.zielOrdner.appendingPathComponent(kandidat).path
                        return vergeben.contains(pfad) || FileManager.default.fileExists(atPath: pfad)
                    }
                }
                if e.ziel.standardizedFileURL == d.url.standardizedFileURL { continue } // liegt schon richtig
                vergeben.insert(e.ziel.path)
                eintraege.append(e)
            }
        }
        return eintraege
    }

    func eintrag(fuer d: GefundeneDatei) -> PlanEintrag {
        let ordnerRel = relativerOrdner(d.url, basis: URL(fileURLWithPath: d.freigabe))
        let text = d.typ == .dokument ? textleser.text(von: d.url) : nil
        let aufnahme = (d.typ == .bild || d.typ == .video) ? metadaten.aufnahmedatum(von: d.url) : nil
        let v = erkennung.erkenne(Eingabe(
            name: d.url.lastPathComponent, ordnerRelativ: ordnerRel, typ: d.typ,
            text: text, aufnahmedatum: aufnahme, dateidatum: d.erstellt
        ))
        let ordner = v.zielPfad.reduce(zielBasis) { $0.appendingPathComponent($1, isDirectory: true) }
        return PlanEintrag(
            id: UUID(), quelle: d.url, groesse: d.groesse, vorschlag: v, zielOrdner: ordner,
            zielName: v.neuerName, ausgewaehlt: v.sicherheit != .niedrig, duplikatVon: nil
        )
    }

    func vorhandenesDuplikat(_ e: PlanEintrag) -> URL? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: e.ziel.path), e.ziel.standardizedFileURL != e.quelle.standardizedFileURL else { return nil }
        return fm.contentsEqual(atPath: e.ziel.path, andPath: e.quelle.path) ? e.ziel : nil
    }

    func relativerOrdner(_ url: URL, basis: URL) -> String {
        let p = url.deletingLastPathComponent().standardizedFileURL.path
        let b = basis.standardizedFileURL.path
        guard p.hasPrefix(b) else { return "" }
        return String(p.dropFirst(b.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}
