import AufraeumerKern
import SwiftUI

/// Benutzer verwalten und die eigenen Namen ändern.
struct BenutzerAnsicht: View {
    @EnvironmentObject var z: AppZustand
    @EnvironmentObject var b: BenutzerZustand
    @State private var profil = ProfilEingabe()
    @State private var neuName = ""
    @State private var neuPasswort = ""
    @State private var neuWiederholung = ""
    @State private var neuFehler: String?
    @State private var passwortFuer: Benutzer?
    @State private var entfernen: Benutzer?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Seitenkopf(titel: "Benutzer & Namen",
                           untertitel: "Wer die App öffnen darf und wie deine Bereiche heißen. Alles bleibt nur auf diesem Mac.")

                Karte(titel: "Benutzer", symbol: "person.2") {
                    ForEach(b.liste) { u in
                        HStack {
                            Image(systemName: "person.crop.circle").font(.system(size: 22)).foregroundStyle(Farbe.akzent)
                            Text(u.name).font(.system(size: 16, weight: .semibold))
                            if u.id == b.angemeldet?.id { Text("(angemeldet)").foregroundStyle(Farbe.textLeise) }
                            Spacer()
                            Button("Passwort ändern") { passwortFuer = u }
                            Button("Entfernen", role: .destructive) { entfernen = u }.disabled(b.liste.count < 2)
                        }
                        .foregroundStyle(Farbe.text)
                        .padding(.vertical, 4)
                    }
                    Divider()
                    Text("Neuen Benutzer anlegen").font(.system(size: 15, weight: .semibold)).foregroundStyle(Farbe.text)
                    HStack(alignment: .top, spacing: 12) {
                        Eingabefeld(titel: "Name", text: $neuName)
                        Eingabefeld(titel: "Passwort", text: $neuPasswort, geheim: true)
                        Eingabefeld(titel: "Wiederholen", text: $neuWiederholung, geheim: true)
                    }
                    if let neuFehler { Text(neuFehler).foregroundStyle(Farbe.rot) }
                    Button("Benutzer anlegen") {
                        Task {
                            neuFehler = await b.anlegen(name: neuName, passwort: neuPasswort, wiederholung: neuWiederholung)
                            if neuFehler == nil {
                                z.statusText = "Benutzer „\(neuName)“ angelegt."
                                neuName = ""; neuPasswort = ""; neuWiederholung = ""
                            }
                        }
                    }
                    .buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                    .disabled(neuName.isEmpty || neuPasswort.isEmpty || b.pruefeGerade)
                }

                Karte(titel: "Deine Bereiche", symbol: "folder") {
                    ProfilFormular(p: $profil)
                    Text("Beim Speichern werden die Ordner in der Struktur umbenannt. Selbst angelegte Ordner bleiben erhalten. Bereits einsortierte Ordner auf der Festplatte werden nicht umbenannt.")
                        .font(.system(size: 13)).foregroundStyle(Farbe.textLeise)
                    Button("Namen speichern") {
                        z.einrichten(profil.profil)
                        z.statusText = "Namen gespeichert."
                    }
                    .buttonStyle(GrosseSchaltflaeche())
                    .disabled(!profil.gueltig || (z.profil.map { ProfilEingabe($0) } == profil))
                }

                Button {
                    b.abmelden()
                } label: { Label("Abmelden", systemImage: "lock") }
                    .buttonStyle(GrosseSchaltflaeche(farbe: Farbe.gelb, gefuellt: false))
                Text("Die App meldet dich automatisch ab, wenn sie \(Int(BenutzerZustand.sperreNachMinuten)) Minuten nicht benutzt wurde.")
                    .font(.system(size: 13)).foregroundStyle(Farbe.textLeise)
            }
            .padding(28)
        }
        .onAppear { if let p = z.profil { profil = ProfilEingabe(p) } }
        .sheet(item: $passwortFuer) { u in PasswortBlatt(benutzer: u) { passwortFuer = nil } }
        .confirmationDialog("Benutzer entfernen?", isPresented: Binding(get: { entfernen != nil }, set: { if !$0 { entfernen = nil } })) {
            Button("„\(entfernen?.name ?? "")“ entfernen", role: .destructive) {
                if let u = entfernen { z.meldung = b.entfernen(u) }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Der Benutzer kann sich danach nicht mehr anmelden. Dateien und Protokoll bleiben unverändert.")
        }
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
        .frame(width: 480)
        .background(Farbe.hintergrund)
        .foregroundStyle(Farbe.text)
    }
}
