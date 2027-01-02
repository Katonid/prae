import Foundation

struct IMAPOrdner: Sendable, Equatable {
    enum Art: String, Sendable { case eingang, gesendet, alle, papierkorb, spam, entwuerfe, sonst }
    /// Name, wie ihn der Server erwartet (kodiert).
    var roh: String
    var name: String
    var art: Art
    var trenner = "/"

    init?(antwort k: [Knoten]) {
        // LIST (\HasNoChildren \Sent) "/" "Gesendet"
        guard k.count >= 4, let flaggen = k[1].liste, let roh = k[3].string else { return nil }
        let f = Set(flaggen.compactMap { $0.string?.lowercased() })
        if f.contains("\\noselect") || f.contains("\\nonexistent") { return nil }
        self.roh = roh
        name = Kodierung.ordnername(roh)
        let trenner = k[2].string ?? "/"
        self.trenner = trenner
        let kurz = (trenner.isEmpty ? name : name.components(separatedBy: trenner).last ?? name).lowercased()
        // Erst die Auskunft des Servers, sonst der Name.
        if roh.uppercased() == "INBOX" { art = .eingang }
        else if f.contains("\\all") { art = .alle }
        else if f.contains("\\sent") { art = .gesendet }
        else if f.contains("\\trash") { art = .papierkorb }
        else if f.contains("\\junk") { art = .spam }
        else if f.contains("\\drafts") { art = .entwuerfe }
        else if ["sent", "sent messages", "sent items", "sent mail", "gesendet", "gesendete objekte", "gesendete elemente", "gesendete nachrichten"].contains(kurz) { art = .gesendet }
        else if ["trash", "deleted messages", "deleted items", "papierkorb", "gelöscht", "gelöschte objekte", "gelöschte elemente"].contains(kurz) { art = .papierkorb }
        else if ["junk", "spam", "junk-e-mail", "spamverdacht", "werbung", "bulk mail", "unerwünscht"].contains(kurz) { art = .spam }
        else if ["drafts", "entwürfe", "entwurf", "draft", "outbox", "postausgang"].contains(kurz) { art = .entwuerfe }
        else { art = .sonst }
    }
}

struct Ordnerstand: Sendable { var anzahl = 0; var gueltigkeit = 0; var naechste = 0 }

/// Spricht IMAP. Ordner werden mit EXAMINE geöffnet und Mails mit BODY.PEEK
/// geholt: Auf dem Server ändert sich dadurch nichts, auch nicht „gelesen“.
/// Geschrieben wird nur mit `ablegen` (nach dem Versand) und `zurueckholen`
/// (aus dem Papierkorb, auf ausdrücklichen Wunsch).
final class IMAPVerbindung: @unchecked Sendable {
    private let leitung: Leitung
    private var nummer = 0
    private(set) var faehigkeiten: Set<String> = []
    private(set) var offen = ""

    init(server: String, port: Int) throws {
        leitung = try Leitung(server: server, port: port, absicherung: .fuer(server: server, port: port == 587 || port == 25 ? 993 : port))
    }

    static func anmelden(_ konto: Konto, passwort: String) async throws -> IMAPVerbindung {
        let v = try IMAPVerbindung(server: konto.server, port: konto.port)
        do {
            try await v.begruessen()
            try await v.anmelden(benutzer: konto.benutzer.isEmpty ? konto.adresse : konto.benutzer, passwort: passwort)
            return v
        } catch { v.leitung.schliessen(); throw error }
    }

    func schliessen() { leitung.schliessen() }
    func abmelden() async { _ = try? await befehl("LOGOUT"); leitung.schliessen() }

    func begruessen() async throws {
        try await leitung.oeffnen()
        let gruss = String(decoding: try await leitung.zeile(), as: UTF8.self)
        guard gruss.uppercased().hasPrefix("* OK") || gruss.uppercased().hasPrefix("* PREAUTH") else { throw Mailfehler.abgelehnt(gruss) }
        try await faehigkeitenHolen()
    }

    private func faehigkeitenHolen() async throws {
        for z in try await befehl("CAPABILITY") {
            let t = String(decoding: z, as: UTF8.self).uppercased().split(separator: " ").map(String.init)
            if t.first == "CAPABILITY" { faehigkeiten = Set(t.dropFirst()) }
        }
    }

