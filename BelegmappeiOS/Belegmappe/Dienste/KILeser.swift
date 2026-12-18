import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

#if canImport(FoundationModels)
@Generable
struct KIRechnung {
    @Guide(description: "Name des Arztes, der Ärztin oder der Praxis, die die Leistung erbracht hat, genau wie auf der Rechnung, z. B. 'Dr. med. Anna Schmidt'. Nicht die Abrechnungsstelle und nicht der Patient. Leer, wenn unklar.")
    var aussteller: String

    @Guide(description: "Name der Abrechnungsstelle (z. B. PVS, medas, Unimed), wenn die Rechnung über eine solche läuft. Sonst leer.")
    var abrechnungsstelle: String

    @Guide(description: "Worum es ging, in höchstens sechs Wörtern auf Deutsch, z. B. 'Hautkrebsvorsorge' oder 'Zahnreinigung und Kontrolle'.")
    var leistung: String

    @Guide(description: "Name der behandelten Person (Patient). Leer, wenn nicht genannt.")
    var patient: String

    @Guide(description: "Rechnungsdatum im Format TT.MM.JJJJ. Nicht das Geburtsdatum und nicht ein Behandlungsdatum. Leer, wenn unbekannt.")
    var rechnungsdatum: String

    @Guide(description: "Der zu zahlende Gesamtbetrag in Euro, z. B. '123,45'. Leer, wenn unbekannt.")
    var betrag: String
}
#endif

/// Apple Intelligence auf dem Gerät als zweite Meinung zu den festen Regeln.
///
/// Die Regeln (`Rechnungsleser`) sind bei Daten, Beträgen und IBAN genau
/// und nachprüfbar — dort bleiben sie maßgeblich. Das Sprachmodell ist
/// besser darin, in einem unordentlichen Kopf den Arzt zu finden und die
/// Leistung in drei Wörtern zu sagen. Was es vorschlägt, wird deshalb nur
/// dort genommen, wo es seine Stärke hat, und nur, wenn es im Text auch
/// vorkommt — ein Name, der nicht auf der Rechnung steht, ist erfunden.
enum KILeser {
    static var verfuegbar: Bool {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }

    static func lesen(_ text: String) async -> Lesevorschlag? {
        #if canImport(FoundationModels)
        guard verfuegbar else { return nil }
        let auszug = kuerzen(text)
        let sitzung = LanguageModelSession(instructions: """
            Du liest den per Texterkennung gewonnenen Text einer deutschen Arztrechnung \
            (Privatliquidation nach GOÄ oder GOZ) und füllst die Felder aus. \
            Übernimm Namen genau so, wie sie im Text stehen. Erfinde nichts; \
            was nicht im Text steht, bleibt leer.
            """)
        do {
            let antwort = try await sitzung.respond(to: "Rechnungstext:\n\n" + auszug, generating: KIRechnung.self)
            let k = antwort.content
            var v = Lesevorschlag()
            v.aussteller = belegt(k.aussteller, in: text)
            v.abrechnungsstelle = belegt(k.abrechnungsstelle, in: text)
            let leistung = k.leistung.trimmingCharacters(in: .whitespacesAndNewlines)
            v.leistung = leistung.isEmpty ? nil : String(leistung.prefix(60))
            v.patient = belegt(k.patient, in: text)
            v.rechnungsdatum = Rechnungsleser.daten(in: k.rechnungsdatum).first
            v.betragCent = Geld.cent(aus: k.betrag).flatMap { $0 > 0 ? $0 : nil }
            return v
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }

    /// Das Sprachmodell hat ein knappes Fenster. Genommen wird der Anfang
    /// (Kopf, Absender, Datum) und dazu jede Zeile, die einen Betrag oder
    /// eines der Schlüsselwörter trägt.
    private static func kuerzen(_ text: String) -> String {
        guard text.count > 3000 else { return text }
        let zeilen = text.components(separatedBy: .newlines)
        var anfang = ""
        var rest: [String] = []
        for z in zeilen {
            if anfang.count < 1800 {
                anfang += z + "\n"
            } else if z.range(of: #"betrag|summe|gesamt|zahlbar|fällig|dr\.|praxis|datum"#,
                              options: [.regularExpression, .caseInsensitive]) != nil {
                rest.append(z)
            }
        }
        return String((anfang + rest.joined(separator: "\n")).prefix(3000))
    }

    /// Nur, was auch im Text steht — wenigstens ein Wort mit vier Buchstaben.
    private static func belegt(_ wert: String, in text: String) -> String? {
        let w = wert.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !w.isEmpty else { return nil }
        let klein = text.lowercased()
        let worte = w.lowercased().split(whereSeparator: { !$0.isLetter }).filter { $0.count >= 4 }
        guard worte.contains(where: { klein.contains($0) }) else { return nil }
        return String(w.prefix(70))
    }

    /// Regeln und Sprachmodell zusammenführen.
    static func vereinen(regeln r: Lesevorschlag, ki: Lesevorschlag?) -> Lesevorschlag {
        guard let ki else { return r }
        var v = r
        // Beim Apothekenbeleg bleibt es bei den Regeln: Das Modell nennt
        // dort gern den verordnenden Arzt als Aussteller.
        if !r.apotheke, let a = ki.aussteller {
            // Haben beide einen Namen und teilen sie ein Wort, bleibt der
            // wörtliche aus den Regeln; sonst gilt das Modell.
            if let alt = r.aussteller {
                let altWorte = Set(alt.lowercased().split(whereSeparator: { !$0.isLetter }).filter { $0.count >= 4 })
                let neuWorte = Set(a.lowercased().split(whereSeparator: { !$0.isLetter }).filter { $0.count >= 4 })
                if altWorte.isDisjoint(with: neuWorte) { v.aussteller = a }
            } else {
                v.aussteller = a
            }
        }
        if !v.apotheke, v.abrechnungsstelle == nil { v.abrechnungsstelle = ki.abrechnungsstelle }
        // Beim Apothekenbeleg nie: Das Modell liest ihn wie eine
        // Arztrechnung und nahm „Akupunktur" aus dem Stempel des Arztes
        // (Ansage des Nutzers, 1.0.18).
        if !r.apotheke, let l = ki.leistung { v.leistung = l }
        if v.patient == nil { v.patient = ki.patient }
        if v.rechnungsdatum == nil, let d = ki.rechnungsdatum {
            v.rechnungsdatum = d
            if !v.apotheke, v.faelligAm == nil || v.faelligAngenommen {
                v.faelligAm = d.plus(tage: v.zahlungsfristTage ?? 30)
                v.faelligAngenommen = v.zahlungsfristTage == nil
            }
        }
        if v.betragCent == nil { v.betragCent = ki.betragCent }
        if !v.apotheke, v.empfaenger == nil { v.empfaenger = v.abrechnungsstelle ?? v.aussteller }
        return v
    }
}
