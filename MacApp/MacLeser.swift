import AppKit
import AufraeumerKern
import AVFoundation
import Foundation
import ImageIO
import PDFKit
import Vision

/// Liest Text aus PDFs (PDFKit) und gescannten PDFs (Texterkennung mit Vision, läuft lokal auf dem Mac).
/// Word, Excel und Textdateien übernimmt der Grundtextleser aus dem Kern.
struct MacTextleser: Textleser {
    let grund = Grundtextleser()
    var maxSeiten = 5

    func text(von url: URL) -> String? {
        if url.pathExtension.lowercased() == "pdf" { return pdfText(url) }
        return grund.text(von: url)
    }

    func pdfText(_ url: URL) -> String? {
        guard let doc = PDFDocument(url: url) else { return nil }
        var text = ""
        for i in 0..<min(doc.pageCount, maxSeiten) {
            if let s = doc.page(at: i)?.string { text += s + "\n" }
        }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 30 { return text }
        // Kein eingebetteter Text → Scan. Erste Seiten per Texterkennung lesen.
        var ocr = ""
        for i in 0..<min(doc.pageCount, 2) {
            guard let seite = doc.page(at: i), let bild = Self.bild(von: seite) else { continue }
            ocr += Self.texterkennung(bild) + "\n"
        }
        let t = ocr.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : ocr
    }

    static func bild(von seite: PDFPage) -> CGImage? {
        let rahmen = seite.bounds(for: .mediaBox)
        let faktor = 2000 / max(rahmen.width, rahmen.height, 1)
        let groesse = NSSize(width: rahmen.width * faktor, height: rahmen.height * faktor)
        let ns = seite.thumbnail(of: groesse, for: .mediaBox)
        var r = CGRect(origin: .zero, size: ns.size)
        return ns.cgImage(forProposedRect: &r, context: nil, hints: nil)
    }

    static func texterkennung(_ bild: CGImage) -> String {
        let anfrage = VNRecognizeTextRequest()
        anfrage.recognitionLevel = .accurate
        anfrage.usesLanguageCorrection = true
        anfrage.recognitionLanguages = ["de-DE", "en-US"]
        let handler = VNImageRequestHandler(cgImage: bild, options: [:])
        do { try handler.perform([anfrage]) } catch { return "" }
        let zeilen = (anfrage.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return zeilen.joined(separator: "\n")
    }
}

/// Aufnahmedatum aus Fotos (EXIF über ImageIO) und Videos (AVFoundation). Liest nur, verändert nichts.
struct MacMetadaten: Metadatenleser {
    static let exifFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return f
    }()

    func aufnahmedatum(von url: URL) -> Date? {
        if let quelle = CGImageSourceCreateWithURL(url as CFURL, nil),
           let eig = CGImageSourceCopyPropertiesAtIndex(quelle, 0, nil) as? [CFString: Any] {
            let exif = eig[kCGImagePropertyExifDictionary] as? [CFString: Any]
            let tiff = eig[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
            let s = (exif?[kCGImagePropertyExifDateTimeOriginal] as? String)
                ?? (exif?[kCGImagePropertyExifDateTimeDigitized] as? String)
                ?? (tiff?[kCGImagePropertyTIFFDateTime] as? String)
            if let s, let d = Self.exifFormat.date(from: s) { return d }
        }
        let ext = url.pathExtension.lowercased()
        if ["mov", "mp4", "m4v"].contains(ext) {
            let asset = AVURLAsset(url: url)
            if let d = asset.creationDate?.dateValue { return d }
        }
        return nil
    }
}
