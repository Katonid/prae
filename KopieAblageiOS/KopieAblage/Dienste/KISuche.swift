import Foundation
import FoundationModels

/// Die KI hinter der Fragesuche: Apples Sprachmodell AUF DEM GERÄT
/// (Apple Intelligence, `FoundationModels`). Kein Text verlässt das Gerät.
///
/// Zwei Aufgaben:
/// 1. `plan` — die Frage in Begriffsgruppen mit Synonymen zerlegen
///    („Krankenversicherung" → Krankenkasse, AOK, TK, Barmer …).
/// 2. `pruefen` — kurze Ausschnitte der besten Treffer lesen und sagen,
///    welche wirklich zur Frage passen.
/// Ohne Apple Intelligence (Gerät zu alt, ausgeschaltet, Modell lädt noch)
/// sucht `Fragesuche.planOhneKI` mit den Wörtern der Frage.
enum KISuche {
    static var verfuegbar: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    static let anweisung = """
    Du hilfst, in einer privaten Ablage gescannter deutscher Briefe, Bescheide, Rechnungen und \
    Belege zu suchen. Zerlege die Suchfrage in Begriffsgruppen. Jede Gruppe ist EIN Merkmal, das \
    im gesuchten Dokument vorkommen muss (eine Person, eine Firma oder ein Verein, ein Ort, ein \
    Thema). Nenne je Gruppe 1 bis 8 Wörter, wie sie wörtlich in solchen Schreiben stehen: \
    Schreibweisen, Abkürzungen, Synonyme, typische Fachwörter. Beispiel: Krankenversicherung → \
    Krankenversicherung, Krankenkasse, Versichertennummer, AOK, TK, Barmer, DAK, Beitrag. \
    Personennamen ohne Genitiv-s (Simons → Simon). Zusammengesetzte Namen auch in Teilen \
    (Naturfreundeverein Witten → Gruppe Naturfreunde, Naturfreundeverein; Gruppe Witten). \
    Füllwörter wie Dokument, Nachricht, Brief, finde, alle gehören in keine Gruppe.
    """

    /// Die Frage als Suchplan — oder `nil` (keine KI, Fehler).
    static func plan(_ frage: String) async -> Fragesuche.Plan? {
        guard verfuegbar else { return nil }
        do {
            let sitzung = LanguageModelSession(instructions: anweisung)
            let antwort = try await sitzung.respond(to: "Suchfrage: \(frage)", generating: KIPlan.self)
            let gruppen = antwort.content.gruppen
                .map { $0.begriffe.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.count >= 2 } }
                .filter { !$0.isEmpty }
            return gruppen.isEmpty ? nil : Fragesuche.Plan(gruppen: Array(gruppen.prefix(4)))
        } catch {
            return nil
        }
    }

    /// Welche der Ausschnitte passen zur Frage? Nummern ab 1 — oder `nil`.
    static func pruefen(frage: String, auszuege: [String]) async -> Set<Int>? {
        guard verfuegbar, !auszuege.isEmpty else { return nil }
        let liste = auszuege.enumerated().map { "Dokument \($0.offset + 1): \($0.element)" }.joined(separator: "\n\n")
        do {
            let sitzung = LanguageModelSession(instructions: """
            Du prüfst Suchtreffer in einer Ablage deutscher Briefe und Belege. Nenne die Nummern der \
            Dokumente, die wirklich zur Suchfrage passen. Im Zweifel eher aufnehmen.
            """)
            let antwort = try await sitzung.respond(to: "Suchfrage: \(frage)\n\n\(liste)", generating: KIAuswahl.self)
            return Set(antwort.content.nummern.filter { (1...auszuege.count).contains($0) })
        } catch {
            return nil
        }
    }
}

@Generable
struct KIPlan {
    @Guide(description: "Begriffsgruppen; jede Gruppe ist ein Merkmal, das im Dokument vorkommen muss")
    var gruppen: [KIGruppe]
}

@Generable
struct KIGruppe {
    @Guide(description: "Wörter, von denen mindestens eines im Dokument steht: Schreibweisen, Synonyme, Abkürzungen")
    var begriffe: [String]
}

@Generable
struct KIAuswahl {
    @Guide(description: "Nummern der Dokumente, die zur Suchfrage passen")
    var nummern: [Int]
}
