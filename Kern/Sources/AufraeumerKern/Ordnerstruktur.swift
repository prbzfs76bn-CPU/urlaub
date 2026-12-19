import Foundation

/// Ein Ordner in der Zielstruktur. Hauptordner und Unterordner haben denselben Aufbau.
public struct Ordner: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    /// Wörter, an denen Inhalte für diesen Ordner erkannt werden (Groß-/Kleinschreibung egal).
    public var stichwoerter: [String]
    /// Für welche Dokumentarten dieser Unterordner zuständig ist (z. B. Rechnungen → „Rechnungen“).
    public var arten: [Dokumentart]
    /// Dateien bekommen hier zusätzlich einen Jahresordner (…/Rechnungen/2026).
    public var jahresordner: Bool
    /// Rangfolge bei Hauptordnern: höher gewinnt bei Überschneidungen (Verein/Firma vor Finanzen vor Privat).
    public var rang: Int
    /// Hierher wird nur nach ausdrücklicher Rückfrage verschoben (Archiv).
    public var nurNachRueckfrage: Bool
    public var unterordner: [Ordner]

    public init(
        id: UUID = UUID(), name: String, stichwoerter: [String] = [], arten: [Dokumentart] = [],
        jahresordner: Bool = false, rang: Int = 0, nurNachRueckfrage: Bool = false, unterordner: [Ordner] = []
    ) {
        self.id = id
        self.name = name
        self.stichwoerter = stichwoerter
        self.arten = arten
        self.jahresordner = jahresordner
        self.rang = rang
        self.nurNachRueckfrage = nurNachRueckfrage
        self.unterordner = unterordner
    }
}

/// Die komplette, vom Benutzer bearbeitbare Ordnerstruktur.
public struct Ordnerstruktur: Codable, Hashable, Sendable {
    public var hauptordner: [Ordner]
    /// Name des Hauptordners, der genommen wird, wenn nichts passt.
    public var standardHauptordner: String
    /// Name des Hauptordners für private Fotos und Videos ohne Vereins-/Firmenbezug.
    public var fotoHauptordner: String

    public init(hauptordner: [Ordner], standardHauptordner: String, fotoHauptordner: String) {
        self.hauptordner = hauptordner
        self.standardHauptordner = standardHauptordner
        self.fotoHauptordner = fotoHauptordner
    }

    /// Sucht einen Ordner (beliebig tief) und liefert den Namenspfad dorthin.
    public func pfad(zu id: UUID) -> [String]? {
        func suche(_ liste: [Ordner], _ bisher: [String]) -> [String]? {
            for o in liste {
                if o.id == id { return bisher + [o.name] }
                if let p = suche(o.unterordner, bisher + [o.name]) { return p }
            }
            return nil
        }
        return suche(hauptordner, [])
    }

    public func ordner(id: UUID) -> Ordner? {
        func suche(_ liste: [Ordner]) -> Ordner? {
            for o in liste {
                if o.id == id { return o }
                if let f = suche(o.unterordner) { return f }
            }
            return nil
        }
        return suche(hauptordner)
    }

    public func hauptordner(namens name: String) -> Ordner? {
        hauptordner.first { $0.name == name }
    }

    /// Alle Pfade (für Auswahllisten), z. B. ["Firma", "Rechnungen"].
    public var allePfade: [(id: UUID, pfad: [String])] {
        var out: [(UUID, [String])] = []
        func gehe(_ liste: [Ordner], _ bisher: [String]) {
            for o in liste {
                out.append((o.id, bisher + [o.name]))
                gehe(o.unterordner, bisher + [o.name])
            }
        }
        gehe(hauptordner, [])
        return out.map { (id: $0.0, pfad: $0.1) }
    }

    /// Ändert einen Ordner an beliebiger Stelle.
    public mutating func aendere(id: UUID, _ aenderung: (inout Ordner) -> Void) {
        func gehe(_ liste: inout [Ordner]) -> Bool {
            for i in liste.indices {
                if liste[i].id == id { aenderung(&liste[i]); return true }
                if gehe(&liste[i].unterordner) { return true }
            }
            return false
        }
        _ = gehe(&hauptordner)
    }

    /// Entfernt einen Ordner aus der Struktur (nicht von der Festplatte).
    public mutating func entferne(id: UUID) {
        func gehe(_ liste: inout [Ordner]) {
            liste.removeAll { $0.id == id }
            for i in liste.indices { gehe(&liste[i].unterordner) }
        }
        gehe(&hauptordner)
    }

