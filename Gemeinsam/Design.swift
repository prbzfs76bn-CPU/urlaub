import AufraeumerKern
import SwiftUI

/// Anthrazit-Design: ruhige dunkle Flächen, große Schrift, große Schaltflächen.
enum Farbe {
    static let hintergrund = Color(red: 0.145, green: 0.153, blue: 0.169)
    static let flaeche = Color(red: 0.192, green: 0.204, blue: 0.224)
    static let flaecheHell = Color(red: 0.235, green: 0.247, blue: 0.27)
    static let linie = Color.white.opacity(0.08)
    static let text = Color(white: 0.94)
    static let textLeise = Color(white: 0.66)
    static let akzent = Color(red: 0.40, green: 0.68, blue: 1.0)
    static let gruen = Color(red: 0.38, green: 0.80, blue: 0.52)
    static let gelb = Color(red: 0.98, green: 0.78, blue: 0.33)
    static let rot = Color(red: 0.96, green: 0.42, blue: 0.40)
}

extension Color {
    static func fuer(_ s: Sicherheit) -> Color {
        switch s {
        case .hoch: Farbe.gruen
        case .mittel: Farbe.gelb
        case .niedrig: Farbe.rot
        }
    }
}

/// Große, gut lesbare Schaltfläche.
struct GrosseSchaltflaeche: ButtonStyle {
    var farbe: Color = Farbe.akzent
    var gefuellt = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .frame(minWidth: 180)
            .foregroundStyle(gefuellt ? Color.black.opacity(0.85) : farbe)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(gefuellt ? farbe.opacity(configuration.isPressed ? 0.75 : 1) : Color.clear)
            )
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(farbe, lineWidth: gefuellt ? 0 : 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct Karte<Inhalt: View>: View {
    var titel: String?
    var symbol: String?
    @ViewBuilder var inhalt: Inhalt

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let titel {
                Label {
                    Text(titel).font(.system(size: 15, weight: .semibold)).foregroundStyle(Farbe.textLeise)
                } icon: {
                    if let symbol { Image(systemName: symbol).foregroundStyle(Farbe.akzent) }
                }
            }
            inhalt
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(Farbe.flaeche))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Farbe.linie))
    }
}

struct SicherheitsMarke: View {
    let sicherheit: Sicherheit
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(Color.fuer(sicherheit)).frame(width: 10, height: 10)
            Text(sicherheit.bezeichnung).foregroundStyle(Farbe.text)
        }
    }
}

struct Seitenkopf: View {
    let titel: String
    let untertitel: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titel).font(.system(size: 28, weight: .bold)).foregroundStyle(Farbe.text)
                .accessibilityIdentifier("seitentitel")
            Text(untertitel).font(.system(size: 15)).foregroundStyle(Farbe.textLeise)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum Format {
    static let bytes: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f
    }()

    static func groesse(_ b: Int64) -> String { bytes.string(fromByteCount: b) }

    static let datumZeit: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    /// Pfad mit ~ statt /Users/name
    static func pfad(_ p: String) -> String {
        let home = NSHomeDirectory()
        return p.hasPrefix(home) ? "~" + p.dropFirst(home.count) : p
    }
}

/// „Alle auswählen“ / „Keine auswählen“ – überall, wo man Haken setzt.
struct AlleKeineKnoepfe: View {
    var alleText = "Alle auswählen"
    var keineText = "Keine auswählen"
    let alle: () -> Void
    let keine: () -> Void

    var body: some View {
        #if os(iOS)
        VStack(alignment: .leading, spacing: 10) { knoepfe }
        #else
        HStack(spacing: 12) { knoepfe }
        #endif
    }

    @ViewBuilder var knoepfe: some View {
            Button(action: alle) { Label(alleText, systemImage: "checkmark.circle") }
                .buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                .accessibilityIdentifier("alle-auswaehlen")
            Button(action: keine) { Label(keineText, systemImage: "circle") }
                .buttonStyle(GrosseSchaltflaeche(farbe: Farbe.textLeise, gefuellt: false))
                .accessibilityIdentifier("keine-auswaehlen")
    }
}
