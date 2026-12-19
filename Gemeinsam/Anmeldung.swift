#if os(macOS)
import AppKit
#endif
import AufraeumerKern
import SwiftUI

/// Das App-Symbol.
struct AppSymbol: View {
    var groesse: CGFloat
    var body: some View {
        #if os(macOS)
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: groesse, height: groesse)
        #else
        Image(systemName: "folder.badge.gearshape")
            .font(.system(size: groesse * 0.55))
            .foregroundStyle(Farbe.akzent)
            .frame(width: groesse, height: groesse)
            .background(RoundedRectangle(cornerRadius: groesse * 0.22).fill(Farbe.flaeche))
        #endif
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
            AppSymbol(groesse: 96)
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
            .frame(maxWidth: 360)
            .padding(.horizontal, 20)
            Spacer()
            Text("Passwort vergessen? Ein anderer Benutzer kann dir unter „Benutzer“ ein neues geben.")
                .font(.system(size: 13)).foregroundStyle(Farbe.textLeise)
                .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { if b.liste.count == 1 { name = b.liste[0].name } }
    }
}

struct PasswortBlatt: View {
    @EnvironmentObject var b: BenutzerZustand
    let benutzer: Benutzer
    let fertig: () -> Void
    @State private var neu = ""
    @State private var wiederholung = ""
    @State private var fehler: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Neues Passwort für „\(benutzer.name)“").font(.system(size: 22, weight: .bold))
            Eingabefeld(titel: "Neues Passwort", text: $neu, geheim: true,
                        hinweis: "Mindestens \(Benutzerverwaltung.mindestlaenge) Zeichen.")
            Eingabefeld(titel: "Wiederholen", text: $wiederholung, geheim: true)
            if let fehler { Text(fehler).foregroundStyle(Farbe.rot) }
            HStack {
                Spacer()
                Button("Abbrechen", action: fertig).keyboardShortcut(.cancelAction)
                Button("Speichern") {
                    Task {
                        fehler = await b.passwortAendern(benutzer, neu: neu, wiederholung: wiederholung)
                        if fehler == nil { fertig() }
                    }
                }
                .buttonStyle(GrosseSchaltflaeche())
                .keyboardShortcut(.defaultAction)
                .disabled(neu.isEmpty || b.pruefeGerade)
            }
        }
        .padding(26)
        .frame(maxWidth: 480)
        .background(Farbe.hintergrund)
        .foregroundStyle(Farbe.text)
    }
}
