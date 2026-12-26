import AufraeumerKern
import SwiftUI

@main
struct AufraeumerApp: App {
    @StateObject private var zustand = AppZustand()
    @StateObject private var speicher = SpeicherZustand()
    @StateObject private var benutzer = BenutzerZustand()
    @StateObject private var fotos = FotoZustand()

    var body: some Scene {
        WindowGroup("Mein digitaler Aufräumer") {
            Wurzelansicht()
                .environmentObject(zustand)
                .environmentObject(speicher)
                .environmentObject(benutzer)
                .environmentObject(fotos)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1050, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

struct Hauptansicht: View {
    @EnvironmentObject var z: AppZustand
    @EnvironmentObject var b: BenutzerZustand

    var body: some View {
        NavigationSplitView {
            // Einfache Knöpfe statt Listen-Auswahl: funktionieren immer, egal was vorher geklickt wurde.
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    abschnitt("Aufräumen")
                    menuePunkt("Übersicht", "house", .start)
                    menuePunkt("Ordner freigeben", "folder.badge.plus", .freigaben)
                    menuePunkt("Ordnerstruktur", "list.bullet.indent", .struktur)
                    menuePunkt("Vorschau & Freigabe", "checklist", .vorschau, zahl: z.eintraege.count)
                    menuePunkt("Protokoll", "clock.arrow.circlepath", .protokoll)
                    abschnitt("Mac")
                    menuePunkt("Fotos prüfen", "photo.on.rectangle.angled", .fotos)
                    menuePunkt("Speicher & Programme", "internaldrive", .speicher)
                    abschnitt("Einstellungen")
                    menuePunkt("Benutzer & Namen", "person.2", .benutzer)
                }
                .padding(.horizontal, 10)
                .padding(.top, 34)
            }
            .background(Farbe.flaeche)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Image(systemName: "person.crop.circle").foregroundStyle(Farbe.akzent)
                    Text(b.angemeldet?.name ?? "").lineLimit(1)
                    Spacer()
                    Button { b.abmelden() } label: { Image(systemName: "lock") }
                        .buttonStyle(.plain)
                        .help("Abmelden")
                }
                .font(.system(size: 14))
                .foregroundStyle(Farbe.text)
                .padding(14)
            }
            .navigationSplitViewColumnWidth(min: 250, ideal: 260)
        } detail: {
            VStack(spacing: 0) {
                Group {
                    switch z.bereich ?? .start {
                    case .start: StartAnsicht()
                    case .freigaben: FreigabenAnsicht()
                    case .struktur: StrukturAnsicht()
                    case .vorschau: VorschauAnsicht()
                    case .protokoll: ProtokollAnsicht()
                    case .speicher: SpeicherAnsicht()
                    case .fotos: FotoAnsicht()
                    case .benutzer: BenutzerAnsicht()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Statusleiste()
            }
            .background(Farbe.hintergrund)
        }
    }

    func abschnitt(_ titel: String) -> some View {
        Text(titel).font(.system(size: 12, weight: .semibold)).foregroundStyle(Farbe.textLeise)
            .padding(.horizontal, 10).padding(.top, 16).padding(.bottom, 4)
    }

    func menuePunkt(_ titel: String, _ symbol: String, _ b: Bereich, zahl: Int = 0) -> some View {
        let aktiv = (z.bereich ?? .start) == b
        return Button {
            z.bereich = b
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).frame(width: 22).foregroundStyle(aktiv ? Farbe.hintergrund : Farbe.akzent)
                Text(titel).lineLimit(1)
                Spacer(minLength: 4)
                if zahl > 0 {
                    Text("\(zahl)").font(.caption.bold()).padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(aktiv ? Farbe.hintergrund.opacity(0.25) : Farbe.akzent.opacity(0.25)))
                }
            }
            .font(.system(size: 15, weight: aktiv ? .semibold : .regular))
            .foregroundStyle(aktiv ? Farbe.hintergrund : Farbe.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(aktiv ? Farbe.akzent : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("menue-\(titel)")
    }
}

/// Immer sichtbar: was gerade passiert.
struct Statusleiste: View {
    @EnvironmentObject var z: AppZustand

    var body: some View {
        HStack(spacing: 12) {
            if z.laeuft {
                if let f = z.fortschritt {
                    ProgressView(value: f).frame(width: 160)
                } else {
                    ProgressView().controlSize(.small)
                }
            } else {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Farbe.gruen)
            }
            Text(z.statusText.isEmpty ? (z.automatik ? "Bereit. Automatisches Aufräumen ist eingeschaltet." : "Bereit. Es wird nichts ohne deine Bestätigung verändert.") : z.statusText)
                .foregroundStyle(Farbe.text)
                .lineLimit(1)
            Spacer()
            if let m = z.meldung {
                Text(m).foregroundStyle(Farbe.gelb).lineLimit(2)
                Button { z.meldung = nil } label: { Image(systemName: "xmark.circle") }.buttonStyle(.plain)
            }
            if z.laeuft {
                Button("Abbrechen") { z.abbrechen() }
            }
        }
        .font(.system(size: 14))
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Farbe.flaeche)
        .overlay(Rectangle().fill(Farbe.linie).frame(height: 1), alignment: .top)
    }
}
