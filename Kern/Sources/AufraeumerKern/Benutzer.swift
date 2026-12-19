import Foundation

/// Ein Benutzer der App. Das Passwort wird nie gespeichert, nur ein abgeleiteter Prüfwert (PBKDF2-SHA256 mit Salz).
public struct Benutzer: Codable, Hashable, Identifiable, Sendable {
    public var id: String { name.lowercased() }
    public var name: String
    public var salz: Data
    public var pruefwert: Data
    public var runden: Int
    public var angelegt: Date
}

public enum BenutzerFehler: LocalizedError, Equatable {
    case nameLeer, nameVergeben, passwortZuKurz, unbekannt, letzterBenutzer, falschesPasswort

    public var errorDescription: String? {
        switch self {
        case .nameLeer: "Bitte einen Namen eingeben."
        case .nameVergeben: "Diesen Namen gibt es schon."
        case .passwortZuKurz: "Das Passwort muss mindestens \(Benutzerverwaltung.mindestlaenge) Zeichen haben."
        case .unbekannt: "Diesen Benutzer gibt es nicht."
        case .letzterBenutzer: "Der letzte Benutzer kann nicht entfernt werden, sonst käme niemand mehr in die App."
        case .falschesPasswort: "Name oder Passwort stimmt nicht."
        }
    }
}

/// Verwaltet die Benutzer in einer Datei auf dem Mac.
public final class Benutzerverwaltung: @unchecked Sendable {
    public static let mindestlaenge = 6
    public let datei: URL
    public private(set) var benutzer: [Benutzer] = []
    let runden: Int
    private let lock = NSLock()

    public init(datei: URL, runden: Int = 60_000) {
        self.datei = datei
        self.runden = runden
        if let d = try? Data(contentsOf: datei), let b = try? JSONDecoder().decode([Benutzer].self, from: d) { benutzer = b }
    }

    public var istLeer: Bool { benutzer.isEmpty }

    public func anlegen(name: String, passwort: String) throws {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { throw BenutzerFehler.nameLeer }
        guard passwort.count >= Self.mindestlaenge else { throw BenutzerFehler.passwortZuKurz }
        lock.lock(); defer { lock.unlock() }
        guard !benutzer.contains(where: { $0.id == n.lowercased() }) else { throw BenutzerFehler.nameVergeben }
        let salz = Kryptografie.zufall(16)
        benutzer.append(Benutzer(name: n, salz: salz, pruefwert: Kryptografie.pbkdf2(passwort: passwort, salz: salz, runden: runden),
                                 runden: runden, angelegt: Date()))
        try speichern()
    }

    /// Prüft Name und Passwort. Gibt den Benutzer zurück, wenn beides stimmt.
    public func anmelden(name: String, passwort: String) throws -> Benutzer {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let b = benutzer.first(where: { $0.id == n }) else {
            // gleiche Rechenzeit wie bei bekanntem Namen, damit man Namen nicht erraten kann
            _ = Kryptografie.pbkdf2(passwort: passwort, salz: Data(count: 16), runden: runden)
            throw BenutzerFehler.falschesPasswort
        }
        let wert = Kryptografie.pbkdf2(passwort: passwort, salz: b.salz, runden: b.runden)
        guard Kryptografie.gleich(wert, b.pruefwert) else { throw BenutzerFehler.falschesPasswort }
        return b
    }

    public func passwortAendern(name: String, neu: String) throws {
        guard neu.count >= Self.mindestlaenge else { throw BenutzerFehler.passwortZuKurz }
        lock.lock(); defer { lock.unlock() }
        guard let i = benutzer.firstIndex(where: { $0.id == name.lowercased() }) else { throw BenutzerFehler.unbekannt }
        let salz = Kryptografie.zufall(16)
        benutzer[i].salz = salz
        benutzer[i].runden = runden
        benutzer[i].pruefwert = Kryptografie.pbkdf2(passwort: neu, salz: salz, runden: runden)
        try speichern()
    }

    public func entfernen(name: String) throws {
        lock.lock(); defer { lock.unlock() }
        guard benutzer.contains(where: { $0.id == name.lowercased() }) else { throw BenutzerFehler.unbekannt }
        guard benutzer.count > 1 else { throw BenutzerFehler.letzterBenutzer }
        benutzer.removeAll { $0.id == name.lowercased() }
        try speichern()
    }