    private func anmelden(benutzer: String, passwort: String) async throws {
        do {
            if faehigkeiten.contains("AUTH=PLAIN") {
                // Trägt als einziger Weg auch Umlaute im Passwort.
                let geheim = Data("\0\(benutzer)\0\(passwort)".utf8).base64EncodedString()
                _ = try await befehl("AUTHENTICATE PLAIN", nachfrage: Data((geheim + "\r\n").utf8))
            } else {
                _ = try await befehl("LOGIN \(Self.gefasst(benutzer)) \(Self.gefasst(passwort))")
            }
        } catch Mailfehler.abgelehnt(let s) { throw Mailfehler.anmeldung(s) }
        try await faehigkeitenHolen()
    }

    /// In Anführungszeichen; Steuerzeichen könnten sonst Befehle einschleusen.
    static func gefasst(_ s: String) -> String {
        "\"" + s.filter { !$0.isNewline && $0 != "\0" }.replacingOccurrences(of: "\u{5C}", with: "\u{5C}\u{5C}").replacingOccurrences(of: "\"", with: "\u{5C}\"") + "\""
    }

    /// Schickt einen Befehl und sammelt die Antworten (ohne „* “).
    @discardableResult
    private func befehl(_ text: String, nachfrage: Data? = nil) async throws -> [[UInt8]] {
        nummer += 1
        let marke = "S\(nummer)"
        try await leitung.senden("\(marke) \(text)")
        var antworten: [[UInt8]] = [], nachfrage = nachfrage
        while true {
            var z = try await leitung.zeile()
            // Endet eine Zeile auf {n}, folgen n Bytes und dann der Rest.
            while z.last == 125, let n = Self.literal(z) {
                z += [13, 10]
                z += try await leitung.bytes(n)
                z += try await leitung.zeile()
            }
            if z.starts(with: [42, 32]) { antworten.append(Array(z.dropFirst(2))); continue }
            if z.first == 43 {
                if let n = nachfrage { nachfrage = nil; try await leitung.senden(n) } else { try await leitung.senden("") }
                continue
            }
            let s = String(decoding: z, as: UTF8.self)
            guard s.hasPrefix(marke + " ") else {
                if antworten.isEmpty, s.isEmpty { continue }
                throw Mailfehler.unverstanden(String(s.prefix(200)))
            }
            let rest = s.dropFirst(marke.count + 1)
            if rest.uppercased().hasPrefix("OK") { return antworten }
            throw Mailfehler.abgelehnt(String(rest.drop { $0 != " " }.dropFirst().prefix(300)))
        }
    }

    private static func literal(_ z: [UInt8]) -> Int? {
        guard let auf = z.lastIndex(of: 123), auf < z.count - 2 else { return nil }
        let innen = z[(auf + 1)..<(z.count - 1)]
        guard innen.count < 11, innen.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { return nil }
        return Int(String(decoding: innen, as: UTF8.self))
    }

    func ordner() async throws -> [IMAPOrdner] {
        try await befehl("LIST \"\" \"*\"").compactMap { z in
            let k = Knoten.lesen(z)
            guard k.first?.string?.uppercased() == "LIST" else { return nil }
            return IMAPOrdner(antwort: k)
        }
    }

    func oeffnen(_ ordner: String, schreibend: Bool = false) async throws -> Ordnerstand {
        var s = Ordnerstand()
        offen = ""
        for z in try await befehl("\(schreibend ? "SELECT" : "EXAMINE") \(Self.gefasst(ordner))") {
            let t = String(decoding: z, as: UTF8.self).uppercased()
            func zahl(nach marke: String) -> Int? {
                t.range(of: marke).flatMap { Int(t[$0.upperBound...].prefix { $0.isNumber }) }
            }
            if t.hasSuffix(" EXISTS") { s.anzahl = Int(t.prefix { $0.isNumber }) ?? 0 }
            if let n = zahl(nach: "[UIDVALIDITY ") { s.gueltigkeit = n }
            if let n = zahl(nach: "[UIDNEXT ") { s.naechste = n }
        }
        offen = ordner
        return s
    }

