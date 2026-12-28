import Foundation

/// Baut den Rumpf einer Übertragung (RFC 1867), wie ihn
/// `SYNO.FileStation.Upload` erwartet: erst die Angaben, die Datei zuletzt.
enum Formular {
    static func kopf(grenze: String, felder: [(String, String)], dateiname: String) -> Data {
        var text = ""
        for (name, wert) in felder {
            text += "--\(grenze)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(wert)\r\n"
        }
        let sicher = dateiname.replacingOccurrences(of: "\"", with: "_")
        text += "--\(grenze)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(sicher)\"\r\n"
        text += "Content-Type: application/octet-stream\r\n\r\n"
        return Data(text.utf8)
    }

    static func fuss(grenze: String) -> Data { Data("\r\n--\(grenze)--\r\n".utf8) }

    /// Für Adressen und Anmeldedaten. Lässt nur durch, was nirgends eine
    /// Bedeutung hat — ein „&“ oder „+“ im Kennwort käme sonst falsch an.
    static func kodiert(_ text: String) -> String {
        let erlaubt = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return text.addingPercentEncoding(withAllowedCharacters: erlaubt) ?? ""
    }

    static func anfrage(_ felder: [(String, String)]) -> String {
        felder.map { kodiert($0.0) + "=" + kodiert($0.1) }.joined(separator: "&")
    }

    /// Pfade schreibt die DSM-Schnittstelle als JSON-Text in Anführungszeichen;
    /// so stört auch ein Komma im Ordnernamen nicht.
    static func json(_ text: String) -> String {
        var ergebnis = "\""
        for zeichen in text.unicodeScalars {
            // Anführungszeichen, Schrägstrich rückwärts und Steuerzeichen.
            if zeichen.value < 32 || zeichen.value == 34 || zeichen.value == 92 {
                ergebnis += String(format: "\\u%04x", zeichen.value)
            } else {
                ergebnis.unicodeScalars.append(zeichen)
            }
        }
        return ergebnis + "\""
    }
    static func json(_ texte: [String]) -> String { "[" + texte.map { json($0) }.joined(separator: ",") + "]" }
}