    private func speichern() throws {
        try FileManager.default.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(benutzer).write(to: datei, options: [.atomic])
        #if os(macOS) || os(Linux)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: datei.path)
        #endif
    }
}

/// SHA-256, HMAC und PBKDF2 ohne Zusatzbibliotheken (laufen auf Mac, iPhone und Linux gleich).
public enum Kryptografie {
    static let k: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ]

    @inline(__always) static func rotr(_ x: UInt32, _ n: UInt32) -> UInt32 { (x >> n) | (x << (32 - n)) }

    public static func sha256(_ eingabe: [UInt8]) -> [UInt8] {
        var h: [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
        var m = eingabe
        let bitLaenge = UInt64(eingabe.count) * 8
        m.append(0x80)
        while m.count % 64 != 56 { m.append(0) }
        for i in (0..<8).reversed() { m.append(UInt8((bitLaenge >> (UInt64(i) * 8)) & 0xff)) }
        var w = [UInt32](repeating: 0, count: 64)
        for block in stride(from: 0, to: m.count, by: 64) {
            for i in 0..<16 {
                let j = block + i * 4
                w[i] = UInt32(m[j]) << 24 | UInt32(m[j + 1]) << 16 | UInt32(m[j + 2]) << 8 | UInt32(m[j + 3])
            }
            for i in 16..<64 {
                let s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3)
                let s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10)
                w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
            }
            var a = h[0], b = h[1], c = h[2], d = h[3], e = h[4], f = h[5], g = h[6], hh = h[7]
            for i in 0..<64 {
                let s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25)
                let ch = (e & f) ^ (~e & g)
                let t1 = hh &+ s1 &+ ch &+ k[i] &+ w[i]
                let s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22)
                let maj = (a & b) ^ (a & c) ^ (b & c)
                let t2 = s0 &+ maj
                hh = g; g = f; f = e; e = d &+ t1; d = c; c = b; b = a; a = t1 &+ t2
            }
            h[0] = h[0] &+ a; h[1] = h[1] &+ b; h[2] = h[2] &+ c; h[3] = h[3] &+ d
            h[4] = h[4] &+ e; h[5] = h[5] &+ f; h[6] = h[6] &+ g; h[7] = h[7] &+ hh
        }
        return h.flatMap { v in (0..<4).reversed().map { UInt8((v >> (UInt32($0) * 8)) & 0xff) } }
    }

    public static func hmac(schluessel: [UInt8], nachricht: [UInt8]) -> [UInt8] {
        var key = schluessel.count > 64 ? sha256(schluessel) : schluessel
        key += [UInt8](repeating: 0, count: 64 - key.count)
        let innen = sha256(key.map { $0 ^ 0x36 } + nachricht)
        return sha256(key.map { $0 ^ 0x5c } + innen)
    }

    /// PBKDF2-HMAC-SHA256, 32 Byte.
    public static func pbkdf2(passwort: String, salz: Data, runden: Int) -> Data {
        let p = Array(passwort.utf8)
        // Schlüssel vorab auf 64 Byte bringen (wie HMAC es tut), dann innen/außen vorberechnen
        var key = p.count > 64 ? sha256(p) : p
        key += [UInt8](repeating: 0, count: 64 - key.count)
        let ipad = key.map { $0 ^ 0x36 }, opad = key.map { $0 ^ 0x5c }
        func mac(_ n: [UInt8]) -> [UInt8] { sha256(opad + sha256(ipad + n)) }
        var u = mac(Array(salz) + [0, 0, 0, 1])
        var t = u
        if runden > 1 {
            for _ in 1..<runden {
                u = mac(u)
                for i in 0..<32 { t[i] ^= u[i] }
            }
        }
        return Data(t)
    }

    /// Vergleich in konstanter Zeit.
    public static func gleich(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var d: UInt8 = 0
        for (x, y) in zip(a, b) { d |= x ^ y }
        return d == 0
    }

    public static func zufall(_ n: Int) -> Data {
        var g = SystemRandomNumberGenerator()
        return Data((0..<n).map { _ in UInt8.random(in: 0...255, using: &g) })
    }
}
