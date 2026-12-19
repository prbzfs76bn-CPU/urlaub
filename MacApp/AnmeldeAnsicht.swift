import AppKit
import AufraeumerKern
import SwiftUI

/// Entscheidet, was beim Öffnen zu sehen ist: Einrichtung, Anmeldung oder die App.
struct Wurzelansicht: View {
    @EnvironmentObject var z: AppZustand
    @EnvironmentObject var b: BenutzerZustand
    @EnvironmentObject var s: SpeicherZustand

    var body: some View {
        Group {
            if !z.istEingerichtet || b.keineBenutzer {
                EinrichtungAnsicht()
            } else if b.angemeldet == nil {
                AnmeldeAnsicht()
            } else {
                Hauptansicht()
            }
        }
        .background(Farbe.hintergrund)
        #if DEBUG
        .task { await demoAblauf() }
        #endif
    }

    #if DEBUG
    /// Nur Testversionen: zeigt eine Seite mit Beispieldaten (für automatische Bildschirmfotos).
    func demoAblauf() async {
        guard Demo.aktiv else { return }
        let seite = Demo.seite
        if seite == "einrichtung" { return }
        z.einrichten(Demo.profil)
        if seite == "anmeldung" {
            _ = await b.anlegen(name: "Max", passwort: "demo1234", wiederholung: "demo1234")
            b.abmelden()
            return
        }
        await b.demoAnmelden()
        let beispiele = AppZustand.home.appendingPathComponent("Aufraeumer-Beispiele")
        z.zielPfad = AppZustand.home.appendingPathComponent("Aufraeumer-Ziel").path
        z.freigeben(beispiele.path, mitUnterordnern: true)
        switch seite {
        case "freigaben": z.bereich = .freigaben
        case "struktur": z.bereich = .struktur
        case "analyse": z.analysieren(); z.bereich = .start
        case "vorschau": z.vorschauErstellen()
        case "speicher": z.bereich = .speicher; s.untersuche(freigaben: z.freigaben) { z.statusText = $0 }
        case "fotos": z.bereich = .fotos
        case "benutzer": z.bereich = .benutzer
        case "protokoll":
            z.vorschauErstellen()
            while z.laeuft { try? await Task.sleep(nanoseconds: 300_000_000) }
            z.ausfuehren()
            while z.laeuft { try? await Task.sleep(nanoseconds: 300_000_000) }
            z.bereich = .protokoll
        default: z.bereich = .start
        }
    }
    #endif
}

/// Beim allerersten Start: eigene Namen eintragen und den ersten Benutzer anlegen.
struct EinrichtungAnsicht: View {
    @EnvironmentObject var z: AppZustand
    @EnvironmentObject var b: BenutzerZustand
    @State private var profil = ProfilEingabe()
    @State private var name = ""
    @State private var passwort = ""
    @State private var wiederholung = ""
    @State private var fehler: String?

    var schritt: Int { z.istEingerichtet ? 2 : 1 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Seitenkopf(titel: "Willkommen beim digitalen Aufräumer",
                           untertitel: "Schritt \(schritt) von 2 · Diese Angaben bleiben nur auf diesem Mac.")
                if schritt == 1 {
                    Karte(titel: "Deine Bereiche", symbol: "folder") {
                        ProfilFormular(p: $profil)
                    }
                    Button("Weiter") { z.einrichten(profil.profil) }
                        .buttonStyle(GrosseSchaltflaeche())
                        .disabled(!profil.gueltig)
                } else {
                    Karte(titel: "Ersten Benutzer anlegen", symbol: "person.badge.key") {
                        Text("Mit Name und Passwort kommt nur in die App, wer es kennt. Weitere Benutzer kannst du später anlegen.")
                            .foregroundStyle(Farbe.textLeise)
                        Eingabefeld(titel: "Dein Name", text: $name)
                        Eingabefeld(titel: "Passwort", text: $passwort, geheim: true,
                                    hinweis: "Mindestens \(Benutzerverwaltung.mindestlaenge) Zeichen. Bitte gut merken.")
                        Eingabefeld(titel: "Passwort wiederholen", text: $wiederholung, geheim: true)
                        if let fehler { Text(fehler).foregroundStyle(Farbe.rot) }
                    }
                    Button {
                        Task { fehler = await b.anlegen(name: name, passwort: passwort, wiederholung: wiederholung) }
                    } label: {
                        HStack { if b.pruefeGerade { ProgressView().controlSize(.small) }; Text("Benutzer anlegen und starten") }
                    }
                    .buttonStyle(GrosseSchaltflaeche())
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.isEmpty || passwort.isEmpty || b.pruefeGerade)
                }
            }
            .padding(36)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
    }
}

/// Bearbeitbare Kopie des Profils (Stichwörter als kommagetrennter Text).
struct ProfilEingabe: Equatable {
    var verein = ""
    var firma = ""
    var inhaber = ""
    var zweig = ""
    var stichwoerter = ""

    init() {}
    init(_ p: Profil) {
        verein = p.verein; firma = p.firma; inhaber = p.inhaber; zweig = p.zweig
        stichwoerter = p.firmenStichwoerter.joined(separator: ", ")
    }

    var gueltig: Bool {
        !verein.trimmingCharacters(in: .whitespaces).isEmpty && !firma.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var profil: Profil {
        Profil(verein: verein.trimmingCharacters(in: .whitespaces), firma: firma.trimmingCharacters(in: .whitespaces),
               inhaber: inhaber.trimmingCharacters(in: .whitespaces), zweig: zweig.trimmingCharacters(in: .whitespaces),
               firmenStichwoerter: stichwoerter.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }
}

struct ProfilFormular: View {
    @Binding var p: ProfilEingabe

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eingabefeld(titel: "Name des Vereins", text: $p.verein, hinweis: "So, wie er auf Briefen steht, z. B. „Schützenverein Musterdorf e.V.“")
            Eingabefeld(titel: "Name der Firma", text: $p.firma, hinweis: "z. B. „Firma Max Muster“")
            Eingabefeld(titel: "Inhaberin oder Inhaber", text: $p.inhaber,
                        hinweis: "Dein Name, wie er als Empfänger auf Briefen steht. Er wird nie als Absender in einen Dateinamen übernommen.")
            Eingabefeld(titel: "Geschäftszweig der Firma (freiwillig)", text: $p.zweig,
                        hinweis: "Bekommt einen eigenen Ordner in der Firma, z. B. ein Großhandel.")
            Eingabefeld(titel: "Weitere Erkennungswörter der Firma (freiwillig, mit Komma getrennt)", text: $p.stichwoerter,
                        hinweis: "z. B. Markenname, Steuernummer oder Kundennummer. Daran erkennt die App Firmenpost.")
        }
    }
}
