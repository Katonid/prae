import Foundation

/// Ein Fehler, den die DiskStation selbst gemeldet hat.
struct DSMFehler: Error, Equatable {
    var code: Int
    /// Dieselbe Nummer heißt bei der Anmeldung etwas anderes als bei Dateien.
    var anmeldung = false

    /// Sitzung abgelaufen oder unbekannt: neu anmelden und noch einmal.
    var sitzungWeg: Bool { !anmeldung && [106, 107, 119].contains(code) }
    var schonVorhanden: Bool { !anmeldung && [414, 1805].contains(code) }
    var platteVoll: Bool { !anmeldung && [415, 416].contains(code) }
    var brauchtCode: Bool { anmeldung && code == 403 }
    /// Weitere Versuche mit denselben Angaben sind zwecklos — und die
    /// DiskStation sperrt nach einigen davon die Adresse des Geräts.
    var zugangAbgelehnt: Bool { anmeldung && (400...411).contains(code) }

    var text: String {
        if anmeldung {
            switch code {
            case 400: return "Benutzername oder Kennwort stimmt nicht."
            case 401: return "Dieses Konto ist auf der DiskStation deaktiviert."
            case 402: return "Dieses Konto darf sich hier nicht anmelden. In DSM unter „Anwendungsberechtigungen“ die File Station erlauben."
            case 403: return "Die DiskStation verlangt den Code der Zwei-Faktor-Anmeldung."
            case 404: return "Der Code der Zwei-Faktor-Anmeldung stimmt nicht."
            case 406: return "Für dieses Konto muss erst die Zwei-Faktor-Anmeldung eingerichtet werden."
            case 407: return "Die DiskStation hat die Adresse dieses Geräts nach zu vielen Fehlversuchen gesperrt (Systemsteuerung → Sicherheit → Konto)."
            case 408, 409, 410: return "Das Kennwort ist abgelaufen und muss erst in DSM geändert werden."
            default: return "Die Anmeldung ist fehlgeschlagen (Fehler \(code))."
            }
        }
        switch code {
        case 102, 103, 104: return "Diese DiskStation kennt die nötige Funktion nicht. Ist die File Station eingeschaltet?"
        case 105, 407: return "Dafür fehlt diesem Konto die Berechtigung."
        case 106, 107, 119: return "Die Anmeldung ist abgelaufen."
        case 402: return "Die DiskStation ist gerade überlastet."
        case 408: return "Diesen Ordner gibt es auf der DiskStation nicht."
        case 411: return "Der Zielordner lässt sich nicht beschreiben."
        case 414, 1805: return "Eine Datei dieses Namens gibt es dort schon."
        case 415: return "Das Kontingent dieses Kontos auf der DiskStation ist aufgebraucht."
        case 416: return "Auf der DiskStation ist kein Speicherplatz mehr frei."
        case 418, 419: return "Die DiskStation nimmt diesen Namen nicht an."
        case 1804: return "Die Datei ist zu groß für das Laufwerk der DiskStation."
        default: return "Die DiskStation meldet Fehler \(code)."
        }
    }
}

enum Antwort {
    struct Unlesbar: Error {}

    /// Liest `{"success":…}`. Wirft `DSMFehler`, wenn die DiskStation
    /// ablehnt, und `Unlesbar`, wenn gar kein JSON kam (z. B. die
    /// Fehlerseite eines Reverse Proxys).
    static func lesen(_ daten: Data, anmeldung: Bool = false) throws -> [String: Any] {
        guard let alles = (try? JSONSerialization.jsonObject(with: daten)) as? [String: Any],
              let erfolg = alles["success"] as? Bool else { throw Unlesbar() }
        guard erfolg else {
            let fehler = alles["error"] as? [String: Any]
            var code = fehler?["code"] as? Int ?? 100
            // 1100 („Ordner nicht angelegt“) sagt für sich nichts; der
            // eigentliche Grund steht eine Ebene tiefer.
            if code >= 1000, code != 1805, let innen = (fehler?["errors"] as? [[String: Any]])?.first?["code"] as? Int {
                code = innen
            }
            throw DSMFehler(code: code, anmeldung: anmeldung)
        }
        return alles["data"] as? [String: Any] ?? [:]
    }
}
