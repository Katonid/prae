import Foundation

/// Macht aus Text Suchwörter. Dieselbe Faltung gilt für Index UND Anfrage —
/// wer hier etwas ändert, muss `fassung` erhöhen (der Index wird neu gebaut).
///
/// - klein geschrieben, ä→ae, ö→oe, ü→ue, ß→ss, é→e, ﬁ→fi
/// - Silbentrennung am Zeilenende wird zusammengezogen
enum Textfaltung {
    static let fassung = 1
    /// Längere „Wörter“ sind Datenmüll (Base64 …) und kommen nicht in den Index.
    static let hoechstlaenge = 80

    struct Wort: Equatable {
        var text: String
        var bereich: Range<String.Index>
    }

    /// Wörter, die nach „Vor-⏎“ nicht angehängt werden („Vor- und Nachteile“).
    private static let bindewoerter: Set<String> = ["und", "oder", "bzw", "sowie", "als", "noch", "bis", "u"]

    static func woerter(_ text: String) -> [Wort] {
        var ergebnis: [Wort] = []
        durchgehen(text) { wort, bereich in
            ergebnis.append(Wort(text: wort, bereich: bereich))
            return true
        }
        return ergebnis
    }

    /// Der Text, wie er in die Volltexttabelle geht.
    static func indextext(_ text: String) -> String {
        var ergebnis = ""
        ergebnis.reserveCapacity(text.utf8.count)
        durchgehen(text) { wort, _ in
            if !ergebnis.isEmpty { ergebnis.append(" ") }
            ergebnis.append(wort)
            return true
        }
        return ergebnis
    }

    static func gefaltet(_ wort: String) -> String { woerter(wort).map(\.text).joined() }

    /// Geht Wort für Wort durch; `false` aus dem Rückruf bricht ab.
    static func durchgehen(_ text: String, _ rueckruf: (String, Range<String.Index>) -> Bool) {
        let z = text.unicodeScalars
        var i = z.startIndex
        var puffer = String.UnicodeScalarView()
        var laenge = 0
        var anfang: String.Index?
        var ende = z.startIndex

        func abgeben() -> Bool {
            defer { puffer = String.UnicodeScalarView(); laenge = 0; anfang = nil }
            guard let a = anfang, laenge > 0, laenge <= hoechstlaenge else { return true }
            return rueckruf(String(puffer), a..<ende)
        }

        while i < z.endIndex {
            let s = z[i]
            let naechster = z.index(after: i)
            let v = s.value
            if (v >= 97 && v <= 122) || (v >= 48 && v <= 57) {
                if anfang == nil { anfang = i }
                puffer.append(s); laenge += 1; ende = naechster
            } else if v >= 65 && v <= 90 {
                if anfang == nil { anfang = i }
                puffer.append(Unicode.Scalar(v + 32)!); laenge += 1; ende = naechster
            } else if v == 0x2D || v == 0x2010 || v == 0xAC {
                if anfang != nil, let weiter = nachTrennung(z, ab: naechster) {
                    i = weiter
                    continue
                }
                if !abgeben() { return }
            } else if v < 128 {
                if !abgeben() { return }
            } else if v == 0xAD || (v >= 0x200B && v <= 0x200D) || v == 0xFEFF || v == 0x2060 {
                // unsichtbar: weiches Trennzeichen, Nullbreite
            } else if v == 0x308 {
                if let letzter = puffer.last, letzter == "a" || letzter == "o" || letzter == "u" {
                    puffer.append("e"); laenge += 1
                }
                ende = naechster
            } else if v >= 0x300 && v <= 0x36F {
                ende = naechster
            } else if let ersatz = falten(s) {
                if anfang == nil { anfang = i }
                for e in ersatz.unicodeScalars { puffer.append(e); laenge += 1 }
                ende = naechster
            } else {
                if !abgeben() { return }
            }
            i = naechster
        }
        _ = abgeben()
    }

    /// „Versiche-⏎rung“: Wohin nach dem Strich weitergelesen wird — nil, wenn
    /// es keine Silbentrennung ist.
    private static func nachTrennung(_ z: String.UnicodeScalarView, ab: String.Index) -> String.Index? {
        var i = ab
        var umbrueche = 0
        while i < z.endIndex {
            let v = z[i].value
            if v == 0x0A || v == 0x2028 { umbrueche += 1 }
            else if v != 0x20 && v != 0x09 && v != 0x0D && v != 0xA0 { break }
            i = z.index(after: i)
        }
        guard umbrueche == 1, i < z.endIndex, z[i].properties.isLowercase else { return nil }
        var folgewort = ""
        var j = i
        while j < z.endIndex, z[j].properties.isAlphabetic, folgewort.count < 7 {
            folgewort.unicodeScalars.append(z[j])
            j = z.index(after: j)
        }
        return bindewoerter.contains(folgewort) ? nil : i
    }

    private static let sonder: [Unicode.Scalar: String] = [
        "ä": "ae", "Ä": "ae", "ö": "oe", "Ö": "oe", "ü": "ue", "Ü": "ue", "ß": "ss", "ẞ": "ss",
        "æ": "ae", "Æ": "ae", "œ": "oe", "Œ": "oe", "ø": "o", "Ø": "o", "ł": "l", "Ł": "l", "đ": "d", "Đ": "d",
        "ſ": "s", "ı": "i", "İ": "i",
        "ﬀ": "ff", "ﬁ": "fi", "ﬂ": "fl", "ﬃ": "ffi", "ﬄ": "ffl", "ﬅ": "st", "ﬆ": "st",
        "²": "2", "³": "3", "¹": "1",
    ]

    /// Lateinische Buchstaben mit Zeichen (é, ñ, č …) auf den Grundbuchstaben,
    /// einmal ausgerechnet.
    private static let grundbuchstaben: [Unicode.Scalar: String] = {
        var tafel: [Unicode.Scalar: String] = [:]
        for bereich in [0xC0...0x24F, 0x1E00...0x1EFF] as [ClosedRange<UInt32>] {
            for v in bereich {
                guard let s = Unicode.Scalar(v), s.properties.isAlphabetic else { continue }
                let zerlegt = String(Character(s)).decomposedStringWithCanonicalMapping.unicodeScalars
                guard let grund = zerlegt.first else { continue }
                tafel[s] = grund.properties.lowercaseMapping
            }
        }
        return tafel.merging(sonder) { $1 }
    }()

    private static func falten(_ s: Unicode.Scalar) -> String? {
        if let fertig = grundbuchstaben[s] { return fertig }
        if let fertig = sonder[s] { return fertig }
        guard s.properties.isAlphabetic || s.properties.numericType != nil else { return nil }
        return s.properties.lowercaseMapping
    }
}
