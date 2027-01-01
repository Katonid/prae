import Foundation

/// Ein Mailkonto. Das Passwort steht NICHT hier, sondern im Schlüsselbund.
struct Konto: Codable, Identifiable, Equatable, Sendable {
    var id = UUID().uuidString
    var bezeichnung = ""
    var adresse = ""
    var benutzer = ""
    var server = ""
    var port = 993
    var versandserver = ""
    /// 465 = sofort verschlüsselt, 587 = STARTTLS.
    var versandport = 465
    /// Name, der beim Empfänger als Absender steht.
    var absendername = ""
    /// Weitere eigene Absenderadressen (Alias, alte Adressen).
    var weitereAdressen: [String] = []

    init(id: String = UUID().uuidString, bezeichnung: String = "", adresse: String = "", server: String = "", port: Int = 993,
         versandserver: String = "", versandport: Int = 465, absendername: String = "", weitereAdressen: [String] = []) {
        self.id = id; self.bezeichnung = bezeichnung; self.adresse = adresse; self.server = server; self.port = port
        self.versandserver = versandserver; self.versandport = versandport; self.absendername = absendername; self.weitereAdressen = weitereAdressen
    }

    var titel: String { bezeichnung.isEmpty ? adresse : bezeichnung }

    var eigeneAdressen: [String] {
        var alle = ([adresse] + weitereAdressen).map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { $0.contains("@") }
        // Google stellt an beide Schreibweisen zu.
        for a in alle {
            if a.hasSuffix("@gmail.com") { alle.append(a.replacingOccurrences(of: "@gmail.com", with: "@googlemail.com")) }
            if a.hasSuffix("@googlemail.com") { alle.append(a.replacingOccurrences(of: "@googlemail.com", with: "@gmail.com")) }
        }
        return Array(Set(alle)).sorted()
    }
}

/// Bekannte Anbieter: Serverdaten und was beim Passwort zu beachten ist.
struct Anbieter: Identifiable, Hashable, Sendable {
    var id: String { name }
    var name: String
    var domaenen: [String]
    var server: String
    var versand: String
    var versandport = 465
    var hinweis: String
    var adresse: String?
    /// Der Anbieter lässt die Anmeldung mit Passwort nicht zu.
    var gesperrt = false
    /// Das App-Passwort wird mit Leerzeichen angezeigt, gilt aber ohne.
    var ohneLeerzeichen = false
    /// Der Anbieter legt Verschicktes selbst unter „Gesendet“ ab.
    var legtSelbstAb = false

    static let alle: [Anbieter] = [
        Anbieter(name: "iCloud", domaenen: ["icloud.com", "me.com", "mac.com"], server: "imap.mail.me.com", versand: "smtp.mail.me.com", versandport: 587,
                 hinweis: "Apple verlangt ein „app-spezifisches Passwort“. Es wird unter account.apple.com → Anmeldung und Sicherheit erzeugt; das normale Passwort funktioniert hier nicht.",
                 adresse: "https://account.apple.com", ohneLeerzeichen: true),
        Anbieter(name: "Gmail", domaenen: ["gmail.com", "googlemail.com"], server: "imap.gmail.com", versand: "smtp.gmail.com",
                 hinweis: "Google verlangt ein „App-Passwort“ mit 16 Buchstaben. Voraussetzung ist die Bestätigung in zwei Schritten im Google-Konto.",
                 adresse: "https://myaccount.google.com/apppasswords", ohneLeerzeichen: true, legtSelbstAb: true),
        Anbieter(name: "GMX", domaenen: ["gmx.de", "gmx.net", "gmx.at", "gmx.ch", "gmx.info", "gmx.org", "gmx.eu"], server: "imap.gmx.net", versand: "mail.gmx.net",
                 hinweis: "In den GMX-Einstellungen muss unter „POP3/IMAP Abruf“ der Zugriff erlaubt sein. Mit Zwei-Faktor-Anmeldung ist ein anwendungsspezifisches Passwort nötig.",
                 adresse: "https://www.gmx.net"),
        Anbieter(name: "WEB.DE", domaenen: ["web.de", "email.de"], server: "imap.web.de", versand: "smtp.web.de", versandport: 587,
                 hinweis: "In den WEB.DE-Einstellungen muss unter „POP3/IMAP Abruf“ der Zugriff erlaubt sein. Mit Zwei-Faktor-Anmeldung ist ein anwendungsspezifisches Passwort nötig.",
                 adresse: "https://web.de"),
        Anbieter(name: "T-Online", domaenen: ["t-online.de", "magenta.de"], server: "secureimap.t-online.de", versand: "securesmtp.t-online.de",
                 hinweis: "Gebraucht wird das „Passwort für E-Mail-Programme“ aus dem Telekom-Kundencenter, nicht das Telekom-Login-Passwort."),
        Anbieter(name: "Yahoo", domaenen: ["yahoo.de", "yahoo.com", "ymail.com"], server: "imap.mail.yahoo.com", versand: "smtp.mail.yahoo.com",
                 hinweis: "Yahoo verlangt ein App-Passwort (Kontosicherheit → App-Passwort generieren).", ohneLeerzeichen: true),
        Anbieter(name: "freenet", domaenen: ["freenet.de"], server: "mx.freenet.de", versand: "mx.freenet.de", versandport: 587, hinweis: ""),
        Anbieter(name: "Posteo", domaenen: ["posteo.de", "posteo.net"], server: "posteo.de", versand: "posteo.de", hinweis: ""),
        Anbieter(name: "mailbox.org", domaenen: ["mailbox.org"], server: "imap.mailbox.org", versand: "smtp.mailbox.org", hinweis: ""),
        Anbieter(name: "IONOS (1&1)", domaenen: [], server: "imap.ionos.de", versand: "smtp.ionos.de", hinweis: ""),
        Anbieter(name: "STRATO", domaenen: [], server: "imap.strato.de", versand: "smtp.strato.de", hinweis: ""),
        Anbieter(name: "Outlook / Hotmail / Microsoft 365", domaenen: ["outlook.de", "outlook.com", "hotmail.com", "hotmail.de", "live.de", "live.com", "msn.com"],
                 server: "outlook.office365.com", versand: "smtp.office365.com", versandport: 587,
                 hinweis: "Microsoft lässt für diese Konten keine Anmeldung mit Passwort mehr zu. Sie lassen sich in dieser Fassung der App leider nicht einbinden.",
                 gesperrt: true),
    ]

    static func fuer(adresse: String) -> Anbieter? {
        guard let klammeraffe = adresse.lastIndex(of: "@") else { return nil }
        let domaene = adresse[adresse.index(after: klammeraffe)...].trimmingCharacters(in: .whitespaces).lowercased()
        return alle.first { $0.domaenen.contains(domaene) }
    }
    static func fuer(server: String) -> Anbieter? { alle.first { $0.server == server.lowercased() } }
}
