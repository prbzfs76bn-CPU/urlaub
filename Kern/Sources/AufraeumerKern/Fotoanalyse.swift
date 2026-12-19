import Foundation

/// Was die App über ein Foto oder Video aus der Mediathek weiß. Wird auf Mac und iPhone über PhotoKit gefüllt.
public struct FotoInfo: Identifiable, Hashable, Sendable {
    public var id: String
    public var datum: Date?
    public var breite: Int
    public var hoehe: Int
    public var istVideo: Bool
    public var dauer: Double
    public var istScreenshot: Bool
    public var istFavorit: Bool
    public var ort: String?
    /// Bildmerkmale (Vision-Feature-Print), für „ähnlich“ und „doppelt“
    public var merkmale: [Float]?
    /// Schärfewert (Varianz des Laplace-Filters auf einem kleinen Graubild). Klein = unscharf.
    public var schaerfe: Double?

    public init(id: String, datum: Date?, breite: Int, hoehe: Int, istVideo: Bool = false, dauer: Double = 0,
                istScreenshot: Bool = false, istFavorit: Bool = false, ort: String? = nil,
                merkmale: [Float]? = nil, schaerfe: Double? = nil) {
        self.id = id; self.datum = datum; self.breite = breite; self.hoehe = hoehe
        self.istVideo = istVideo; self.dauer = dauer; self.istScreenshot = istScreenshot
        self.istFavorit = istFavorit; self.ort = ort; self.merkmale = merkmale; self.schaerfe = schaerfe
    }

    public var pixel: Int { breite * hoehe }
    /// Geschätzte Größe eines Videos (ohne interne Apple-Daten): ~ Bitrate nach Auflösung × Dauer
    public var geschaetzteVideoBytes: Int64 {
        guard istVideo else { return 0 }
        let mbitProSekunde: Double = pixel >= 3840 * 2160 ? 45 : pixel >= 1920 * 1080 ? 16 : 6
        return Int64(dauer * mbitProSekunde * 1_000_000 / 8)
    }
}

/// Eine Gruppe von Fotos, die zusammen geprüft werden sollte. Gelöscht wird nichts.
public struct Fotogruppe: Identifiable, Hashable, Sendable {
    public enum Art: String, Sendable, CaseIterable {
        case doppelt, aehnlich, screenshots, unscharf, grosseVideos, ereignis

        public var titel: String {
            switch self {
            case .doppelt: "Doppelte Fotos"
            case .aehnlich: "Ähnliche Fotos"
            case .screenshots: "Bildschirmfotos"
            case .unscharf: "Vermutlich unscharf"
            case .grosseVideos: "Große Videos"
            case .ereignis: "Albumvorschläge"
            }
        }

        public var erklaerung: String {
            switch self {
            case .doppelt: "Gleiches Motiv in gleicher Größe, fast zur gleichen Zeit. Das beste Bild ist markiert."
            case .aehnlich: "Serienbilder vom gleichen Motiv. Oft reicht eines davon."
            case .screenshots: "Bildschirmfotos werden oft nur kurz gebraucht."
            case .unscharf: "Diese Bilder wirken verwackelt oder unscharf. Bitte selbst ansehen."
            case .grosseVideos: "Diese Videos belegen geschätzt viel Platz."
            case .ereignis: "Viele Fotos an einem Tag oder Wochenende: ein Album könnte sie zusammenfassen."
            }
        }
    }

    public var id: String { art.rawValue + ":" + fotos.joined(separator: ",") }
    public var art: Art
    public var titel: String
    public var fotos: [String]
    /// Vorschlag, welches Foto man behält (bei doppelt/ähnlich)
    public var bestes: String?
    public var von: Date?
    public var bis: Date?
}

public struct Fotoanalyse: Sendable {
    /// Abstand der Bildmerkmale, unter dem zwei Fotos als doppelt gelten (gleiche Größe, ≤ 10 s Abstand).
    public var doppeltAbstand: Float = 0.12
    /// Abstand, unter dem zwei zeitnahe Fotos als ähnlich gelten.
    public var aehnlichAbstand: Float = 0.45
    /// Nur Fotos innerhalb dieses Zeitfensters werden verglichen (Serienbilder).
    public var aehnlichFenster: TimeInterval = 120
    /// Schärfe unter diesem Wert gilt als unscharf.
    public var unscharfGrenze: Double = 40
    /// Videos ab dieser geschätzten Größe
    public var grossesVideoBytes: Int64 = 300_000_000
    /// Ein Ereignis braucht mindestens so viele Fotos …
    public var ereignisMindestens = 15
    /// … und endet nach so langer Pause.
    public var ereignisPause: TimeInterval = 8 * 3600

    public init() {}