    public mutating func fuegeUnterordnerHinzu(_ neu: Ordner, in elternId: UUID?) {
        guard let elternId else { hauptordner.append(neu); return }
        aendere(id: elternId) { $0.unterordner.append(neu) }
    }
}

// MARK: - Vorlage

/// Die eigenen Namen. Sie stehen nicht im Programmcode, sondern werden beim ersten Start
/// eingegeben und nur auf dem Mac gespeichert.
public struct Profil: Codable, Hashable, Sendable {
    /// z. B. „Schützenverein Musterdorf e.V.“
    public var verein: String
    /// z. B. „Firma Max Muster“
    public var firma: String
    /// Name der Inhaberin/des Inhabers, z. B. „Max Muster“ (steht oft als Empfänger auf Briefen)
    public var inhaber: String
    /// Optionaler Geschäftszweig der Firma mit eigenen Unterordnern, z. B. „Gartenhandel“
    public var zweig: String
    /// Weitere Wörter, an denen Firmenpost zu erkennen ist (z. B. Markenname, Kundennummer)
    public var firmenStichwoerter: [String]

    public init(verein: String, firma: String, inhaber: String = "", zweig: String = "", firmenStichwoerter: [String] = []) {
        self.verein = verein
        self.firma = firma
        self.inhaber = inhaber
        self.zweig = zweig
        self.firmenStichwoerter = firmenStichwoerter
    }

    public static let leer = Profil(verein: "Verein", firma: "Firma")

    static let allgemeineWoerter: Set<String> = ["schützenverein", "schuetzenverein", "verein", "e.v.", "ev", "von", "und", "der", "die", "das", "firma", "gmbh", "kg", "ohg", "e.k.", "inh."]

    /// Unterscheidende Teile eines Namens, z. B. „Eintracht“ und „Musterdorf“ aus „Schützenverein Eintracht-Musterdorf e.V.“
    static func namensteile(_ name: String) -> [String] {
        name.lowercased()
            .split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "/" || $0 == "," })
            .map(String.init)
            .filter { $0.count >= 4 && !allgemeineWoerter.contains($0) }
    }

    static func varianten(_ w: String) -> [String] {
        let v = w.replacingOccurrences(of: "ß", with: "ss")
        return v == w ? [w] : [w, v]
    }

    public var vereinStichwoerter: [String] {
        let name = verein.trimmingCharacters(in: .whitespaces).lowercased()
        return Array(Set([name] + Profil.namensteile(verein))).filter { !$0.isEmpty }.sorted()
    }

    /// Bewusst nicht der Inhabername allein: auch private Post ist so adressiert.
    public var firmaStichwoerter: [String] {
        var w = [firma.trimmingCharacters(in: .whitespaces).lowercased()]
        let z = zweig.trimmingCharacters(in: .whitespaces).lowercased()
        if !z.isEmpty { w += Profil.varianten(z) }
        w += firmenStichwoerter.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        return Array(Set(w.filter { $0.count >= 3 })).sorted()
    }

    /// Eigene Namen: tauchen meist als Empfänger auf und werden nie als Absender verwendet.
    public var eigeneNamen: [String] {
        var n = Profil.namensteile(verein) + ["schützenverein"]
        let i = inhaber.trimmingCharacters(in: .whitespaces).lowercased()
        if !i.isEmpty { n.append(i) }
        let f = firma.trimmingCharacters(in: .whitespaces).lowercased()
        if !f.isEmpty { n.append(f) }
        return Array(Set(n)).sorted()
    }
}

public extension Ordnerstruktur {
    static var vorlage: Ordnerstruktur { vorlage(.leer) }

