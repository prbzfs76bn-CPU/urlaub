import Foundation

/// Was für ein Dokument es ist. Wird für Unterordner und den neuen Dateinamen verwendet.
public enum Dokumentart: String, Codable, CaseIterable, Sendable {
    case rechnung, gutschrift, mahnung, quittung, angebot, lieferschein, vertrag, kuendigung
    case kontoauszug, steuer, versicherung, abrechnung, protokoll, einladung, brief
    case foto, video, sonstiges

    /// Wort im neuen Dateinamen, z. B. „Rechnung“.
    public var bezeichnung: String {
        switch self {
        case .rechnung: "Rechnung"
        case .gutschrift: "Gutschrift"
        case .mahnung: "Mahnung"
        case .quittung: "Quittung"
        case .angebot: "Angebot"
        case .lieferschein: "Lieferschein"
        case .vertrag: "Vertrag"
        case .kuendigung: "Kündigung"
        case .kontoauszug: "Kontoauszug"
        case .steuer: "Steuer"
        case .versicherung: "Versicherung"
        case .abrechnung: "Abrechnung"
        case .protokoll: "Protokoll"
        case .einladung: "Einladung"
        case .brief: "Brief"
        case .foto: "Foto"
        case .video: "Video"
        case .sonstiges: "Dokument"
        }
    }

    /// Erkennungswörter. Die Reihenfolge der Fälle in `erkennungsreihenfolge` entscheidet bei Mehrfachtreffern.
    var merkmale: [String] {
        switch self {
        case .mahnung: ["mahnung", "zahlungserinnerung", "letzte erinnerung"]
        case .gutschrift: ["gutschrift", "credit note"]
        case .rechnung: ["rechnung", "rechnungsnummer", "rechnungsdatum", "rechnungs-nr", "invoice", "rg-nr", "re-nr", "rechnungsbetrag"]
        case .quittung: ["quittung", "kassenbon", "kassenbeleg", "beleg-nr", "receipt"]
        case .angebot: ["angebot", "kostenvoranschlag", "angebotsnummer"]
        case .lieferschein: ["lieferschein"]
        case .kuendigung: ["kündigung", "kündigungsbestätigung"]
        case .vertrag: ["vertrag", "vertragsnummer", "vereinbarung", "vertragsbedingungen", "mietvertrag", "arbeitsvertrag"]
        case .kontoauszug: ["kontoauszug", "kontostand", "alter saldo", "neuer saldo"]
        case .steuer: ["steuerbescheid", "einkommensteuer", "umsatzsteuer-voranmeldung", "umsatzsteuervoranmeldung", "gewerbesteuer", "finanzamt", "steuernummer"]
        case .versicherung: ["versicherungsschein", "police", "versicherungsnummer", "beitragsrechnung"]
        case .abrechnung: ["lohnabrechnung", "gehaltsabrechnung", "entgeltabrechnung", "abrechnung"]
        case .protokoll: ["protokoll", "niederschrift", "tagesordnung", "top 1"]
        case .einladung: ["einladung", "laden wir", "lädt ein"]
        case .brief: ["sehr geehrte", "mit freundlichen grüßen", "liebe grüße", "hallo "]
        case .foto, .video, .sonstiges: []
        }
    }

    /// Speziellere Arten zuerst prüfen (Mahnung enthält oft auch „Rechnung“).
    static let erkennungsreihenfolge: [Dokumentart] = [
        .mahnung, .gutschrift, .kuendigung, .steuer, .kontoauszug, .abrechnung, .rechnung, .quittung,
        .angebot, .lieferschein, .versicherung, .vertrag, .protokoll, .einladung, .brief,
    ]
}

/// Grobe Einteilung nach Dateiendung.
public enum Dateityp: String, Codable, Sendable {
    case dokument, bild, video, musik, installer, archiv, programm, sonstiges

    public static func von(endung: String) -> Dateityp {
        switch endung.lowercased() {
        case "pdf", "doc", "docx", "xls", "xlsx", "odt", "ods", "pages", "numbers", "key", "txt", "rtf", "csv", "md":
            .dokument
        case "jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "tif", "tiff", "bmp", "raw", "cr2", "cr3", "nef", "arw", "dng":
            .bild
        case "mov", "mp4", "m4v", "avi", "mkv", "3gp":
            .video
        case "mp3", "m4a", "aac", "wav", "aiff", "flac":
            .musik
        case "dmg", "pkg", "mpkg":
            .installer
        case "zip", "rar", "7z", "tar", "gz":
            .archiv
        case "app":
            .programm
        default:
            .sonstiges
        }
    }

    /// Nur diese Typen werden einsortiert. Musik, Archive und Unbekanntes bleiben liegen.
    public var wirdEinsortiert: Bool {
        self == .dokument || self == .bild || self == .video
    }
}