    public static func abstand(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return .infinity }
        var s: Float = 0
        for i in a.indices { let d = a[i] - b[i]; s += d * d }
        return s.squareRoot()
    }

    public func analysiere(_ alle: [FotoInfo], kalender: Calendar = Textanalyse.kalender) -> [Fotogruppe] {
        let bilder = alle.filter { !$0.istVideo }.sorted { ($0.datum ?? .distantPast) < ($1.datum ?? .distantPast) }
        var gruppen: [Fotogruppe] = []
        gruppen += serien(bilder)
        let screens = bilder.filter(\.istScreenshot)
        if !screens.isEmpty {
            gruppen.append(Fotogruppe(art: .screenshots, titel: "\(screens.count) Bildschirmfotos", fotos: screens.map(\.id)))
        }
        let unscharf = bilder.filter { !$0.istScreenshot && !$0.istFavorit && ($0.schaerfe ?? .infinity) < unscharfGrenze }
        if !unscharf.isEmpty {
            gruppen.append(Fotogruppe(art: .unscharf, titel: "\(unscharf.count) vermutlich unscharfe Fotos", fotos: unscharf.map(\.id)))
        }
        let videos = alle.filter { $0.istVideo && $0.geschaetzteVideoBytes >= grossesVideoBytes }
            .sorted { $0.geschaetzteVideoBytes > $1.geschaetzteVideoBytes }
        if !videos.isEmpty {
            gruppen.append(Fotogruppe(art: .grosseVideos, titel: "\(videos.count) große Videos", fotos: videos.map(\.id)))
        }
        gruppen += ereignisse(alle.filter { !$0.istScreenshot }, kalender: kalender)
        return gruppen
    }

    /// Doppelte und ähnliche Fotos: Vergleich nur mit zeitlich benachbarten Fotos (schnell, auch bei großen Mediatheken).
    func serien(_ bilder: [FotoInfo]) -> [Fotogruppe] {
        var benutzt = Set<String>()
        var out: [Fotogruppe] = []
        for (i, a) in bilder.enumerated() where !benutzt.contains(a.id) {
            guard let ma = a.merkmale, let da = a.datum else { continue }
            var doppelt = [a], aehnlich = [a]
            var j = i + 1
            while j < bilder.count, let db = bilder[j].datum, db.timeIntervalSince(da) <= aehnlichFenster {
                let b = bilder[j]
                j += 1
                guard !benutzt.contains(b.id), let mb = b.merkmale else { continue }
                let d = Self.abstand(ma, mb)
                if d <= doppeltAbstand, a.breite == b.breite, a.hoehe == b.hoehe, db.timeIntervalSince(da) <= 10 {
                    doppelt.append(b)
                } else if d <= aehnlichAbstand {
                    aehnlich.append(b)
                }
            }
            if doppelt.count > 1 {
                doppelt.forEach { benutzt.insert($0.id) }
                out.append(Fotogruppe(art: .doppelt, titel: "\(doppelt.count) gleiche Fotos", fotos: doppelt.map(\.id),
                                      bestes: Self.bestes(doppelt), von: da, bis: doppelt.last?.datum))
            }
            let rest = aehnlich.filter { !benutzt.contains($0.id) || $0.id == a.id }
            if rest.count > 2 || (rest.count == 2 && doppelt.count == 1) {
                rest.forEach { benutzt.insert($0.id) }
                out.append(Fotogruppe(art: .aehnlich, titel: "\(rest.count) ähnliche Fotos", fotos: rest.map(\.id),
                                      bestes: Self.bestes(rest), von: da, bis: rest.last?.datum))
            }
        }
        return out
    }

    /// Bestes Foto: Favorit, sonst das schärfste, sonst das größte.
    static func bestes(_ f: [FotoInfo]) -> String? {
        if let fav = f.first(where: \.istFavorit) { return fav.id }
        return f.max { ($0.schaerfe ?? 0, $0.pixel) < ($1.schaerfe ?? 0, $1.pixel) }?.id
    }

    /// Ereignisse: Fotos mit höchstens `ereignisPause` Abstand, ab `ereignisMindestens` Stück.
    func ereignisse(_ f: [FotoInfo], kalender: Calendar) -> [Fotogruppe] {
        let mitDatum = f.filter { $0.datum != nil }.sorted { $0.datum! < $1.datum! }
        var out: [Fotogruppe] = []
        var aktuell: [FotoInfo] = []
        func abschliessen() {
            defer { aktuell = [] }
            guard aktuell.count >= ereignisMindestens, let von = aktuell.first?.datum, let bis = aktuell.last?.datum else { return }
            out.append(Fotogruppe(art: .ereignis, titel: Self.albumName(von: von, bis: bis, orte: aktuell.compactMap(\.ort), kalender: kalender),
                                  fotos: aktuell.map(\.id), von: von, bis: bis))
        }
        for x in mitDatum {
            if let letzte = aktuell.last?.datum, x.datum!.timeIntervalSince(letzte) > ereignisPause { abschliessen() }
            aktuell.append(x)
        }
        abschliessen()
        return out.reversed()
    }

    static let monate = ["Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober", "November", "Dezember"]

    /// z. B. „2025-08-14 Hamburg“ oder „2025-08-14 bis 16. August 2025“
    public static func albumName(von: Date, bis: Date, orte: [String], kalender: Calendar = Textanalyse.kalender) -> String {
        var name = Dateiname.tag(von)
        if !kalender.isDate(von, inSameDayAs: bis) {
            let t = kalender.dateComponents([.day, .month, .year], from: bis)
            name += " bis \(t.day!). \(monate[t.month! - 1]) \(t.year!)"
        }
        let haeufig = Dictionary(grouping: orte, by: { $0 }).max { $0.value.count < $1.value.count }?.key
        if let ort = haeufig, !ort.isEmpty { name += " " + ort }
        return name
    }

    /// Schärfe eines Graubilds: Varianz des Laplace-Filters (höher = schärfer).
    public static func schaerfe(grau: [UInt8], breite: Int, hoehe: Int) -> Double {
        guard breite > 2, hoehe > 2, grau.count >= breite * hoehe else { return 0 }
        var summe = 0.0, quadrat = 0.0, n = 0.0
        for y in 1..<(hoehe - 1) {
            for x in 1..<(breite - 1) {
                let i = y * breite + x
                let l = Double(grau[i - breite]) + Double(grau[i + breite]) + Double(grau[i - 1]) + Double(grau[i + 1]) - 4 * Double(grau[i])
                summe += l; quadrat += l * l; n += 1
            }
        }
        let mittel = summe / n
        return quadrat / n - mittel * mittel
    }
}
