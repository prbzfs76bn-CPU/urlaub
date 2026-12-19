import Foundation

/// Wie sicher die Zuordnung ist. Bei „niedrig“ fragt die App nach und wählt die Datei nicht vor.
public enum Sicherheit: Int, Codable, Comparable, Sendable, CaseIterable {
    case niedrig = 0, mittel = 1, hoch = 2
    public static func < (a: Sicherheit, b: Sicherheit) -> Bool { a.rawValue < b.rawValue }
    public var bezeichnung: String {
        switch self {
        case .niedrig: "unsicher – bitte prüfen"
        case .mittel: "wahrscheinlich"
        case .hoch: "sicher"
        }
    }
}

public enum Datumsquelle: String, Codable, Sendable {
    case inhaltBeschriftet, inhalt, aufnahme, dateiname, dateidatum

    public var bezeichnung: String {
        switch self {
        case .inhaltBeschriftet: "aus dem Dokument (Rechnungs-/Belegdatum)"
        case .inhalt: "aus dem Dokumenttext"
        case .aufnahme: "Aufnahmedatum der Kamera"
        case .dateiname: "aus dem Dateinamen"
        case .dateidatum: "Erstellungsdatum der Datei (nicht aus dem Inhalt)"
        }
    }
}

/// Alles, was über eine Datei bekannt ist.
public struct Eingabe: Sendable {
    public var name: String
    /// Ordnerpfad unterhalb des freigegebenen Ordners, z. B. „Schützenfest 2024/Umzug“.
    public var ordnerRelativ: String
    public var typ: Dateityp
    /// Ausgelesener Text (PDF, Scan, Word, Excel). nil = nicht lesbar oder kein Dokument.
    public var text: String?
    public var aufnahmedatum: Date?
    public var dateidatum: Date

    public init(name: String, ordnerRelativ: String = "", typ: Dateityp, text: String? = nil, aufnahmedatum: Date? = nil, dateidatum: Date) {
        self.name = name
        self.ordnerRelativ = ordnerRelativ
        self.typ = typ
        self.text = text
        self.aufnahmedatum = aufnahmedatum
        self.dateidatum = dateidatum
    }
}

/// Der Vorschlag für eine Datei. Wird erst nach Bestätigung ausgeführt.
public struct Vorschlag: Codable, Hashable, Sendable {
    /// Zielordner als Namenspfad, inklusive Jahresordner, z. B. ["Firma", "Rechnungen", "2026"].
    public var zielPfad: [String]
    public var zielOrdnerId: UUID?
    public var neuerName: String
    public var art: Dokumentart
    public var datum: Date
    public var datumsquelle: Datumsquelle
    public var absender: String?
    public var gruende: [String]
    public var sicherheit: Sicherheit
}

/// Ordnet Dateien der Ordnerstruktur zu. Benutzt nur Angaben, die tatsächlich in Datei, Name oder Ordner stehen.
public struct Erkennung: Sendable {
    public var struktur: Ordnerstruktur
    public var eigeneNamen: [String]

    public init(struktur: Ordnerstruktur, eigeneNamen: [String] = Profil.leer.eigeneNamen) {
        self.struktur = struktur
        self.eigeneNamen = eigeneNamen
    }

