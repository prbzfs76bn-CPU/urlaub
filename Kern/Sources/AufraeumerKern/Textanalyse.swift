import Foundation

/// Textwerkzeuge: Vergleichen, Datum und Absender finden, Fakten gegenprüfen.
public enum Textanalyse {
    /// Kleinschreibung, Umlaute vereinheitlicht (ä→ae, ß→ss), Trennzeichen zu Leerzeichen.
    public static func normalisiere(_ s: String) -> String {
        var t = s.lowercased()
        for (a, b) in [("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        t = t.replacingOccurrences(of: "[_\\-./\\\\]+", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return t
    }

    /// Kommt `wort` als Wortanfang in `text` vor? („schützen“ passt in „Schützenfest“,
    /// aber „kasse“ nicht in „Krankenkasse“.) Beide Seiten werden normalisiert.
    public static func enthaeltWort(_ text: String, _ wort: String, schonNormalisiert: Bool = false) -> Bool {
        let hay = schonNormalisiert ? text : normalisiere(text)
        let w = normalisiere(wort).trimmingCharacters(in: .whitespaces)
        guard !w.isEmpty else { return false }
        var suchBereich = hay.startIndex..<hay.endIndex
        while let r = hay.range(of: w, range: suchBereich) {
            if r.lowerBound == hay.startIndex || !hay[hay.index(before: r.lowerBound)].isLetter { return true }
            suchBereich = hay.index(after: r.lowerBound)..<hay.endIndex
        }
        return false
    }

    /// Alle Wörter der Liste, die im Text vorkommen.
    public static func treffer(_ text: String, _ woerter: [String], schonNormalisiert: Bool = false) -> [String] {
        let hay = schonNormalisiert ? text : normalisiere(text)
        var gesehen = Set<String>()
        return woerter.filter { w in
            let n = normalisiere(w)
            guard !gesehen.contains(n), enthaeltWort(hay, w, schonNormalisiert: true) else { return false }
            gesehen.insert(n)
            return true
        }
    }

    // MARK: - Datum

    static let monate: [String: Int] = [
        "januar": 1, "january": 1, "jan": 1, "februar": 2, "february": 2, "feb": 2, "märz": 3, "maerz": 3, "march": 3, "mär": 3, "mar": 3,
        "april": 4, "apr": 4, "mai": 5, "may": 5, "juni": 6, "june": 6, "jun": 6, "juli": 7, "july": 7, "jul": 7, "august": 8, "aug": 8,
        "september": 9, "sept": 9, "sep": 9, "oktober": 10, "october": 10, "okt": 10, "oct": 10, "november": 11, "nov": 11,
        "dezember": 12, "december": 12, "dez": 12, "dec": 12,
    ]

    public static let kalender: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone.current
        return c
    }()

    static func gueltig(_ j: Int, _ m: Int, _ t: Int, h: Int = 0, min: Int = 0, s: Int = 0) -> Date? {
        guard (1990...2100).contains(j), (1...12).contains(m), (1...31).contains(t) else { return nil }
        let dc = DateComponents(year: j, month: m, day: t, hour: h, minute: min, second: s)
        guard let d = kalender.date(from: dc), kalender.component(.month, from: d) == m else { return nil }
        return d
    }

    static func gruppen(_ s: String, _ muster: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: muster, options: [.caseInsensitive]),
              let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            guard let r = Range(m.range(at: i), in: s) else { return "" }
            return String(s[r])
        }
    }

    /// Datum im Dateinamen: IMG_20230514_101530.jpg, 2023-05-14 Foto.jpg, Rechnung 14.05.2023.pdf
    public static func datumAusName(_ name: String) -> Date? {
        let base = (name as NSString).lastPathComponent
        if let g = gruppen(base, "(?<!\\d)(19\\d{2}|20\\d{2})[-_.]?(\\d{2})[-_.]?(\\d{2})(?:[ _\\-T]?(\\d{2})[-_.:]?(\\d{2})[-_.:]?(\\d{2}))?(?!\\d)"),
           let d = gueltig(Int(g[1])!, Int(g[2])!, Int(g[3])!, h: Int(g[4]) ?? 0, min: Int(g[5]) ?? 0, s: Int(g[6]) ?? 0) {
            return d
        }
        if let g = gruppen(base, "(?<!\\d)(\\d{1,2})\\.(\\d{1,2})\\.(\\d{4})(?!\\d)") {
            return gueltig(Int(g[3])!, Int(g[2])!, Int(g[1])!)
        }
        return nil
    }

    static func ersteDatumsangabe(_ s: String) -> Date? {
        if let g = gruppen(s, "(?<!\\d)(\\d{1,2})\\.\\s?(\\d{1,2})\\.\\s?(\\d{4}|\\d{2})(?!\\d)|(?<!\\d)(\\d{4})-(\\d{2})-(\\d{2})(?!\\d)") {
            if !g[4].isEmpty { return gueltig(Int(g[4])!, Int(g[5])!, Int(g[6])!) }
            var j = Int(g[3])!
            if j < 100 { j += 2000 }
            return gueltig(j, Int(g[2])!, Int(g[1])!)
        }
        if let g = gruppen(s, "(?<!\\d)(\\d{1,2})\\.?\\s+([a-zäöü]+)\\.?\\s+(\\d{4})"), let m = monate[g[2].lowercased()] {
            return gueltig(Int(g[3])!, m, Int(g[1])!)
        }
        return nil
    }

    public enum TextDatum: Equatable, Sendable {
        case beschriftet(Date)   // nach „Rechnungsdatum:“, „Datum:“ …
        case irgendwo(Date)      // erstes Datum im Text
    }

    static let datumsBeschriftungen = ["rechnungsdatum", "belegdatum", "ausstellungsdatum", "invoice date", "bescheiddatum", "datum", "date", "vom"]

    /// Datum aus dem Dokumenttext. Bevorzugt Angaben direkt nach einer Beschriftung.
    public static func datumAusText(_ text: String) -> TextDatum? {
        let t = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        for b in datumsBeschriftungen {
            if let g = gruppen(t, "\\b\(b)\\s*:?\\s*(.{0,30})"), let d = ersteDatumsangabe(g[1]) {
                return .beschriftet(d)
            }
        }
        if let d = ersteDatumsangabe(t) { return .irgendwo(d) }
        return nil
    }

    // MARK: - Absender

    static let firmenzusatz = "\\b(gmbh|ag|kg|ohg|ug|gbr|e\\.\\s?k\\.?|e\\.\\s?v\\.?|mbh|se|ltd|inc|llc)\\b"

    /// Absender aus den ersten Zeilen (Zeile mit GmbH, AG, e.V. …). Eigene Namen (Verein, Firma)
    /// werden übersprungen, weil sie meist der Empfänger sind. Ergebnis steht garantiert wörtlich im Text.
    public static func absender(_ text: String, eigeneNamen: [String]) -> String? {
        let zeilen = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .prefix(30)
        for zeile in zeilen {
            guard gruppen(zeile, firmenzusatz) != nil else { continue }
            if eigeneNamen.contains(where: { enthaeltWort(zeile, $0) }) { continue }
            // Adressteile abschneiden: „Müller GmbH · Hauptstr. 1“ → „Müller GmbH“
            var kandidat = zeile
            for trenner in [" · ", " | ", " – ", " - ", ", ", "\t"] {
                if let r = kandidat.range(of: trenner) {
                    let links = String(kandidat[..<r.lowerBound])
                    if gruppen(links, firmenzusatz) != nil { kandidat = links }
                }
            }
            kandidat = kandidat.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters.subtracting(CharacterSet(charactersIn: "."))))
            if kandidat.count >= 3, kandidat.count <= 50, !kandidat.contains("@") { return kandidat }
        }
        return nil
    }

    // MARK: - Faktenprüfung

    /// Steht der Wert wörtlich (normalisiert) im Text? Pflicht für alles, was in Namen oder Ordner einfließt.
    public static func stehtImText(_ wert: String, _ text: String) -> Bool {
        let w = normalisiere(wert).trimmingCharacters(in: .whitespaces)
        return !w.isEmpty && normalisiere(text).contains(w)
    }

    /// Steht dieses Datum in irgendeiner üblichen Schreibweise im Text?
    public static func datumStehtImText(_ datum: Date, _ text: String) -> Bool {
        let c = kalender.dateComponents([.year, .month, .day], from: datum)
        guard let j = c.year, let m = c.month, let t = c.day else { return false }
        let n = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        let varianten = [
            String(format: "%02d.%02d.%04d", t, m, j), "\(t).\(m).\(j)", String(format: "%02d.%02d.%02d", t, m, j % 100),
            String(format: "%04d-%02d-%02d", j, m, t), String(format: "%d. %02d. %04d", t, m, j),
        ]
        if varianten.contains(where: { n.contains($0) }) { return true }
        let monatsnamen = monate.filter { $0.value == m }.map(\.key)
        let lower = n.lowercased()
        return monatsnamen.contains { lower.contains("\(t). \($0) \(j)") || lower.contains("\(t) \($0) \(j)") }
    }
}
