import Foundation

struct Dateianhang: Identifiable, Sendable, Equatable {
    var id = UUID()
    var name: String
    var art: String
    var daten: Data
}

/// Eine zu verschickende Mail.
struct Ausgang: Sendable {
    var von: Adresse
    var an: [Adresse] = []
    var kopie: [Adresse] = []
    var blindkopie: [Adresse] = []
    var betreff = ""
    var text = ""
    var anhaenge: [Dateianhang] = []
    /// Message-IDs, auf die geantwortet wird, die direkte zuletzt.
    var bezug: [String] = []
    var datum = Date()
    var kennung: String

    init(von: Adresse) {
        self.von = von
        kennung = "<\(UUID().uuidString.lowercased())@\(von.adresse.split(separator: "@").last ?? "localhost")>"
    }

    var empfaenger: [String] { Array(Set((an + kopie + blindkopie).map(\.adresse))).sorted() }

    /// Die Mail im Übertragungsformat. Blindkopien stehen nur in der Fassung
    /// für den eigenen Ordner „Gesendet“.
    func daten(mitBlindkopie: Bool) -> Data {
        var k: [String] = []
        func adressfeld(_ l: [Adresse]) -> String {
            l.map { a in
                guard !a.name.isEmpty else { return a.adresse }
                let n = Kodierung.alsKopfwort(a.name)
                return (n.hasPrefix("=?") ? n : "\"" + n.replacingOccurrences(of: "\u{5C}", with: "\u{5C}\u{5C}").replacingOccurrences(of: "\"", with: "\u{5C}\"") + "\"") + " <\(a.adresse)>"
            }.joined(separator: ",\r\n ")
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
        k.append("Date: \(f.string(from: datum))")
        k.append("From: \(adressfeld([von]))")
        if !an.isEmpty { k.append("To: \(adressfeld(an))") }
        if !kopie.isEmpty { k.append("Cc: \(adressfeld(kopie))") }
        if mitBlindkopie, !blindkopie.isEmpty { k.append("Bcc: \(adressfeld(blindkopie))") }
        k.append("Subject: \(Kodierung.alsKopfwort(betreff))")
        k.append("Message-ID: \(kennung)")
        if let letzte = bezug.last {
            k.append("In-Reply-To: \(letzte)")
            k.append("References: \(bezug.suffix(20).joined(separator: "\r\n "))")
        }
        k.append("MIME-Version: 1.0")
        let textteil = "Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\n"
            + Kodierung.alsDruckbar(text.replacingOccurrences(of: "\r\n", with: "\n")) + "\r\n"
        var d = Data()
        if anhaenge.isEmpty {
            d.append(Data((k.joined(separator: "\r\n") + "\r\n" + textteil).utf8))
            return d
        }
        let grenze = "=_\(UUID().uuidString)"
        k.append("Content-Type: multipart/mixed; boundary=\"\(grenze)\"")
        d.append(Data((k.joined(separator: "\r\n") + "\r\n\r\n--\(grenze)\r\n" + textteil).utf8))
        for a in anhaenge {
            let erlaubt = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._")
            let prozent = a.name.addingPercentEncoding(withAllowedCharacters: erlaubt) ?? "Anhang"
            d.append(Data("--\(grenze)\r\nContent-Type: \(a.art)\r\nContent-Transfer-Encoding: base64\r\nContent-Disposition: attachment;\r\n filename*=utf-8''\(prozent)\r\n\r\n".utf8))
            d.append(a.daten.base64EncodedData(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed]))
            d.append(Data("\r\n".utf8))
        }
        d.append(Data("--\(grenze)--\r\n".utf8))
        return d
    }
}

enum SMTP {
    /// Meldet an, ohne etwas zu verschicken — für die Prüfung beim Einrichten.
    static func pruefen(_ konto: Konto, passwort: String) async throws {
        let l = try await anmelden(konto, passwort: passwort)
        try? await l.senden("QUIT"); l.schliessen()
    }

