import Foundation

/// Eine erkannte Textzeile. `rahmen` ist RELATIV zum Bild (0…1) und — wie
/// bei Vision — von UNTEN links gemessen.
struct Textzeile: Sendable, Equatable {
    struct Wort: Sendable, Equatable {
        var text: String
        var x: Double, y: Double, breite: Double, hoehe: Double
    }
    var text: String
    var x: Double, y: Double, breite: Double, hoehe: Double
    var woerter: [Wort]

    /// Abstand der Oberkante vom oberen Bildrand (0 = ganz oben).
    var oben: Double { 1 - (y + hoehe) }
}

/// Reine Textarbeit, ohne Oberfläche (mit Tests).
enum Textwerkzeuge {

    /// Die Wörter einer Zeile: alles zwischen Leerraum. Satzzeichen bleiben
    /// am Wort — „12,50 €" sind zwei Wörter, „Rechnung:" ist eins.
    static func woerter(in text: String) -> [Range<String.Index>] {
        var ergebnis: [Range<String.Index>] = []
        var anfang: String.Index?
        var i = text.startIndex
        while i < text.endIndex {
            if text[i].isWhitespace {
                if let a = anfang { ergebnis.append(a..<i); anfang = nil }
            } else if anfang == nil {
                anfang = i
            }
            i = text.index(after: i)
        }
        if let a = anfang { ergebnis.append(a..<text.endIndex) }
        return ergebnis
    }

    /// Ein Name für das Dokument aus dem gelesenen Text: die auffälligste
    /// Zeile im oberen Teil der Seite — meist Absender oder Überschrift
    /// („Stadtwerke Musterstadt", „Quittung", „Rechnung").
    ///
    /// Übergangen werden Zeilen mit weniger als vier Buchstaben, Zeilen,
    /// die überwiegend aus Ziffern bestehen (Datum, Beträge, Nummern),
    /// Anschriftzeilen (Postleitzahl) und Kontaktzeilen.
    static func namensvorschlag(_ zeilen: [Textzeile]) -> String? {
        var bester: (text: String, wert: Double)?
        for z in zeilen where z.oben < 0.45 {
            let text = z.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let buchstaben = text.filter(\.isLetter).count
            let ziffern = text.filter(\.isNumber).count
            guard buchstaben >= 4, ziffern * 2 < buchstaben else { continue }
            let klein = text.lowercased()
            // Wortanfänge, damit „Musterstadt" nicht an „USt" scheitert.
            let kontakt = ["tel", "fax", "www", "http", "e-mail", "email", "seite", "ust-id", "ustid", "ust.-id",
                           "steuer-nr", "steuernummer", "iban", "bic"]
            let woerter = klein.split(whereSeparator: { !$0.isLetter && $0 != "-" && $0 != "." })
            if klein.contains("@") || woerter.contains(where: { w in kontakt.contains { w.hasPrefix($0) } }) { continue }
            if text.range(of: #"\b\d{5}\b"#, options: .regularExpression) != nil { continue }
            // Größere Schrift und weiter oben zählen mehr.
            let wert = z.hoehe * (1.6 - z.oben)
            if wert > (bester?.wert ?? 0) { bester = (text, wert) }
        }
        guard let b = bester?.text else { return nil }
        return gekuerzt(schoen(b), auf: 48)
    }

    /// GROSSBUCHSTABEN werden zu „Großbuchstaben", sonst bleibt alles.
    static func schoen(_ text: String) -> String {
        let buchstaben = text.filter(\.isLetter)
        guard buchstaben.count >= 4, buchstaben == buchstaben.uppercased() else { return text }
        return text.lowercased().split(separator: " ", omittingEmptySubsequences: true)
            .map { w in w.prefix(1).uppercased() + w.dropFirst() }
            .joined(separator: " ")
    }

    static func gekuerzt(_ text: String, auf laenge: Int) -> String {
        guard text.count > laenge else { return text }
        let stueck = text.prefix(laenge)
        if let leer = stueck.lastIndex(of: " "), stueck.distance(from: stueck.startIndex, to: leer) > laenge / 2 {
            return String(stueck[..<leer])
        }
        return String(stueck)
    }

    /// Ein Dateiname ohne Zeichen, die Dateien-App oder iCloud stören
    /// („/", „:", Steuerzeichen, Punkt am Anfang).
    static func bereinigt(_ name: String) -> String {
        let verboten = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters).union(.newlines)
        var s = name.unicodeScalars.map { verboten.contains($0) ? " " : String($0) }.joined()
        while s.contains("  ") { s = s.replacingOccurrences(of: "  ", with: " ") }
        s = s.trimmingCharacters(in: .whitespaces)
        while s.hasPrefix(".") { s.removeFirst() }
        return gekuerzt(s.trimmingCharacters(in: .whitespaces), auf: 90)
    }

    /// „2026-12-18 Stadtwerke" — das Datum vorn sortiert in der Dateien-App.
    static func dateiname(name: String, datum: Date?, kalender: Calendar = .current) -> String {
        let sauber = bereinigt(name)
        guard let datum else { return sauber.isEmpty ? "Scan" : sauber }
        let t = kalender.dateComponents([.year, .month, .day], from: datum)
        let tag = String(format: "%04d-%02d-%02d", t.year ?? 0, t.month ?? 0, t.day ?? 0)
        return sauber.isEmpty ? "\(tag) Scan" : "\(tag) \(sauber)"
    }

    /// Das Datum vorn im Dateinamen („2026-11-26 Bescheid") — damit
    /// ordnet die Ablage ein Dokument nach dem Datum des SCHREIBENS ein,
    /// nicht nach dem Tag des Scannens (seit 1.0.8).
    static func datumImNamen(_ name: String, kalender: Calendar = .current) -> Date? {
        let teile = name.prefix(11)
        guard teile.count >= 10 else { return nil }
        let z = Array(teile)
        guard z[4] == "-", z[7] == "-", teile.count == 10 || z[10] == " ",
              let j = Int(String(z[0..<4])), let m = Int(String(z[5..<7])), let t = Int(String(z[8..<10])),
              (1900...2200).contains(j), (1...12).contains(m), (1...31).contains(t) else { return nil }
        return kalender.date(from: DateComponents(year: j, month: m, day: t, hour: 12))
    }

    /// Ein Name, der in `vorhanden` noch nicht vorkommt: „Name", „Name (2)" …
    static func frei(_ name: String, vorhanden: Set<String>) -> String {
        guard vorhanden.contains(name.lowercased()) else { return name }
        var n = 2
        while vorhanden.contains("\(name) (\(n))".lowercased()) { n += 1 }
        return "\(name) (\(n))"
    }
}
