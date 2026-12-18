import Foundation

// MARK: - Namensvorschläge aus früheren Eingaben (1.0.18)

/// Ansage des Nutzers (12/2026): „Wenn ich den Namen meines Hausarztes
/// eingebe, weil er wieder einmal nicht erkannt ist, wäre es schön, nach den
/// ersten Buchstaben einen Vorschlag zu erhalten — aus den zuvor
/// eingegebenen Daten. Eine Fehleingabe soll sich aus dem Speicher löschen
/// lassen."
///
/// Das Gedächtnis sind die Rechnungen selbst (wie beim Empfängerbuch) —
/// es gleicht sich also mit ab und braucht keine eigene Pflege. Gespeichert
/// wird nur, was VERGESSEN werden soll (`Vergessen`, in
/// `Daten/namensbuch.json`). Ein vergessener Name kommt erst wieder, wenn er
/// in einem NEU erfassten Beleg steht — nicht schon, weil eine alte
/// Rechnung mit dem Tippfehler noch einmal gesichert wird.
enum Namensfeld: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Arzt oder Praxis — auch „verordnet von" auf Apothekenbelegen.
    case arzt
    case apotheke
    case abrechnungsstelle
    case empfaenger
    case leistung
    case arzneimittel

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .arzt: return "Ärzte und Praxen"
        case .apotheke: return "Apotheken"
        case .abrechnungsstelle: return "Abrechnungsstellen"
        case .empfaenger: return "Empfänger"
        case .leistung: return "Leistungen"
        case .arzneimittel: return "Arzneimittel"
        }
    }

    /// Was diese Rechnung zu diesem Feld beiträgt.
    func werte(_ r: Rechnung) -> [String] {
        switch self {
        case .arzt: return r.istApotheke ? [r.verordnetVon] : [r.aussteller]
        case .apotheke: return r.istApotheke ? [r.aussteller] : []
        case .abrechnungsstelle: return r.istApotheke ? [] : [r.abrechnungsstelle]
        case .empfaenger: return r.istApotheke ? [] : [r.empfaenger]
        case .leistung: return r.istApotheke ? [] : [r.leistung]
        case .arzneimittel: return r.istApotheke && r.leistung != "Arzneimittel" ? [r.leistung] : []
        }
    }
}

/// Ein Eintrag, der nicht mehr vorgeschlagen werden soll.
struct Vergessen: Codable, Hashable, Sendable {
    var feld: Namensfeld
    /// `Namensbuch.schluessel` des Namens
    var schluessel: String
    var am: Date
}

enum Namensbuch {
    struct Eintrag: Hashable, Identifiable, Sendable {
        /// Die zuletzt erfasste Schreibweise
        var name: String
        var schluessel: String
        var anzahl: Int
        var zuletzt: Date
        var id: String { schluessel }
    }

    /// Klein, ohne Akzente, Leerraum zusammengezogen: „Dr. Müller " und
    /// „dr. muller" sind derselbe Eintrag.
    static func schluessel(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
            .replacingOccurrences(of: "ß", with: "ss")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// Alle bekannten Einträge eines Feldes, häufigste zuerst.
    static func eintraege(_ rechnungen: [Rechnung], feld: Namensfeld, vergessen: [Vergessen]) -> [Eintrag] {
        var nach: [String: Eintrag] = [:]
        for r in rechnungen {
            for roh in feld.werte(r) {
                let name = roh.trimmingCharacters(in: .whitespacesAndNewlines)
                guard name.count >= 2 else { continue }
                let s = schluessel(name)
                if var e = nach[s] {
                    e.anzahl += 1
                    if r.erfasstAm > e.zuletzt { e.zuletzt = r.erfasstAm; e.name = name }
                    nach[s] = e
                } else {
                    nach[s] = Eintrag(name: name, schluessel: s, anzahl: 1, zuletzt: r.erfasstAm)
                }
            }
        }
        // Vergessen gilt, bis der Name in einem später erfassten Beleg steht.
        for v in vergessen where v.feld == feld {
            if let e = nach[v.schluessel], e.zuletzt <= v.am { nach[v.schluessel] = nil }
        }
        return nach.values.sorted {
            $0.anzahl != $1.anzahl ? $0.anzahl > $1.anzahl
                : ($0.zuletzt != $1.zuletzt ? $0.zuletzt > $1.zuletzt : $0.name < $1.name)
        }
    }

    /// Vorschläge zur Eingabe: Jedes getippte Wort muss der ANFANG eines
    /// Wortes im Namen sein („hub" → „Dr. med. Andreas Huber", „dr an" auch).
    /// Ab zwei Buchstaben; was schon genau so dasteht, wird nicht
    /// vorgeschlagen.
    static func vorschlaege(_ eingabe: String, in eintraege: [Eintrag], hoechstens: Int = 4) -> [Eintrag] {
        let getippt = schluessel(eingabe)
        guard getippt.filter({ $0.isLetter || $0.isNumber }).count >= 2 else { return [] }
        let teile = getippt.split(separator: " ").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:-")) }
            .filter { !$0.isEmpty }
        guard !teile.isEmpty else { return [] }
        var treffer: [Eintrag] = []
        for e in eintraege where e.schluessel != getippt {
            let worte = e.schluessel.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
            let passt = teile.allSatisfy { teil in worte.contains { $0.hasPrefix(teil) } }
            if passt { treffer.append(e) }
            if treffer.count >= hoechstens { break }
        }
        return treffer
    }

    /// Fügt einen Eintrag zur Vergessen-Liste hinzu (ersetzt einen älteren
    /// desselben Namens).
    static func vergessen(_ e: Eintrag, feld: Namensfeld, in liste: [Vergessen], am: Date = Date()) -> [Vergessen] {
        var neu = liste.filter { !($0.feld == feld && $0.schluessel == e.schluessel) }
        neu.append(Vergessen(feld: feld, schluessel: e.schluessel, am: am))
        return neu
    }
}