    /// Die Startstruktur laut Projektauftrag. Alles ist in der App änderbar.
    static func vorlage(_ profil: Profil) -> Ordnerstruktur {
        Ordnerstruktur(
            hauptordner: [
                Ordner(
                    name: profil.verein,
                    stichwoerter: profil.vereinStichwoerter + ["schützenverein", "schützenfest",
                                   "schuetzenfest", "königsschießen", "vogelschießen", "pokalschießen", "schießstand",
                                   "schützenbruder", "schützenschwester", "schützenkönig", "schützen"],
                    rang: 30,
                    unterordner: [
                        Ordner(name: "Vorstand und Verwaltung", stichwoerter: ["vorstand", "satzung", "vereinsregister", "amtsgericht", "geschäftsordnung"]),
                        Ordner(name: "Schützenfeste", stichwoerter: ["schützenfest", "schuetzenfest", "königsschießen", "vogelschießen", "festumzug", "königspaar"], jahresordner: true),
                        Ordner(name: "Veranstaltungen", stichwoerter: ["veranstaltung", "feier", "ball", "ausflug", "weihnachtsfeier", "jubiläum"]),
                        Ordner(name: "Finanzen", stichwoerter: ["kasse", "kassenbericht", "beitrag", "beiträge", "spende", "haushalt"],
                               arten: [.rechnung, .gutschrift, .mahnung, .kontoauszug, .quittung], jahresordner: true),
                        Ordner(name: "Mitglieder", stichwoerter: ["mitglied", "mitgliedsantrag", "aufnahmeantrag", "mitgliederliste", "austritt", "beitrittserklärung"]),
                        Ordner(name: "Pokalschießen", stichwoerter: ["pokalschießen", "pokal", "schießergebnis", "ergebnisliste", "wettkampf"]),
                        Ordner(name: "Werbung und Plakate", stichwoerter: ["plakat", "flyer", "werbung", "anzeige", "aushang"]),
                        Ordner(name: "Protokolle", stichwoerter: ["protokoll", "niederschrift", "versammlung", "sitzung"], arten: [.protokoll]),
                        Ordner(name: "Schriftverkehr", arten: [.brief, .einladung]),
                        Ordner(name: "Fotos", arten: [.foto, .video], jahresordner: true),
                    ]
                ),
                Ordner(
                    name: profil.firma,
                    stichwoerter: profil.firmaStichwoerter,
                    rang: 30,
                    unterordner: [
                        Ordner(name: "Steuern", stichwoerter: ["umsatzsteuer-voranmeldung", "umsatzsteuervoranmeldung", "gewerbesteuer", "steuerbescheid", "finanzamt", "elster"],
                               arten: [.steuer], jahresordner: true),
                        Ordner(name: "Abrechnungen", stichwoerter: ["lohnabrechnung", "gehaltsabrechnung", "abrechnung", "lohnjournal"],
                               arten: [.abrechnung], jahresordner: true),
                        Ordner(name: "Rechnungen", arten: [.rechnung, .gutschrift, .mahnung, .quittung], jahresordner: true),
                        Ordner(name: "Kunden", stichwoerter: ["kunde", "kundin", "auftrag", "angebot"], arten: [.angebot]),
                        Ordner(name: "Lieferanten", stichwoerter: ["lieferant", "lieferschein", "bestellung"], arten: [.lieferschein]),
                        Ordner(name: "Verträge", arten: [.vertrag, .kuendigung]),
                        Ordner(name: "Verwaltung", arten: [.brief, .einladung, .protokoll]),
                    ] + zweigOrdner(profil)
                ),
                Ordner(
                    name: "Fahrzeuge",
                    stichwoerter: ["kfz", "fahrzeug", "kennzeichen", "fahrzeugschein", "zulassungsbescheinigung", "tüv", "hauptuntersuchung",
                                   "autohaus", "kfz-werkstatt", "inspektion", "kfz-steuer", "kraftfahrzeugsteuer", "kfz-versicherung", "fahrzeugbrief"],
                    rang: 20
                ),
                Ordner(
                    name: "Finanzen",
                    stichwoerter: ["kontoauszug", "sparkasse", "volksbank", "kreditkarte", "depot", "darlehen", "kredit", "einkommensteuer",
                                   "steuerbescheid", "finanzamt", "lohnsteuer", "rente", "rentenversicherung"],
                    rang: 10,
                    unterordner: [
                        Ordner(name: "Bank", arten: [.kontoauszug], jahresordner: true),
                        Ordner(name: "Steuern", arten: [.steuer], jahresordner: true),
                        Ordner(name: "Rechnungen", arten: [.rechnung, .gutschrift, .mahnung, .quittung], jahresordner: true),
                        Ordner(name: "Versicherungen", stichwoerter: ["versicherung", "police", "versicherungsschein", "beitragsrechnung"], arten: [.versicherung]),
                    ]
                ),
                Ordner(
                    name: "Privat",
                    stichwoerter: ["privat", "familie", "geburtstag", "urlaub", "arzt", "krankenkasse", "miete", "vermieter"],
                    rang: 0,
                    unterordner: [
                        Ordner(name: "Familie", stichwoerter: ["familie", "geburtstag", "hochzeit", "taufe", "schule", "kindergarten"]),
                        Ordner(name: "Gesundheit", stichwoerter: ["arzt", "praxis", "krankenkasse", "rezept", "befund", "apotheke", "krankenhaus"]),
                        Ordner(name: "Wohnen", stichwoerter: ["miete", "vermieter", "nebenkosten", "stromrechnung", "stromabrechnung", "erdgas", "wasserversorgung", "stadtwerke", "handwerker"]),
                        Ordner(name: "Verträge", arten: [.vertrag, .kuendigung]),
                        Ordner(name: "Schriftverkehr", arten: [.brief, .einladung]),
                    ]
                ),
                Ordner(name: "Fotos und Videos", rang: 0),
                Ordner(name: "Archiv", rang: -10, nurNachRueckfrage: true),
            ],
            standardHauptordner: "Privat",
            fotoHauptordner: "Fotos und Videos"
        )
    }

