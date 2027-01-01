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
    /// Endungen der Posteingangsserver (MX) eigener Domains bei diesem Anbieter.
    var posteingang: [String] = []
    /// Der Posteingangsserver ist zugleich IMAP- und SMTP-Server.
    var serverIstPosteingang = false

    private static let postfach = "Gebraucht werden Mailadresse und Passwort des Postfachs, nicht das Kundenlogin."

    static let alle: [Anbieter] = [
        Anbieter(name: "iCloud", domaenen: ["icloud.com", "me.com", "mac.com"], server: "imap.mail.me.com", versand: "smtp.mail.me.com", versandport: 587,
                 hinweis: "Apple verlangt ein „app-spezifisches Passwort“. Es wird unter account.apple.com → Anmeldung und Sicherheit erzeugt; das normale Passwort funktioniert hier nicht.",
                 adresse: "https://account.apple.com", ohneLeerzeichen: true, posteingang: ["mail.icloud.com"]),
        Anbieter(name: "Gmail", domaenen: ["gmail.com", "googlemail.com"], server: "imap.gmail.com", versand: "smtp.gmail.com",
                 hinweis: "Google verlangt ein „App-Passwort“ mit 16 Buchstaben. Voraussetzung ist die Bestätigung in zwei Schritten im Google-Konto.",
                 adresse: "https://myaccount.google.com/apppasswords", ohneLeerzeichen: true, legtSelbstAb: true, posteingang: ["google.com", "googlemail.com"]),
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
        Anbieter(name: "Posteo", domaenen: ["posteo.de", "posteo.net"], server: "posteo.de", versand: "posteo.de", hinweis: "", posteingang: ["posteo.de"]),
        Anbieter(name: "mailbox.org", domaenen: ["mailbox.org"], server: "imap.mailbox.org", versand: "smtp.mailbox.org", hinweis: "", posteingang: ["mailbox.org"]),
        Anbieter(name: "IONOS (1&1)", domaenen: ["online.de", "onlinehome.de"], server: "imap.ionos.de", versand: "smtp.ionos.de", hinweis: postfach, posteingang: ["kundenserver.de", "ionos.de", "ionos.com", "1and1.com"]),
        Anbieter(name: "STRATO", domaenen: [], server: "imap.strato.de", versand: "smtp.strato.de", hinweis: postfach, posteingang: ["rzone.de"]),
        Anbieter(name: "ALL-INKL", domaenen: [], server: "", versand: "", hinweis: "Der Server heißt wie dein KAS-Login, zum Beispiel w0123456.kasserver.com. " + postfach, posteingang: ["kasserver.com"], serverIstPosteingang: true),
        Anbieter(name: "Hetzner", domaenen: [], server: "mail.your-server.de", versand: "mail.your-server.de", hinweis: postfach, posteingang: ["your-server.de"]),
        Anbieter(name: "domainfactory", domaenen: [], server: "sslin.df.eu", versand: "sslout.df.eu", hinweis: postfach, posteingang: ["ispgateway.de"]),
        Anbieter(name: "one.com", domaenen: [], server: "imap.one.com", versand: "send.one.com", hinweis: postfach, posteingang: ["one.com"]),
        Anbieter(name: "1blu", domaenen: [], server: "imap.1blu.de", versand: "smtp.1blu.de", hinweis: postfach, posteingang: ["1blu.de"]),
        Anbieter(name: "Hostinger", domaenen: [], server: "imap.hostinger.com", versand: "smtp.hostinger.com", hinweis: postfach, posteingang: ["hostinger.com"]),
        Anbieter(name: "Infomaniak", domaenen: ["ik.me"], server: "mail.infomaniak.com", versand: "mail.infomaniak.com", hinweis: postfach, posteingang: ["infomaniak.ch", "infomaniak.com"]),
        Anbieter(name: "OVH", domaenen: [], server: "ssl0.ovh.net", versand: "ssl0.ovh.net", hinweis: postfach, posteingang: ["ovh.net"]),
        Anbieter(name: "Vodafone / Arcor", domaenen: ["vodafone.de", "vodafonemail.de", "arcor.de", "kabelmail.de", "unitybox.de"], server: "imap.vodafonemail.de", versand: "smtp.vodafonemail.de", hinweis: ""),
        Anbieter(name: "o2", domaenen: ["o2mail.de", "o2online.de"], server: "imap.o2mail.de", versand: "smtp.o2mail.de", hinweis: ""),
        Anbieter(name: "EWE", domaenen: ["ewe.net", "ewetel.net"], server: "imap.ewe.net", versand: "smtp.ewe.net", hinweis: ""),
        Anbieter(name: "NetCologne", domaenen: ["netcologne.de"], server: "imap.netcologne.de", versand: "smtp.netcologne.de", hinweis: ""),
        Anbieter(name: "Bluewin (Swisscom)", domaenen: ["bluewin.ch"], server: "imaps.bluewin.ch", versand: "smtpauths.bluewin.ch", hinweis: ""),
        Anbieter(name: "mail.de", domaenen: ["mail.de"], server: "imap.mail.de", versand: "smtp.mail.de", hinweis: ""),
        Anbieter(name: "mail.com", domaenen: ["mail.com", "email.com"], server: "imap.mail.com", versand: "smtp.mail.com", hinweis: "In den Einstellungen von mail.com muss der Zugriff über IMAP erlaubt sein."),
        Anbieter(name: "AOL", domaenen: ["aol.com", "aol.de"], server: "imap.aol.com", versand: "smtp.aol.com", hinweis: "AOL verlangt ein App-Passwort (Kontosicherheit → App-Passwort generieren).", ohneLeerzeichen: true),
        Anbieter(name: "Fastmail", domaenen: ["fastmail.com", "fastmail.fm"], server: "imap.fastmail.com", versand: "smtp.fastmail.com", hinweis: "Fastmail verlangt ein App-Passwort (Einstellungen → Datenschutz & Sicherheit).", ohneLeerzeichen: true, posteingang: ["messagingengine.com"]),
        Anbieter(name: "Zoho", domaenen: ["zohomail.eu"], server: "imap.zoho.eu", versand: "smtp.zoho.eu", hinweis: "In den Zoho-Einstellungen muss IMAP eingeschaltet sein. Mit Zwei-Faktor-Anmeldung ist ein App-Passwort nötig.", posteingang: ["zoho.eu"]),
        Anbieter(name: "Outlook / Hotmail / Microsoft 365", domaenen: ["outlook.de", "outlook.com", "hotmail.com", "hotmail.de", "live.de", "live.com", "msn.com"],
                 server: "outlook.office365.com", versand: "smtp.office365.com", versandport: 587,
                 hinweis: "Microsoft lässt für diese Konten keine Anmeldung mit Passwort mehr zu. Sie lassen sich in dieser Fassung der App leider nicht einbinden.",
                 gesperrt: true, posteingang: ["protection.outlook.com"]),
    ]

    static func fuer(adresse: String) -> Anbieter? {
        guard let klammeraffe = adresse.lastIndex(of: "@") else { return nil }
        let domaene = adresse[adresse.index(after: klammeraffe)...].trimmingCharacters(in: .whitespaces).lowercased()
        return alle.first { $0.domaenen.contains(domaene) }
    }
    static func fuer(server: String) -> Anbieter? {
        let s = server.lowercased()
        return s.isEmpty ? nil : alle.first { $0.server == s || ($0.serverIstPosteingang && $0.gehoert(s)) }
    }
    static func fuer(posteingang s: String) -> Anbieter? { alle.first { $0.gehoert(s.lowercased()) } }
    private func gehoert(_ s: String) -> Bool { posteingang.contains { s == $0 || s.hasSuffix("." + $0) } }
}