    static func senden(_ mail: Ausgang, konto: Konto, passwort: String) async throws {
        let l = try await anmelden(konto, passwort: passwort)
        defer { l.schliessen() }
        try await sage(l, "MAIL FROM:<\(sauber(mail.von.adresse))>", erwartet: "2")
        // Erst wenn ALLE Empfänger angenommen sind, wird verschickt.
        for e in mail.empfaenger {
            do { try await sage(l, "RCPT TO:<\(sauber(e))>", erwartet: "2") }
            catch Mailfehler.abgelehnt(let s) { throw Mailfehler.abgelehnt("\(e) – \(s)") }
        }
        try await sage(l, "DATA", erwartet: "3")
        try await l.senden(punkte(mail.daten(mitBlindkopie: false)))
        do {
            try await l.senden(".")
            let (code, text) = try await antwort(l)
            guard code.hasPrefix("2") else { throw Mailfehler.abgelehnt(text) }
        } catch let f as Mailfehler {
            if case .abgelehnt = f { throw f }
            throw Mailfehler.versandUnklar
        } catch { throw Mailfehler.versandUnklar }
        try? await l.senden("QUIT")
    }

    private static func sauber(_ s: String) -> String { s.filter { !$0.isNewline && !$0.isWhitespace && $0 != "<" && $0 != ">" } }

    /// Zeilen, die mit einem Punkt beginnen, bekommen einen zweiten —
    /// ein einzelner Punkt beendet die Mail.
    static func punkte(_ d: Data) -> Data {
        var aus = Data(); aus.reserveCapacity(d.count + 64)
        var anfang = true
        for b in d { if anfang, b == 46 { aus.append(46) }; aus.append(b); anfang = b == 10 }
        return aus
    }

    private static func antwort(_ l: Leitung) async throws -> (String, String) {
        var zeilen: [String] = []
        while true {
            let z = String(decoding: try await l.zeile(), as: UTF8.self)
            zeilen.append(String(z.dropFirst(4)))
            guard z.count >= 3 else { throw Mailfehler.unverstanden(z) }
            if z.dropFirst(3).first != "-" { return (String(z.prefix(3)), zeilen.joined(separator: "\n")) }
        }
    }

    @discardableResult
    private static func sage(_ l: Leitung, _ befehl: String, erwartet: String) async throws -> String {
        try await l.senden(befehl)
        let (code, text) = try await antwort(l)
        guard code.hasPrefix(erwartet) else { throw Mailfehler.abgelehnt("\(text) (\(code))") }
        return text
    }

    /// Verbindet und liefert die Fähigkeiten nach der Verschlüsselung.
    static func verbinden(server: String, port: Int) async throws -> (Leitung, String) {
        let art = Absicherung.fuer(server: server, port: port)
        let l = try Leitung(server: server, port: port, absicherung: art)
        do {
            try await l.oeffnen()
            // Bei STARTTLS ist die Begrüßung schon im Klartextteil gewesen.
            if art != .starttls {
                let (code, text) = try await antwort(l)
                guard code == "220" else { throw Mailfehler.abgelehnt(text) }
            }
            return (l, try await sage(l, "EHLO localhost", erwartet: "2"))
        } catch { l.schliessen(); throw error }
    }

    private static func anmelden(_ k: Konto, passwort: String) async throws -> Leitung {
        let (l, kann) = try await verbinden(server: k.versandserver, port: k.versandport)
        do {
            let benutzer = k.benutzer.isEmpty ? k.adresse : k.benutzer
            let wege = kann.uppercased().split(separator: "\n").first { $0.hasPrefix("AUTH") } ?? ""
            func b64(_ s: String) -> String { Data(s.utf8).base64EncodedString() }
            if wege.contains("PLAIN") || !wege.contains("LOGIN") {
                try await sage(l, "AUTH PLAIN \(b64("\0\(benutzer)\0\(passwort)"))", erwartet: "2")
            } else {
                try await sage(l, "AUTH LOGIN", erwartet: "3")
                try await sage(l, b64(benutzer), erwartet: "3")
                try await sage(l, b64(passwort), erwartet: "2")
            }
            return l
        } catch Mailfehler.abgelehnt(let s) { l.schliessen(); throw Mailfehler.anmeldung(s) }
        catch { l.schliessen(); throw error }
    }
}
