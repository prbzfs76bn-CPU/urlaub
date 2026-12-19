import AufraeumerKern
import SwiftUI

@main
struct AufraeumerIPhoneApp: App {
    @StateObject private var benutzer = BenutzerZustand()
    @StateObject private var fotos = FotoZustand()

    var body: some Scene {
        WindowGroup {
            IPhoneWurzel()
                .environmentObject(benutzer)
                .environmentObject(fotos)
                .preferredColorScheme(.dark)
                .tint(Farbe.akzent)
        }
    }
}

struct IPhoneWurzel: View {
    @EnvironmentObject var b: BenutzerZustand
    @EnvironmentObject var f: FotoZustand
    @State private var reiter = 0

    var body: some View {
        Group {
            if b.keineBenutzer {
                ErsterBenutzer()
            } else if b.angemeldet == nil {
                AnmeldeAnsicht()
            } else {
                TabView(selection: $reiter) {
                    UebersichtIPhone().tabItem { Label("Übersicht", systemImage: "house") }.tag(0)
                    NavigationStack { FotoAnsicht(mitFuerDenMac: true) }
                        .tabItem { Label("Fotos", systemImage: "photo.on.rectangle.angled") }.tag(1)
                    FuerDenMac().tabItem { Label("Für den Mac", systemImage: "laptopcomputer.and.iphone") }.tag(2)
                    BenutzerIPhone().tabItem { Label("Benutzer", systemImage: "person.2") }.tag(3)
                }
            }
        }
        .background(Farbe.hintergrund.ignoresSafeArea())
        #if DEBUG
        .task { await demoAblauf() }
        #endif
    }

    #if DEBUG
    func demoAblauf() async {
        guard Demo.aktiv else { return }
        switch Demo.seite {
        case "einrichtung": return
        case "anmeldung":
            _ = await b.anlegen(name: "Max", passwort: "demo1234", wiederholung: "demo1234")
            b.abmelden()
        case "fotos":
            await b.demoAnmelden(); reiter = 1; f.zeitraum = .alles; f.analysieren()
        case "mac": await b.demoAnmelden(); reiter = 2
        case "benutzer": await b.demoAnmelden(); reiter = 3
        default: await b.demoAnmelden(); reiter = 0
        }
    }
    #endif
}

/// Beim ersten Start: Benutzer mit Passwort anlegen.
struct ErsterBenutzer: View {
    @EnvironmentObject var b: BenutzerZustand
    @State private var name = ""
    @State private var passwort = ""
    @State private var wiederholung = ""
    @State private var fehler: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AppSymbol(groesse: 80)
                Seitenkopf(titel: "Willkommen", untertitel: "Lege einen Benutzer mit Passwort an. Er gilt nur auf diesem iPhone.")
                Eingabefeld(titel: "Dein Name", text: $name)
                Eingabefeld(titel: "Passwort", text: $passwort, geheim: true,
                            hinweis: "Mindestens \(Benutzerverwaltung.mindestlaenge) Zeichen.")
                Eingabefeld(titel: "Passwort wiederholen", text: $wiederholung, geheim: true)
                if let fehler { Text(fehler).foregroundStyle(Farbe.rot) }
                Button {
                    Task { fehler = await b.anlegen(name: name, passwort: passwort, wiederholung: wiederholung) }
                } label: {
                    HStack { if b.pruefeGerade { ProgressView() }; Text("Benutzer anlegen") }.frame(maxWidth: .infinity)
                }
                .buttonStyle(GrosseSchaltflaeche())
                .disabled(name.isEmpty || passwort.isEmpty || b.pruefeGerade)
            }
            .padding(24)
        }
    }
}

struct UebersichtIPhone: View {
    @EnvironmentObject var f: FotoZustand

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Seitenkopf(titel: "Übersicht", untertitel: "Dein iPhone auf einen Blick. Es wird nichts ohne deine Bestätigung verändert.")
                Karte(titel: "Speicher", symbol: "internaldrive") {
                    if let s = IPhoneSpeicher.lese() {
                        ProgressView(value: Double(s.belegt), total: Double(max(s.gesamt, 1)))
                        Text("\(Format.groesse(s.frei)) frei von \(Format.groesse(s.gesamt))").font(.system(size: 17, weight: .semibold))
                    } else {
                        Text("Speicher konnte nicht gelesen werden.").foregroundStyle(Farbe.textLeise)
                    }
                }
                Karte(titel: "Fotos", symbol: "photo") {
                    if f.gruppen.isEmpty {
                        Text("Unter „Fotos“ kannst du doppelte, ähnliche und unscharfe Fotos, Bildschirmfotos und große Videos finden.")
                            .foregroundStyle(Farbe.textLeise)
                    } else {
                        ForEach([Fotogruppe.Art.doppelt, .aehnlich, .screenshots, .unscharf, .grosseVideos, .ereignis], id: \.self) { a in
                            HStack {
                                Text(a.titel)
                                Spacer()
                                Text("\(f.gruppen(a).reduce(0) { $0 + $1.fotos.count })").foregroundStyle(Farbe.textLeise)
                            }
                            .foregroundStyle(Farbe.text)
                        }
                    }
                }
                Karte(titel: "Apps", symbol: "app.badge") {
                    Text("Apple erlaubt keiner App, andere Apps aufzulisten oder zu löschen. So geht es trotzdem:")
                        .foregroundStyle(Farbe.textLeise)
                    Text("Einstellungen › Allgemein › iPhone-Speicher: Dort siehst du jede App mit Größe und letzter Nutzung. „Unbenutzte Apps auslagern“ entfernt selten genutzte Apps, behält aber ihre Daten.")
                        .foregroundStyle(Farbe.text)
                }
            }
            .padding(24)
        }
        .background(Farbe.hintergrund)
    }
}