    /// Geschäftszweig der Firma mit eigenen Unterordnern (nur wenn angegeben).
    static func zweigOrdner(_ profil: Profil) -> [Ordner] {
        let z = profil.zweig.trimmingCharacters(in: .whitespaces)
        guard !z.isEmpty else { return [] }
        // Für einen Blumenhandel helfen typische Wörter aus der Branche.
        let zusatz = z.lowercased().contains("blume")
            ? ["blumen", "pflanzen", "schnittblumen", "floristik", "gärtnerei", "großmarkt"] : []
        return [
            Ordner(
                name: z,
                stichwoerter: Profil.varianten(z.lowercased()) + Profil.namensteile(z) + zusatz,
                unterordner: [
                    Ordner(name: "Rechnungen", arten: [.rechnung, .gutschrift, .mahnung, .quittung], jahresordner: true),
                    Ordner(name: "Lieferanten", stichwoerter: ["lieferant", "lieferschein"], arten: [.lieferschein]),
                    Ordner(name: "Kunden und Aufträge", stichwoerter: ["kunde", "auftrag", "bestellung"], arten: [.angebot]),
                    Ordner(name: "Fotos", arten: [.foto, .video], jahresordner: true),
                ]
            ),
        ]
    }
}

public extension Ordnerstruktur {
    /// Übernimmt geänderte Namen in eine bestehende (evtl. selbst angepasste) Struktur,
    /// ohne die übrigen Ordner zu verändern.
    mutating func uebernehme(profil neu: Profil, statt alt: Profil) {
        func ersetze(_ o: inout Ordner, alteWoerter: [String], neueWoerter: [String], name: String) {
            o.name = name
            let weg = Set(alteWoerter)
            o.stichwoerter = o.stichwoerter.filter { !weg.contains($0) }
            for w in neueWoerter.reversed() where !o.stichwoerter.contains(w) { o.stichwoerter.insert(w, at: 0) }
        }
        if let i = hauptordner.firstIndex(where: { $0.name == alt.verein }) {
            ersetze(&hauptordner[i], alteWoerter: alt.vereinStichwoerter, neueWoerter: neu.vereinStichwoerter, name: neu.verein)
        }
        guard let f = hauptordner.firstIndex(where: { $0.name == alt.firma }) else { return }
        ersetze(&hauptordner[f], alteWoerter: alt.firmaStichwoerter, neueWoerter: neu.firmaStichwoerter, name: neu.firma)
        let altZ = alt.zweig.trimmingCharacters(in: .whitespaces), neuZ = neu.zweig.trimmingCharacters(in: .whitespaces)
        if !altZ.isEmpty, let z = hauptordner[f].unterordner.firstIndex(where: { $0.name == altZ }) {
            if !neuZ.isEmpty {
                ersetze(&hauptordner[f].unterordner[z], alteWoerter: Profil.varianten(altZ.lowercased()) + Profil.namensteile(altZ),
                        neueWoerter: Profil.varianten(neuZ.lowercased()) + Profil.namensteile(neuZ), name: neuZ)
            }
            // Zweig gelöscht: Ordner bleibt in der Struktur, der Benutzer kann ihn selbst entfernen.
        } else if !neuZ.isEmpty, !hauptordner[f].unterordner.contains(where: { $0.name == neuZ }) {
            hauptordner[f].unterordner += Ordnerstruktur.zweigOrdner(neu)
        }
    }
}
