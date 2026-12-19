import Foundation

/// Bildet verständliche Dateinamen. Datum und Absender kommen nur aus Dokument, Kamera oder Dateiname.
public enum Dateiname {
    static func zwei(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    public static func tag(_ d: Date) -> String {
        let c = Textanalyse.kalender.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!)-\(zwei(c.month!))-\(zwei(c.day!))"
    }

    public static func monat(_ d: Date) -> String { String(tag(d).prefix(7)) }

    public static func zeit(_ d: Date) -> String {
        let c = Textanalyse.kalender.dateComponents([.hour, .minute, .second], from: d)
        return "\(zwei(c.hour!))-\(zwei(c.minute!))-\(zwei(c.second!))"
    }

    /// Entfernt Datumsangaben und Sonderzeichen: „Schützenfest 2022-06-12 Umzug“ → „Schützenfest-Umzug“.
    public static func bereinige(_ s: String) -> String {
        var n = s
        let muster = [
            "(?<!\\d)(19|20)\\d{2}[-_.]?\\d{2}[-_.]?\\d{2}([ _\\-T]?\\d{2}[-_.:]?\\d{2}[-_.:]?\\d{2})?(?!\\d)",
            "(?<!\\d)\\d{1,2}\\.\\d{1,2}\\.\\d{4}(?!\\d)",
            "[/\\\\:*?\"<>|]",
        ]
        for m in muster { n = n.replacingOccurrences(of: m, with: "", options: .regularExpression) }
        n = n.replacingOccurrences(of: "[\\s_]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " -_."))
            .replacingOccurrences(of: " ", with: "-")
        n = n.replacingOccurrences(of: "-{2,}", with: "-", options: .regularExpression)
        return n
    }

    /// Namen wie „IMG_0048“, „Scan_001“, „Dokument1“ sagen nichts aus.
    public static func istNichtssagend(_ name: String) -> Bool {
        let n = bereinige((name as NSString).deletingPathExtension).lowercased()
        if n.isEmpty { return true }
        let muster = "^(img|dsc|dscn|dcim|pxl|scan|scanned|dokument|document|doc|unbenannt|untitled|neu|new|datei|file|image|bild|foto|photo|download|kopie|copy|anhang|attachment)?[-_ ]?\\d*(-\\d+)?$"
        return n.range(of: muster, options: .regularExpression) != nil
    }

    public static func neuerName(original: String, art: Dokumentart, datum: Date, datumsquelle: Datumsquelle, absender: String?, istMedium: Bool) -> String {
        let ext = (original as NSString).pathExtension.lowercased()
        let stamm = bereinige((original as NSString).deletingPathExtension)
        let endung = ext.isEmpty ? "" : ".\(ext)"

        if istMedium {
            // Fotos/Videos: Datum_Uhrzeit_Originalname (Originalname bleibt erkennbar)
            let rest = stamm.isEmpty ? art.bezeichnung : stamm
            return datumsquelle == .dateidatum ? "\(rest)\(endung)" : "\(tag(datum))_\(zeit(datum))_\(rest)\(endung)"
        }

        var teile: [String] = []
        // Datum nur in den Namen, wenn es aus Dokument oder Dateiname stammt – nichts Erfundenes.
        if datumsquelle != .dateidatum { teile.append(tag(datum)) }
        if art != .sonstiges { teile.append(art.bezeichnung) }
        if let a = absender {
            teile.append(bereinige(a.replacingOccurrences(of: "&", with: "und")))
        } else if !istNichtssagend(original), stamm.lowercased() != art.bezeichnung.lowercased() {
            teile.append(stamm)
        }
        if teile.isEmpty || (teile.count == 1 && datumsquelle != .dateidatum && art == .sonstiges) {
            teile.append(stamm.isEmpty ? "Dokument" : stamm)
        }
        return teile.joined(separator: "_") + endung
    }

    /// Hängt -2, -3 … an, bis der Name frei ist.
    public static func freierName(_ name: String, belegt: (String) -> Bool) -> String {
        guard belegt(name) else { return name }
        let ext = (name as NSString).pathExtension
        let stamm = (name as NSString).deletingPathExtension
        var i = 2
        while true {
            let k = ext.isEmpty ? "\(stamm)-\(i)" : "\(stamm)-\(i).\(ext)"
            if !belegt(k) { return k }
            i += 1
        }
    }
}