    /// Wartet im geöffneten Ordner, bis eine Mail eintrifft (IMAP IDLE).
    /// Schweigt der Server neun Minuten, endet es mit `Mailfehler.zeit`; dann
    /// neu verbinden, denn stille Leitungen kappen Server und Router.
    func horchen() async throws {
        guard faehigkeiten.contains("IDLE") else { throw Mailfehler.abgelehnt("IDLE") }
        nummer += 1
        let marke = "S\(nummer)"
        try await leitung.senden("\(marke) IDLE")
        leitung.geduld = 9 * 60
        while true {
            let s = String(decoding: try await leitung.zeile(), as: UTF8.self).uppercased()
            if s.hasPrefix("* "), s.hasSuffix(" EXISTS") { break }
            if s.hasPrefix("* BYE") || s.hasPrefix(marke) { throw Mailfehler.abgelehnt(s) }
        }
        leitung.geduld = 60
        try await leitung.senden("DONE")
        while !String(decoding: try await leitung.zeile(), as: UTF8.self).hasPrefix(marke) {}
    }

    func alleNummern() async throws -> [Int] {
        var aus: [Int] = []
        for z in try await befehl("UID SEARCH ALL") where z.starts(with: Array("SEARCH".utf8)) || z.starts(with: Array("search".utf8)) {
            aus += String(decoding: z.dropFirst(6), as: UTF8.self).split(separator: " ").compactMap { Int($0) }
        }
        return aus
    }

    /// Ergebnis je Mail: Angabe (groß geschrieben) → Wert.
    func holen(_ nummern: [Int], _ was: String) async throws -> [Int: [String: Knoten]] {
        guard !nummern.isEmpty else { return [:] }
        var aus: [Int: [String: Knoten]] = [:]
        for z in try await befehl("UID FETCH \(Self.bereich(nummern)) (UID \(was))") {
            let k = Knoten.lesen(z)
            guard k.count >= 3, k[1].string?.uppercased() == "FETCH", let l = k[2].liste else { continue }
            var felder: [String: Knoten] = [:], i = 0
            while i + 1 < l.count { felder[(l[i].string ?? "").uppercased()] = l[i + 1]; i += 2 }
            if let n = felder["UID"]?.string.flatMap({ Int($0) }) { aus[n, default: [:]].merge(felder) { $1 } }
        }
        return aus
    }

    /// 1,2,3,7 → „1:3,7“
    static func bereich(_ n: [Int]) -> String {
        var teile: [String] = []
        let s = n.sorted()
        var i = 0
        while i < s.count {
            var j = i
            while j + 1 < s.count, s[j + 1] <= s[j] + 1 { j += 1 }
            teile.append(s[i] == s[j] ? "\(s[i])" : "\(s[i]):\(s[j])")
            i = j + 1
        }
        return teile.joined(separator: ",")
    }

    /// Legt eine Mail aus dem Papierkorb in einen anderen Ordner zurück.
    func zurueckholen(_ nummer: Int, aus korb: String, gueltigkeit: Int, nach ziel: String) async throws {
        let stand = try await oeffnen(korb, schreibend: true)
        // Danach wieder nur lesend öffnen, auch denselben Ordner.
        defer { offen = "" }
        // Nach neuer Nummerierung träfe die Nummer eine fremde Mail.
        guard stand.gueltigkeit == gueltigkeit, try await !holen([nummer], "FLAGS").isEmpty else {
            throw Mailfehler.abgelehnt("Die Mail liegt nicht mehr im Papierkorb. Bitte neue Mails abrufen.")
        }
        // Sonst nähme sie die Löschmarke mit und verschwände wieder.
        try await befehl("UID STORE \(nummer) -FLAGS.SILENT (\\Deleted)")
        if faehigkeiten.contains("MOVE") { try await befehl("UID MOVE \(nummer) \(Self.gefasst(ziel))"); return }
        try await befehl("UID COPY \(nummer) \(Self.gefasst(ziel))")
        // Die Kopie ist sicher; das Aufräumen im Papierkorb darf scheitern.
        // Ohne UIDPLUS träfe EXPUNGE auch andere Mails, dann bleibt sie liegen.
        _ = try? await befehl("UID STORE \(nummer) +FLAGS.SILENT (\\Deleted)")
        if faehigkeiten.contains("UIDPLUS") { _ = try? await befehl("UID EXPUNGE \(nummer)") }
    }

    /// Kopie einer verschickten Mail, als gelesen markiert.
    func ablegen(_ mail: Data, in ordner: String) async throws {
        try await befehl("APPEND \(Self.gefasst(ordner)) (\\Seen) {\(mail.count)}", nachfrage: mail + Data("\r\n".utf8))
    }
}
