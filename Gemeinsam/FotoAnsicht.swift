import AufraeumerKern
import SwiftUI

/// Fotoprüfung für Mac und iPhone: automatisch nach festen Regeln oder von Hand.
struct FotoAnsicht: View {
    @EnvironmentObject var f: FotoZustand
    /// Auf dem iPhone gibt es zusätzlich „Für den Mac“.
    var mitFuerDenMac = false
    @State private var art: Fotogruppe.Art = .doppelt
    @State private var meldung: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Seitenkopf(titel: "Fotos prüfen",
                           untertitel: "Ein Klick räumt alle Fotos nach deinen Regeln auf. Die Originale der behaltenen Fotos bleiben unverändert.")
                Karte(titel: "Alle Fotos automatisch aufräumen", symbol: "wand.and.stars") {
                    Toggle("Doppelte Fotos löschen (das beste bleibt)", isOn: $f.regeln.doppelteLoeschen)
                    Toggle("Serienbilder: nur das beste behalten", isOn: $f.regeln.serienbilderLoeschen)
                    Toggle("Unscharfe Fotos löschen", isOn: $f.regeln.unscharfeLoeschen)
                    Toggle("Bildschirmfotos löschen", isOn: $f.regeln.bildschirmfotosLoeschen)
                    Toggle("Alben für Ausflüge und Feste anlegen", isOn: $f.regeln.albenAnlegen)
                    Text("Gelöschte Fotos liegen noch 30 Tage im Album „Zuletzt gelöscht“ der Fotos-App und lassen sich dort wiederherstellen. Apple fragt beim Löschen einmal nach – bitte „Löschen“ bestätigen.")
                        .font(.system(size: 13)).foregroundStyle(Farbe.textLeise)
                    Button {
                        Task { meldung = await f.automatischAufraeumen() }
                    } label: {
                        Label("Alle Fotos jetzt aufräumen", systemImage: "sparkles")
                    }
                    .buttonStyle(GrosseSchaltflaeche())
                    .disabled(f.laeuft)
                    .accessibilityIdentifier("fotos-aufraeumen")
                }
                .foregroundStyle(Farbe.text)
                Karte(titel: "Selbst ansehen", symbol: "eye") {
                    Picker("Zeitraum", selection: $f.zeitraum) {
                        ForEach(FotoZustand.Zeitraum.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .disabled(f.laeuft)
                    HStack {
                        if f.laeuft {
                            Button("Abbrechen") { f.abbrechen() }.buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                        } else {
                            Button { f.analysieren() } label: { Label("Fotos prüfen", systemImage: "photo.on.rectangle.angled") }
                                .buttonStyle(GrosseSchaltflaeche())
                        }
                    }
                    if f.laeuft { ProgressView(value: f.fortschritt) }
                    if !f.status.isEmpty { Text(f.status).foregroundStyle(Farbe.textLeise) }
                }
                if let meldung {
                    Text(meldung).foregroundStyle(Farbe.gruen)
                }
                if !f.gruppen.isEmpty {
                    artWahl
                    Text(art.erklaerung).foregroundStyle(Farbe.textLeise)
                    let liste = f.gruppen(art)
                    if liste.isEmpty {
                        Karte { Text("Hier gibt es nichts zu tun.").foregroundStyle(Farbe.textLeise) }
                    }
                    ForEach(liste.prefix(40)) { g in GruppenKarte(g: g, mitFuerDenMac: mitFuerDenMac, meldung: $meldung) }
                    if liste.count > 40 {
                        Text("Weitere \(liste.count - 40) Gruppen erscheinen, wenn du diese erledigt hast.").foregroundStyle(Farbe.textLeise)
                    }
                }
            }
            .padding(24)
        }
        .background(Farbe.hintergrund)
    }

    var artWahl: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Fotogruppe.Art.allCases, id: \.self) { a in
                    let n = f.gruppen(a).count
                    Button { art = a } label: {
                        Text("\(a.titel) (\(n))")
                            .font(.system(size: 15, weight: .semibold))
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .foregroundStyle(art == a ? Color.black.opacity(0.85) : Farbe.text)
                            .background(Capsule().fill(art == a ? Farbe.akzent : Farbe.flaeche))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct GruppenKarte: View {
    @EnvironmentObject var f: FotoZustand
    let g: Fotogruppe
    let mitFuerDenMac: Bool
    @Binding var meldung: String?
    @State private var albumName = ""
    @State private var bestaetigen: String?

    var body: some View {
        Karte(titel: g.titel, symbol: symbol) {
            AlleKeineKnoepfe(keineText: "Keine", alle: { f.setzeAlle(g, true) }, keine: { f.setzeAlle(g, false) })
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                ForEach(g.fotos.prefix(60), id: \.self) { id in
                    Button { f.umschalten(g, id) } label: {
                        Miniatur(id: id)
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: f.istAusgewaehlt(g, id) ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 20))
                                    .foregroundStyle(f.istAusgewaehlt(g, id) ? Farbe.akzent : Color.white)
                                    .shadow(radius: 2)
                                    .padding(4)
                            }
                            .overlay(alignment: .bottomLeading) {
                                if id == g.bestes {
                                    Label("Behalten", systemImage: "star.fill")
                                        .font(.system(size: 11, weight: .bold))
                                        .padding(.horizontal, 6).padding(.vertical, 3)
                                        .background(Capsule().fill(Farbe.gruen))
                                        .foregroundStyle(.black)
                                        .padding(4)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            if g.fotos.count > 60 { Text("… und \(g.fotos.count - 60) weitere").foregroundStyle(Farbe.textLeise) }
            let n = g.fotos.filter { f.istAusgewaehlt(g, $0) }.count
            if g.art == .ereignis {
                TextField("Name des Albums", text: $albumName)
                    .textFieldStyle(.roundedBorder)
                    .onAppear { if albumName.isEmpty { albumName = g.titel } }
                Button("Album mit \(n) Fotos anlegen") { bestaetigen = albumName }
                    .buttonStyle(GrosseSchaltflaeche())
                    .disabled(n == 0 || albumName.trimmingCharacters(in: .whitespaces).isEmpty)
            } else {
                Button("\(n) ausgewählte ins Album „\(FotoZustand.pruefAlbum)“") { bestaetigen = FotoZustand.pruefAlbum }
                    .buttonStyle(GrosseSchaltflaeche(gefuellt: false))
                    .disabled(n == 0)
            }
            if mitFuerDenMac {
                Button("\(n) ausgewählte „\(FotoZustand.macAlbum)“") { bestaetigen = FotoZustand.macAlbum }
                    .buttonStyle(GrosseSchaltflaeche(farbe: Farbe.gelb, gefuellt: false))
                    .disabled(n == 0)
            }
        }
        .confirmationDialog("Album anlegen?", isPresented: Binding(get: { bestaetigen != nil }, set: { if !$0 { bestaetigen = nil } })) {
            Button("Ins Album „\(bestaetigen ?? "")“ legen") {
                if let name = bestaetigen { Task { meldung = await f.inAlbum(g, name: name) } }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text(hinweis)
        }
    }

    var hinweis: String {
        if bestaetigen == FotoZustand.pruefAlbum {
            return "Die Fotos werden nur in ein Album gelegt. Öffne danach die Fotos-App und entscheide dort selbst, was du löschen möchtest."
        }
        if bestaetigen == FotoZustand.macAlbum {
            return "Mit iCloud-Fotos erscheint das Album auch auf deinem Mac. Die Fotos selbst bleiben unverändert."
        }
        return "Die Fotos selbst bleiben unverändert."
    }

    var symbol: String {
        switch g.art {
        case .doppelt: "square.on.square"
        case .aehnlich: "square.stack.3d.up"
        case .screenshots: "rectangle.dashed"
        case .unscharf: "camera.metering.unknown"
        case .grosseVideos: "film"
        case .ereignis: "rectangle.stack.badge.plus"
        }
    }
}
