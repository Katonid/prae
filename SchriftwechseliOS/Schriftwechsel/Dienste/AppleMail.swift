#if os(macOS)
import AppKit

/// Fragt Apple Mail nach den eingerichteten Konten (nur auf dem Mac; iOS
/// bietet dafür nichts). Passwörter gibt Mail nicht heraus.
enum AppleMail {
    /// Felder mit Zeichen 31, Konten mit Zeichen 30 getrennt. Jede Angabe
    /// einzeln absichern: Je nach Kontoart fehlt die eine oder andere.
    static let skript = """
    set feld to character id 31
    set satz to character id 30
    set aus to ""
    with timeout of 60 seconds
        tell application "Mail"
            repeat with k in (every account)
                set {n, u, s, p, v, sv, sp, a} to {"", "", "", "", "", "", "", ""}
                try
                    set n to (name of k) as text
                end try
                try
                    set u to (user name of k) as text
                end try
                try
                    set s to (server name of k) as text
                end try
                try
                    set p to (port of k) as text
                end try
                try
                    set v to (full name of k) as text
                end try
                try
                    repeat with e in (email addresses of k)
                        set a to a & (e as text) & " "
                    end repeat
                end try
                try
                    set sv to (server name of delivery account of k) as text
                end try
                try
                    set sp to (port of delivery account of k) as text
                end try
                set aus to aus & n & feld & u & feld & s & feld & p & feld & v & feld & a & feld & sv & feld & sp & satz
            end repeat
        end tell
    end timeout
    return aus
    """

    @MainActor static func konten() throws -> [Konto] {
        var f: NSDictionary?
        guard let text = NSAppleScript(source: skript)?.executeAndReturnError(&f).stringValue else {
            let nummer = f?[NSAppleScript.errorNumber] as? Int ?? 0
            if nummer == -1743 {
                throw Mailfehler.abgelehnt("Der Zugriff auf Apple Mail ist nicht erlaubt. Einschalten unter Systemeinstellungen → Datenschutz & Sicherheit → Automation → Schriftwechsel.")
            }
            throw Mailfehler.abgelehnt("Apple Mail gibt keine Auskunft (\(nummer)).")
        }
        return lesen(text)
    }

    static func lesen(_ text: String) -> [Konto] {
        text.split(separator: "\u{1E}").compactMap { satz in
            let t = satz.split(separator: "\u{1F}", omittingEmptySubsequences: false).map { s -> String in
                let w = s.trimmingCharacters(in: .whitespacesAndNewlines)
                return w == "missing value" ? "" : w
            }
            guard t.count == 8 else { return nil }
            var adressen = t[5].split(separator: " ").map(String.init).filter { $0.contains("@") }
            if adressen.isEmpty, t[1].contains("@") { adressen = [t[1]] }
            guard let erste = adressen.first else { return nil }
            var k = Konto(bezeichnung: t[0], adresse: erste, absendername: t[4], weitereAdressen: Array(adressen.dropFirst()))
            if let a = Anbieter.fuer(adresse: erste) ?? Anbieter.fuer(server: t[2]) {
                // Mail nennt bei iCloud u. a. interne Server; bekannt ist besser.
                k.server = a.server; k.versandserver = a.versand; k.versandport = a.versandport
            } else {
                k.server = t[2]; k.versandserver = t[6]
                // 143 hieße unverschlüsselt begonnen — das kann die App nicht.
                if let p = Int(t[3]), p > 0, p != 143 { k.port = p }
                if let p = Int(t[7]), p == 465 || p == 587 { k.versandport = p } else { k.versandport = 587 }
                if t[1] != erste { k.benutzer = t[1] }
            }
            return k
        }
    }
}
#endif
