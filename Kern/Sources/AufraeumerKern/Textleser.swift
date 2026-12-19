import Foundation

/// Liest den Text einer Datei. Die Mac-App ergänzt PDF (PDFKit) und Texterkennung (Vision).
public protocol Textleser: Sendable {
    func text(von url: URL) -> String?
}

/// Liest, was ohne Apple-Frameworks geht: Text-, Word- (.docx) und Excel-Dateien (.xlsx).
public struct Grundtextleser: Textleser {
    public init() {}

    public func text(von url: URL) -> String? {
        switch url.pathExtension.lowercased() {
        case "txt", "md", "csv":
            return try? String(contentsOf: url, encoding: .utf8)
        case "docx":
            return Self.xmlText(Self.entpacke(url, "word/document.xml"), absatz: "</w:p>")
        case "xlsx":
            // Excel speichert Texte teils zentral (sharedStrings), teils direkt in den Tabellenblättern
            return Self.xmlText(Self.entpacke(url, "xl/sharedStrings.xml", "xl/worksheets/*.xml"), absatz: "</si>|</row>|</c>")
        case "odt", "ods":
            return Self.xmlText(Self.entpacke(url, "content.xml"), absatz: "</text:p>")
        default:
            return nil
        }
    }

    /// Liest eine Datei aus einem ZIP-Container (Word/Excel sind ZIP-Dateien) mit dem Systemprogramm unzip.
    static func entpacke(_ url: URL, _ eintraege: String...) -> Data? {
        #if os(iOS)
        return nil  // Auf dem iPhone gibt es keine Hilfsprogramme; dort werden keine Office-Dateien gelesen.
        #else
        let kandidaten = ["/usr/bin/unzip", "/usr/local/bin/unzip"]
        guard let unzip = kandidaten.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: unzip)
        p.arguments = ["-p", url.path] + eintraege
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        // Fehlt einer von mehreren Einträgen, meldet unzip einen Fehler, liefert den Rest aber trotzdem.
        return data.isEmpty ? nil : data
        #endif
    }

    static func xmlText(_ data: Data?, absatz: String) -> String? {
        guard let data, var s = String(data: data, encoding: .utf8) else { return nil }
        s = s.replacingOccurrences(of: absatz, with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        s = entitaetenAufloesen(s)
        s = s.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        s = s.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
        return s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : s
    }
}

/// Wandelt &amp; &#252; &#xFC; usw. in Zeichen um.
func entitaetenAufloesen(_ s: String) -> String {
    var t = s
    if let re = try? NSRegularExpression(pattern: "&#(x?)([0-9a-fA-F]+);") {
        for m in re.matches(in: t, range: NSRange(t.startIndex..., in: t)).reversed() {
            guard let ganz = Range(m.range, in: t), let hexR = Range(m.range(at: 1), in: t), let zR = Range(m.range(at: 2), in: t) else { continue }
            let wert = UInt32(t[zR], radix: t[hexR].isEmpty ? 10 : 16)
            if let w = wert, let u = Unicode.Scalar(w) { t.replaceSubrange(ganz, with: String(Character(u))) }
        }
    }
    for (a, b) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&amp;", "&")] {
        t = t.replacingOccurrences(of: a, with: b)
    }
    return t
}

/// Liest das Aufnahmedatum aus Bild/Video. Die Mac-App liefert eine Umsetzung mit ImageIO/AVFoundation.
public protocol Metadatenleser: Sendable {
    func aufnahmedatum(von url: URL) -> Date?
}

public struct KeineMetadaten: Metadatenleser {
    public init() {}
    public func aufnahmedatum(von url: URL) -> Date? { nil }
}