    public func erkenne(_ e: Eingabe) -> Vorschlag {
        var gruende: [String] = []
        let textN = e.text.map(Textanalyse.normalisiere)
        let nameN = Textanalyse.normalisiere((e.name as NSString).deletingPathExtension)
        let ordnerN = Textanalyse.normalisiere(e.ordnerRelativ)
        let istMedium = e.typ == .bild || e.typ == .video
        let textLesbar = (textN?.count ?? 0) >= 20

        // 1. Art
        var art: Dokumentart = .sonstiges
        var artAusInhalt = false
        if e.typ == .bild { art = .foto } else if e.typ == .video { art = .video } else {
            if let t = textN, let a = Dokumentart.erkennungsreihenfolge.first(where: { !Textanalyse.treffer(t, $0.merkmale, schonNormalisiert: true).isEmpty }) {
                art = a
                artAusInhalt = true
                let wort = Textanalyse.treffer(t, a.merkmale, schonNormalisiert: true).first ?? ""
                gruende.append("Inhalt enthält „\(wort)“ → \(a.bezeichnung)")
            } else if let a = Dokumentart.erkennungsreihenfolge.first(where: { !Textanalyse.treffer(nameN, $0.merkmale, schonNormalisiert: true).isEmpty }) {
                art = a
                gruende.append("Dateiname deutet auf \(a.bezeichnung)")
            }
        }

        // 2. Datum
        let (datum, datumsquelle) = bestimmeDatum(e, istMedium: istMedium)
        gruende.append("Datum \(Self.anzeigeDatum(datum)): \(datumsquelle.bezeichnung)")

        // 3. Hauptordner
        var hauptGrund = ""
        var stichwortTreffer = false
        var unentschieden = false
        let kandidaten = struktur.hauptordner.filter { !$0.nurNachRueckfrage }
        let bewertet: [(Ordner, Int, String)] = kandidaten.compactMap { o in
            var punkte = 0
            var grund = ""
            let tName = Textanalyse.treffer(nameN, o.stichwoerter, schonNormalisiert: true)
            let tOrdner = Textanalyse.treffer(ordnerN, o.stichwoerter, schonNormalisiert: true)
            let tText = textN.map { Textanalyse.treffer($0, o.stichwoerter, schonNormalisiert: true) } ?? []
            punkte += tName.count * 3 + tOrdner.count * 3 + min(tText.count, 5) * 2
            if let w = tName.first { grund = "Dateiname „\(w)“" } else if let w = tOrdner.first { grund = "Ordner „\(w)“" } else if let w = tText.first { grund = "Inhalt „\(w)“" }
            return punkte > 0 ? (o, punkte, grund) : nil
        }.sorted { ($0.0.rang, $0.1) > ($1.0.rang, $1.1) }

        var haupt: Ordner
        if let erster = bewertet.first {
            haupt = erster.0
            hauptGrund = "\(erster.2) → \(haupt.name)"
            stichwortTreffer = true
            if bewertet.count > 1, bewertet[1].0.rang == erster.0.rang, bewertet[1].1 == erster.1 {
                unentschieden = true
                gruende.append("Passt gleich gut zu „\(bewertet[1].0.name)“")
            }
        } else if istMedium, let f = struktur.hauptordner(namens: struktur.fotoHauptordner) {
            haupt = f
            hauptGrund = "Foto/Video ohne Vereins- oder Firmenbezug → \(f.name)"
        } else if let f = kandidaten.filter({ $0.rang < 30 && $0.name != struktur.fotoHauptordner })
            .sorted(by: { $0.rang > $1.rang })
            .first(where: { o in o.unterordner.contains { $0.arten.contains(art) } }) {
            haupt = f
            hauptGrund = "Kein Bezug zu Verein oder Firma, \(art.bezeichnung) → \(f.name)"
        } else {
            haupt = struktur.hauptordner(namens: struktur.standardHauptordner) ?? kandidaten.first ?? Ordner(name: "Privat")
            hauptGrund = "Kein Hinweis gefunden → \(haupt.name)"
        }
        gruende.insert(hauptGrund, at: 0)

        // 4. Unterordner (beliebig tief, z. B. Firma › Geschäftszweig › Rechnungen)
        var pfad = [haupt.name]
        var ziel = haupt
        while let (sub, grund) = besterUnterordner(in: ziel, art: art, nameN: nameN, ordnerN: ordnerN, textN: textN) {
            pfad.append(sub.name)
            ziel = sub
            gruende.append(grund)
        }
        let jahr = String(Textanalyse.kalender.component(.year, from: datum))
        if ziel.jahresordner || ziel.name == struktur.fotoHauptordner { pfad.append(jahr) }
        if ziel.name == struktur.fotoHauptordner { pfad.append(Dateiname.monat(datum)) }

        // 5. Absender und Name
        let absender = (e.typ == .dokument && art != .sonstiges) ? e.text.flatMap { Textanalyse.absender($0, eigeneNamen: eigeneNamen) } : nil
        if let a = absender { gruende.append("Absender laut Dokument: \(a)") }
        let neuerName = Dateiname.neuerName(original: e.name, art: art, datum: datum, datumsquelle: datumsquelle, absender: absender, istMedium: istMedium)

        // 6. Sicherheit
        var sicherheit: Sicherheit = .mittel
        let datumBelegt = datumsquelle != .dateidatum
        if istMedium {
            sicherheit = datumBelegt && !unentschieden ? .hoch : .mittel
        } else if !textLesbar && !stichwortTreffer {
            sicherheit = .niedrig
            gruende.append("Inhalt nicht lesbar und kein Hinweis im Namen")
        } else if unentschieden {
            sicherheit = .niedrig
        } else if !stichwortTreffer && art == .sonstiges {
            sicherheit = .niedrig
        } else if stichwortTreffer && artAusInhalt && datumBelegt {
            sicherheit = .hoch
        }

        return Vorschlag(
            zielPfad: pfad, zielOrdnerId: ziel.id, neuerName: neuerName, art: art, datum: datum,
            datumsquelle: datumsquelle, absender: absender, gruende: gruende, sicherheit: sicherheit
        )
    }

