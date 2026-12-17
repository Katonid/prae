import Foundation

/// Vergleiche zwischen Rechnungen — reine Foundation, damit sie sich ohne
/// iPhone prüfen lassen (`Tests/AbgleichTest.swift`).
///
/// Zwei Aufgaben (Ansage des Nutzers, 12/2026):
/// 1. **Doppelt erfasst?** Dieselbe Rechnung zweimal gescannt, oder eine
///    Mahnung zu einer schon erfassten Rechnung — dann mit einem höheren
///    Betrag (Mahngebühr, Zinsen).
/// 2. **Bekannte Empfänger.** Wer schon einmal ans Rote Kreuz überwiesen
///    hat, bekommt bei der nächsten, halb erkannten Rechnung IBAN und BIC
///    vorgeschlagen. Das „Adressbuch" wird aus den Rechnungen selbst
///    gebildet — es gleicht sich so ohne eigene Datei über iCloud ab.
enum Abgleich {

    // MARK: - Werkzeug

    static func nurZeichen(_ s: String) -> String {
        String(s.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    static func ibanRein(_ s: String) -> String {
        String(s.uppercased().filter { $0.isLetter || $0.isNumber })
    }

    /// Wörter, die nichts unterscheiden: Viele Praxen heißen „Praxis …",
    /// viele Abrechnungen kommen von einer „Verrechnungsstelle".
    private static let fuellworte: Set<String> = [
        "praxis", "gemeinschaftspraxis", "zahnarztpraxis", "facharzt", "fachärztin", "fachaerztin", "ärztin",
        "arzt", "zahnarzt", "zahnärztin", "medizin", "innere", "allgemeinmedizin", "klinik", "klinikum",
        "zentrum", "gmbh", "verrechnungsstelle", "privatärztliche", "abrechnungsstelle", "labor", "apotheke",
        "rechnung", "straße", "strasse", "herrn", "frau", "für", "und", "der", "die", "das", "med", "prof",
        "partner", "partnerschaft", "medizinisches", "versorgungszentrum", "service", "health",
    ]

    /// Die unterscheidenden Wörter eines Namens (ab vier Buchstaben).
    static func worte(_ s: String) -> Set<String> {
        Set(s.lowercased()
            .split(whereSeparator: { !$0.isLetter })
            .map(String.init)
            .filter { $0.count >= 4 && !fuellworte.contains($0) })
    }

    private static func namen(_ r: Rechnung) -> Set<String> {
        worte(r.aussteller).union(worte(r.abrechnungsstelle)).union(worte(r.empfaenger))
    }

    /// Wie viel mehr eine Mahnung fordern darf und doch noch dieselbe
    /// Rechnung meint: 25 € oder ein Fünftel, je nachdem, was größer ist.
    static func toleranz(_ cent: Int) -> Int { max(2500, cent / 5) }

    // MARK: - Doppelt erfasst?

    struct Doppelfund: Equatable, Sendable {
        enum Grund: Equatable, Sendable {
            /// Dieselbe Rechnungsnummer — so gut wie sicher dieselbe Rechnung.
            case gleicheNummer
            /// Gleicher Absender, gleiches Datum, gleicher oder knapp höherer Betrag.
            case gleicheAngaben
        }
        var rechnungID: UUID
        var grund: Grund
        /// Neuer Betrag minus alter Betrag; 0, wenn gleich oder unbekannt.
        var mehrCent: Int
        /// Mahnung erkannt oder höherer Betrag: eher eine Mahnung als ein Duplikat.
        var wohlMahnung: Bool
    }

    /// Sucht unter `liste` die Rechnung, die `neu` schon einmal ist.
    ///
    /// - `text`: der erkannte Text des neuen Scans. Eine Mahnung nennt die
    ///   alte Rechnung meist mit Nummer und Datum („Rechnung 4711 vom
    ///   03.11.2026"), trägt aber selbst ein neues Datum.
    /// - `mahnung`: Der Leser hat „Mahnung" oder „Zahlungserinnerung" gefunden.
    static func doppelt(_ neu: Rechnung, text: String, mahnung: Bool, in liste: [Rechnung]) -> Doppelfund? {
        let neueNummer = nurZeichen(neu.rechnungsnummer)
        let textNummern = Set(text.split(whereSeparator: { $0.isWhitespace || $0 == ":" || $0 == "," })
            .map { nurZeichen(String($0)) }
            .filter { $0.count >= 4 })
        let neueNamen = namen(neu)
        let neueIBAN = ibanRein(neu.iban)

        var bester: (fund: Doppelfund, rang: Int)?
        for alt in liste where alt.id != neu.id {
            let alteNummer = nurZeichen(alt.rechnungsnummer)
            let nummerGleich = (alteNummer.count >= 3 && alteNummer == neueNummer)
                || (alteNummer.count >= 4 && alteNummer.contains(where: \.isNumber) && textNummern.contains(alteNummer))

            var mehr = 0
            var betragPasst = false
            if let a = alt.betragCent, let n = neu.betragCent {
                mehr = n - a
                betragPasst = mehr == 0 || (mehr > 0 && mehr <= toleranz(a))
            }

            let grund: Doppelfund.Grund
            if nummerGleich {
                grund = .gleicheNummer
            } else {
                // Ohne Nummer nur innerhalb DERSELBEN Person: Zwei Kinder,
                // am selben Tag beim selben Arzt geimpft, haben zwei
                // Rechnungen mit gleichem Betrag.
                guard neu.personID == nil || alt.personID == nil || neu.personID == alt.personID else { continue }
                let alteIBAN = ibanRein(alt.iban)
                let nameGleich = !neueNamen.isDisjoint(with: namen(alt))
                    || (alteIBAN.count >= 15 && alteIBAN == neueIBAN)
                guard nameGleich, betragPasst, let altDatum = alt.rechnungsdatum else { continue }
                let datumGleich = altDatum == neu.rechnungsdatum
                    || (mahnung && text.contains(altDatum.text))
                guard datumGleich else { continue }
                grund = .gleicheAngaben
            }

            let fund = Doppelfund(rechnungID: alt.id, grund: grund, mehrCent: max(0, mehr),
                                  wohlMahnung: mahnung || mehr > 0)
            // Rang: Nummer vor Angaben, offene vor bezahlten, kleine Abweichung vor großer.
            let rang = (grund == .gleicheNummer ? 0 : 1_000_000) + (alt.bezahlt ? 500_000 : 0) + min(abs(mehr), 499_999)
            if bester == nil || rang < bester!.rang { bester = (fund, rang) }
        }
        return bester?.fund
    }

    // MARK: - Bekannte Zahlungsempfänger

    struct Empfaenger: Identifiable, Equatable, Sendable {
        var iban: String
        var name: String
        var bic: String
        /// Alle Namen, unter denen dieser Empfänger auf Rechnungen stand
        /// (Arzt, Abrechnungsstelle, Kontoinhaber).
        var namen: [String]
        var anzahl: Int
        var zuletzt: Date
        var id: String { iban }

        var ibanGruppiert: String { Rechnungsleser.ibanGruppiert(iban) }
    }

    /// Alle Empfänger mit gültiger IBAN, je IBAN einer; Name und BIC von
    /// der jüngsten Rechnung.
    static func empfaengerbuch(_ liste: [Rechnung]) -> [Empfaenger] {
        var buch: [String: Empfaenger] = [:]
        for r in liste.sorted(by: { $0.erfasstAm < $1.erfasstAm }) where !r.istApotheke {
            let iban = ibanRein(r.iban)
            guard Rechnungsleser.ibanGueltig(iban) else { continue }
            let name = [r.empfaenger, r.abrechnungsstelle, r.aussteller]
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .first { !$0.isEmpty } ?? ""
            var e = buch[iban] ?? Empfaenger(iban: iban, name: name, bic: "", namen: [], anzahl: 0, zuletzt: r.erfasstAm)
            if !name.isEmpty { e.name = name }
            let bic = r.bic.trimmingCharacters(in: .whitespaces)
            if !bic.isEmpty { e.bic = bic }
            for n in [r.empfaenger, r.abrechnungsstelle, r.aussteller] {
                let t = n.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty, !e.namen.contains(t) { e.namen.append(t) }
            }
            e.anzahl += 1
            e.zuletzt = max(e.zuletzt, r.erfasstAm)
            buch[iban] = e
        }
        return buch.values.sorted { ($0.anzahl, $0.zuletzt) > ($1.anzahl, $1.zuletzt) }
    }

    /// Passt ein bekannter Empfänger zu dieser Rechnung?
    ///
    /// Mit gültiger IBAN: der Eintrag mit genau dieser IBAN (dann fehlt
    /// höchstens der Name). Ohne: der Eintrag, mit dem die Namen auf der
    /// Rechnung die meisten unterscheidenden Wörter teilen — „Rotes Kreuz"
    /// findet „DRK Rotes Kreuz Blutspendedienst".
    static func passend(fuer r: Rechnung, in buch: [Empfaenger]) -> Empfaenger? {
        let iban = ibanRein(r.iban)
        if Rechnungsleser.ibanGueltig(iban) {
            return buch.first { $0.iban == iban }
        }
        let gesucht = namen(r)
        guard !gesucht.isEmpty else { return nil }
        var bester: (Empfaenger, Int)?
        for e in buch {
            let bekannt = e.namen.reduce(into: Set<String>()) { $0.formUnion(worte($1)) }
            let gemeinsam = gesucht.intersection(bekannt).count
            guard gemeinsam > 0 else { continue }
            if bester == nil || gemeinsam > bester!.1 { bester = (e, gemeinsam) }
        }
        return bester?.0
    }

    /// Vorschläge, während getippt wird: Jedes eingegebene Wort (ab drei
    /// Buchstaben) muss der Anfang eines Wortes in einem der Namen sein.
    /// „Rotes Kr" findet „Rotes Kreuz", „Rot" allein noch nichts.
    static func vorschlaege(_ eingabe: String, in buch: [Empfaenger], hoechstens: Int = 3) -> [Empfaenger] {
        let gesucht = eingabe.lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
        guard let laengstes = gesucht.map(\.count).max(), laengstes >= 4 else { return [] }
        let woerter = gesucht.filter { $0.count >= 3 }
        return Array(buch.filter { e in
            let bekannt = e.namen.flatMap { $0.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) }
            return woerter.allSatisfy { w in bekannt.contains { $0.hasPrefix(w) } }
        }.prefix(hoechstens))
    }
}
