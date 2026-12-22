import Foundation

/// Suche mit einer Frage in Alltagssprache: „Finde alle Dokumente, in
/// denen es um Simons Krankenversicherung geht."
///
/// Der Plan besteht aus BEGRIFFSGRUPPEN: Jede Gruppe ist ein Merkmal, das
/// im Dokument vorkommen soll, mit Schreibweisen und Synonymen als
/// Alternativen — [[simon], [krankenversicherung, krankenkasse, aok, tk]].
/// Den Plan macht, wenn verfügbar, Apples Sprachmodell auf dem Gerät
/// (`KISuche`); sonst `planOhneKI` aus den Wörtern der Frage. Bewertet wird
/// hier, ohne KI: Ein Dokument passt GENAU, wenn jede Gruppe vorkommt,
/// TEILWEISE, wenn es einige sind. Reine Foundation, mit Tests.
enum Fragesuche {
    struct Plan: Equatable {
        var gruppen: [[String]]
    }

    struct Treffer: Equatable {
        /// Stelle in der übergebenen Dokumentliste.
        var index: Int
        /// Wie viele Gruppen vorkommen.
        var gruppen: Int
        var punkte: Double
        /// Je getroffener Gruppe der Begriff, der gefunden wurde.
        var begriffe: [String]
    }

    /// Ohne KI: die Wörter der Frage ohne Füllwörter; „Simons" auch als
    /// „Simon", lange Wörter auch als Wortanfang („Naturfreundeverein" →
    /// „naturfreund…", passt dann auch auf „NaturFreunde e.V.").
    static func planOhneKI(_ frage: String) -> Plan {
        var gruppen: [[String]] = []
        for roh in frage.components(separatedBy: CharacterSet.letters.union(.decimalDigits).inverted) {
            let w = normiert(roh)
            guard w.count >= 3, !fuellwoerter.contains(w) else { continue }
            var g = [w]
            if roh.first?.isUppercase == true, w.count > 3, w.hasSuffix("s") { g.append(String(w.dropLast())) }
            if w.count >= 12 { g.append(String(w.prefix(Int(Double(w.count) * 0.6)))) }
            if !gruppen.contains(g) { gruppen.append(g) }
        }
        return Plan(gruppen: gruppen)
    }

    /// Bewertet alle Dokumente; zurück kommen nur die mit mindestens
    /// einer Gruppe, die besten zuerst.
    static func bewerten(_ plan: Plan, dokumente: [(name: String, text: String)]) -> [Treffer] {
        let gruppen = plan.gruppen.map { $0.map(normiert).filter { $0.count >= 2 } }.filter { !$0.isEmpty }
        guard !gruppen.isEmpty else { return [] }
        var ergebnis: [Treffer] = []
        for (i, d) in dokumente.enumerated() {
            let name = normiert(d.name)
            let text = normiert(d.text)
            var anzahl = 0, punkte = 0.0
            var begriffe: [String] = []
            for g in gruppen {
                guard let b = g.first(where: { name.contains($0) || text.contains($0) }) else { continue }
                anzahl += 1
                punkte += 1
                if g.contains(where: { name.contains($0) }) { punkte += 0.5 }
                // Kommt es oft vor, geht es eher darum (höchstens +0,5).
                punkte += min(0.5, Double(text.components(separatedBy: b).count - 1) / 20)
                begriffe.append(b)
            }
            if anzahl > 0 { ergebnis.append(Treffer(index: i, gruppen: anzahl, punkte: punkte, begriffe: begriffe)) }
        }
        return ergebnis.sorted { ($0.gruppen, $0.punkte) > ($1.gruppen, $1.punkte) }
    }

    /// Klein, ohne Akzente, ß → ss.
    static func normiert(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
            .replacingOccurrences(of: "ß", with: "ss")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static let fuellwoerter: Set<String> = [
        "finde", "finden", "such", "suche", "suchen", "zeige", "zeig", "zeigen", "alle", "allen", "alles",
        "dokument", "dokumente", "dokumenten", "nachricht", "nachrichten", "brief", "briefe", "briefen",
        "schreiben", "unterlagen", "unterlage", "belege", "beleg", "post", "datei", "dateien", "papiere",
        "denen", "dem", "den", "der", "die", "das", "des", "geht", "gehts", "vom", "von", "zum", "zur",
        "uber", "ueber", "mit", "und", "oder", "fur", "fuer", "mir", "mich", "bitte", "welche", "welcher",
        "was", "habe", "ich", "mein", "meine", "meinen", "meiner", "gibt", "sind", "ist", "aus", "auf",
        "bei", "nach", "seit", "letzte", "letzten", "ein", "eine", "einen", "einer", "etwas", "irgendwas",
        "betreffen", "betrifft", "handelt", "zu", "wo", "wir", "uns", "unsere", "unser", "kam", "kamen",
    ]
}