    func bestimmeDatum(_ e: Eingabe, istMedium: Bool) -> (Date, Datumsquelle) {
        if istMedium {
            if let d = e.aufnahmedatum { return (d, .aufnahme) }
            if let d = Textanalyse.datumAusName(e.name) { return (d, .dateiname) }
            return (e.dateidatum, .dateidatum)
        }
        let textDatum = e.text.flatMap(Textanalyse.datumAusText)
        if case let .beschriftet(d) = textDatum { return (d, .inhaltBeschriftet) }
        if let d = Textanalyse.datumAusName(e.name) { return (d, .dateiname) }
        if case let .irgendwo(d) = textDatum { return (d, .inhalt) }
        return (e.dateidatum, .dateidatum)
    }

    func besterUnterordner(in o: Ordner, art: Dokumentart, nameN: String, ordnerN: String, textN: String?) -> (Ordner, String)? {
        var bester: (Ordner, Int, String)?
        for sub in o.unterordner {
            var punkte = 0
            var grund = ""
            if let w = Textanalyse.treffer(nameN, sub.stichwoerter, schonNormalisiert: true).first { punkte += 3; grund = "Dateiname „\(w)“" }
            if let w = Textanalyse.treffer(ordnerN, sub.stichwoerter, schonNormalisiert: true).first { punkte += 3; if grund.isEmpty { grund = "Ordner „\(w)“" } }
            if let t = textN {
                let tt = Textanalyse.treffer(t, sub.stichwoerter, schonNormalisiert: true)
                // Bereichsordner (mit eigenen Unterordnern, z. B. ein Geschäftszweig) zählen Inhaltstreffer doppelt,
                // bei Endordnern (Kunden, Rechnungen …) entscheidet vor allem die Dokumentart.
                punkte += min(tt.count, 3) * (sub.unterordner.isEmpty ? 1 : 2)
                if grund.isEmpty, let w = tt.first { grund = "Inhalt „\(w)“" }
            }
            // Unterordner mit eigenen Unterordnern (z. B. ein Geschäftszweig) nur über Stichwörter
            if sub.arten.contains(art) { punkte += 3; if grund.isEmpty { grund = art.bezeichnung } }
            if punkte > 0, punkte > (bester?.1 ?? 0) { bester = (sub, punkte, "\(grund) → \(sub.name)") }
        }
        return bester.map { ($0.0, $0.2) }
    }

    static func anzeigeDatum(_ d: Date) -> String {
        let c = Textanalyse.kalender.dateComponents([.year, .month, .day], from: d)
        return String(format: "%02d.%02d.%04d", c.day ?? 0, c.month ?? 0, c.year ?? 0)
    }
}
