import AppKit
import AufraeumerKern
import SwiftUI

/// Entscheidet, was beim Öffnen zu sehen ist: Einrichtung, Anmeldung oder die App.
struct Wurzelansicht: View {
    @EnvironmentObject var z: AppZustand
    @EnvironmentObject var b: BenutzerZustand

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
    }
}

/// Eingabefeld im App-Stil: groß und gut lesbar.
struct Eingabefeld: View {
    let titel: String
    @Binding var text: String
    var geheim = false
    var hinweis: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titel).font(.system(size: 14, weight: .semibold)).foregroundStyle(Farbe.textLeise)
            Group {
                if geheim { SecureField("", text: $text) } else { TextField("", text: $text) }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 17))
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(Farbe.flaecheHell))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Farbe.linie))
            if let hinweis { Text(hinweis).font(.system(size: 13)).foregroundStyle(Farbe.textLeise) }
        }
    }
}

struct AnmeldeAnsicht: View {
    @EnvironmentObject var b: BenutzerZustand
    @State private var name = ""
    @State private var passwort = ""
    @State private var fehler: String?

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text("Mein digitaler Aufräumer").font(.system(size: 28, weight: .bold)).foregroundStyle(Farbe.text)
            Text("Bitte melde dich an.").foregroundStyle(Farbe.textLeise)
            VStack(spacing: 14) {
                Eingabefeld(titel: "Name", text: $name)
                Eingabefeld(titel: "Passwort", text: $passwort, geheim: true)
                if let fehler { Text(fehler).foregroundStyle(Farbe.rot) }
                Button {
                    Task { fehler = await b.anmelden(name: name, passwort: passwort); if fehler != nil { passwort = "" } }
                } label: {
                    HStack { if b.pruefeGerade { ProgressView().controlSize(.small) }; Text("Anmelden") }
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(GrosseSchaltflaeche())
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty || passwort.isEmpty || b.pruefeGerade)
            }
            .frame(width: 360)
            Spacer()
            Text("Passwort vergessen? Ein anderer Benutzer kann dir unter „Benutzer & Namen“ ein neues geben.")
                .font(.system(size: 13)).foregroundStyle(Farbe.textLeise)
                .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { if b.liste.count == 1 { name = b.liste[0].name } }
    }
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