enum IPhoneSpeicher {
    static func lese() -> (gesamt: Int64, frei: Int64, belegt: Int64)? {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        guard let w = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
              let gesamt = w.volumeTotalCapacity, let frei = w.volumeAvailableCapacityForImportantUsage else { return nil }
        return (Int64(gesamt), frei, Int64(gesamt) - frei)
    }
}

struct FuerDenMac: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Seitenkopf(titel: "Für den Mac", untertitel: "So kommen Fotos und Dokumente vom iPhone zum Aufräumer auf dem Mac.")
                Karte(titel: "Fotos", symbol: "photo") {
                    Text("Unter „Fotos“ kannst du Bilder auswählen und „Für den Mac“ antippen. Mit iCloud-Fotos erscheint das Album auch in der Fotos-App auf dem Mac.")
                        .foregroundStyle(Farbe.text)
                }
                Karte(titel: "Rechnungen und Dokumente", symbol: "doc.text") {
                    Text("1. Dokument oder Foto einer Rechnung öffnen und auf Teilen tippen.")
                    Text("2. „In Dateien sichern“ wählen.")
                    Text("3. iCloud Drive › Ordner „Vom iPhone“ wählen und sichern.")
                    Text("Auf dem Mac gibst du „Vom iPhone“ einmal unter „Ordner freigeben“ frei. Der Aufräumer sortiert die Dateien dann mit Vorschau und Bestätigung ein.")
                        .foregroundStyle(Farbe.textLeise)
                }
                .foregroundStyle(Farbe.text)
            }
            .padding(24)
        }
        .background(Farbe.hintergrund)
    }
}

struct BenutzerIPhone: View {
    @EnvironmentObject var b: BenutzerZustand
    @State private var neuName = ""
    @State private var neuPasswort = ""
    @State private var neuWiederholung = ""
    @State private var fehler: String?
    @State private var passwortFuer: Benutzer?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Seitenkopf(titel: "Benutzer", untertitel: "Wer die App auf diesem iPhone öffnen darf.")
                Karte {
                    ForEach(b.liste) { u in
                        HStack {
                            Text(u.name).font(.system(size: 17, weight: .semibold))
                            Spacer()
                            Button("Passwort") { passwortFuer = u }
                            if b.liste.count > 1 {
                                Button(role: .destructive) { fehler = b.entfernen(u) } label: { Image(systemName: "trash") }
                            }
                        }
                        .foregroundStyle(Farbe.text)
                    }
                }
                Karte(titel: "Neuer Benutzer", symbol: "person.badge.plus") {
                    Eingabefeld(titel: "Name", text: $neuName)
                    Eingabefeld(titel: "Passwort", text: $neuPasswort, geheim: true)
                    Eingabefeld(titel: "Wiederholen", text: $neuWiederholung, geheim: true)
                    if let fehler { Text(fehler).foregroundStyle(Farbe.rot) }
                    Button("Anlegen") {
                        Task {
                            fehler = await b.anlegen(name: neuName, passwort: neuPasswort, wiederholung: neuWiederholung)
                            if fehler == nil { neuName = ""; neuPasswort = ""; neuWiederholung = "" }
                        }
                    }
                    .buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                    .disabled(neuName.isEmpty || neuPasswort.isEmpty)
                }
                Button { b.abmelden() } label: { Label("Abmelden", systemImage: "lock") }
                    .buttonStyle(GrosseSchaltflaeche(farbe: Farbe.gelb, gefuellt: false))
            }
            .padding(24)
        }
        .background(Farbe.hintergrund)
        .sheet(item: $passwortFuer) { u in PasswortBlatt(benutzer: u) { passwortFuer = nil } }
    }
}
