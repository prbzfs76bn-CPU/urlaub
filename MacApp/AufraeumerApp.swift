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
            List(selection: $z.bereich) {
                Section("Aufräumen") {
                    menuePunkt("Übersicht", "house", .start)
                    menuePunkt("Ordner freigeben", "folder.badge.plus", .freigaben)
                    menuePunkt("Ordnerstruktur", "list.bullet.indent", .struktur)
                    menuePunkt("Vorschau & Freigabe", "checklist", .vorschau, zahl: z.eintraege.count)
                    menuePunkt("Protokoll", "clock.arrow.circlepath", .protokoll)
                }
                Section("Mac") {
                    menuePunkt("Fotos prüfen", "photo.on.rectangle.angled", .fotos)
                    menuePunkt("Speicher & Programme", "internaldrive", .speicher)
                }
                Section("Einstellungen") {
                    menuePunkt("Benutzer & Namen", "person.2", .benutzer)
                }
            }
            .listStyle(.sidebar)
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
            .navigationSplitViewColumnWidth(min: 220, ideal: 240)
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

    func menuePunkt(_ titel: String, _ symbol: String, _ b: Bereich, zahl: Int = 0) -> some View {
        HStack {
            Label(titel, systemImage: symbol).font(.system(size: 15))
            Spacer()
            if zahl > 0 {
                Text("\(zahl)").font(.caption.bold()).padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(Farbe.akzent.opacity(0.25)))
            }
        }
        .padding(.vertical, 4)
        .tag(Optional(b))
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
            Text(z.statusText.isEmpty ? "Bereit. Es wird nichts ohne deine Bestätigung verändert." : z.statusText)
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
