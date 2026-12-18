import Foundation

/// Was der Leser auf einer Rechnung gefunden hat. Jedes Feld ist ein
/// VORSCHLAG — die App zeigt ihn zum Prüfen an und übernimmt nichts still.
struct Lesevorschlag: Equatable, Sendable {
    var aussteller: String?
    var abrechnungsstelle: String?
    var leistung: String?
    var behandlung: String?
    var patient: String?
    var rechnungsnummer: String?
    var rechnungsdatum: Kalendertag?
    var faelligAm: Kalendertag?
    var faelligAngenommen = false
    var zahlungsfristTage: Int?
    var betragCent: Int?
    var iban: String?
    var bic: String?
    var empfaenger: String?
    var verwendungszweck: String?

    /// Ein Apothekenbeleg (Privatrezept mit Taxe, Quittung, Kassenbon):
    /// schon bezahlt, kein Zahlungsziel, keine Überweisung.
    var apotheke = false
    /// Beim Apothekenbeleg: der Arzt, der das Rezept ausgestellt hat.
    var verordnetVon: String?
    /// Eine Zahlungserinnerung oder Mahnung, keine neue Rechnung.
    var mahnung = false
    var mahnstufe: Int?
    var mahngebuehrCent: Int?
    /// Die Kasse hat direkt abgerechnet (Krankenhaus), die Rechnung geht
    /// nur noch an die Beihilfe.
    var direktabrechnung = false
    /// Ein Beleg der Pflegeversicherung (Pflegedienst, Pflegegrad, SGB XI …).
    var pflege = false
    /// Die IBAN stand nicht da, sondern ist aus Kontonummer und BLZ
    /// errechnet — bitte mit der Rechnung vergleichen.
    var ibanErrechnet = false
}

/// Liest aus dem erkannten Text einer deutschen Arztrechnung die Felder
/// heraus — nach festen Regeln und ohne Netz.
///
/// Arztrechnungen nach GOÄ/GOZ sind gleichförmig gebaut: Kopf mit Absender
/// und Anschrift, ein Block mit Rechnungsdatum und -nummer, eine Tabelle
/// der Leistungen (Datum, Ziffer, Text, Faktor, Betrag), darunter der
/// Rechnungsbetrag, das Zahlungsziel und die Bankverbindung. Darauf bauen
/// die Regeln. Wo eine Regel nichts findet, bleibt das Feld leer — geraten
/// wird nicht, außer beim Zahlungsziel, und dort steht es dann dabei.
///
/// Reine Foundation, damit sich die Regeln auch ohne iPhone prüfen lassen
/// (`Tests/LeserTest.swift`).
enum Rechnungsleser {

    /// `apotheke`: Der Nutzer hat „Apothekenbeleg scannen" gewählt — dann
    /// gilt der Beleg als Apothekenbeleg, auch wenn die Merkmale fehlen.
    static func lesen(_ text: String, heute: Kalendertag = .heute, apotheke: Bool = false) -> Lesevorschlag {
        let zeilen = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var v = Lesevorschlag()
        v.iban = iban(zeilen)
        if v.iban == nil, let errechnet = ibanAusKonto(zeilen) {
            v.iban = errechnet
            v.ibanErrechnet = true
        }
        v.bic = bic(zeilen) ?? bicOhneMarke(zeilen, iban: v.iban)
        v.rechnungsdatum = rechnungsdatum(zeilen, heute: heute)
        v.rechnungsnummer = rechnungsnummer(zeilen)
        v.betragCent = betrag(zeilen)
        v.abrechnungsstelle = abrechnungsstelle(zeilen)
        v.aussteller = aussteller(zeilen, ohne: v.abrechnungsstelle)
        v.patient = patient(zeilen)
        v.behandlung = behandlung(zeilen, rechnungsdatum: v.rechnungsdatum)
        v.leistung = leistung(zeilen)

        let ziel = zahlungsziel(zeilen, rechnungsdatum: v.rechnungsdatum)
        v.faelligAm = ziel.datum
        v.zahlungsfristTage = ziel.frist
        if v.faelligAm == nil, let r = v.rechnungsdatum {
            // § 286 Abs. 3 BGB: Verzug 30 Tage nach Zugang der Rechnung.
            // Das ist die übliche Frist, steht aber nicht auf der Rechnung.
            v.faelligAm = r.plus(tage: ziel.frist ?? 30)
            v.faelligAngenommen = ziel.frist == nil
        }

        v.empfaenger = kontoinhaber(zeilen) ?? v.abrechnungsstelle ?? v.aussteller
        v.verwendungszweck = verwendungszweck(zeilen) ?? standardzweck(v)

        if let m = mahnung(zeilen) {
            v.mahnung = true
            v.mahnstufe = m.stufe
            v.mahngebuehrCent = m.gebuehr
        }

        v.direktabrechnung = istDirektabrechnung(zeilen)
        v.pflege = istPflege(zeilen)

        if apotheke || istApothekenbeleg(zeilen) {
            // Der Arzt steht auf dem Rezept, die Apotheke hat abgerechnet.
            v.apotheke = true
            if let arzt = v.aussteller, !enthaelt(arzt, "apotheke") { v.verordnetVon = arzt }
            v.aussteller = apothekenname(zeilen)
            v.abrechnungsstelle = nil
            // NICHT die Leistungsliste: Auf dem Rezept steht der Stempel des
            // Arztes („Akupunktur · Naturheilverfahren"), das sind seine
            // Angebote, nicht das Gekaufte (Ansage des Nutzers, 1.0.18).
            v.leistung = arzneimittel(zeilen) ?? "Arzneimittel"
            v.faelligAm = nil
            v.faelligAngenommen = false
            v.zahlungsfristTage = nil
            v.empfaenger = nil
            v.verwendungszweck = nil
        }
        return v
    }

    // MARK: - Apotheke

    /// Privatrezept, Apothekenquittung oder Kassenbon einer Apotheke.
    static func istApothekenbeleg(_ zeilen: [String]) -> Bool {
        let text = zeilen.joined(separator: "\n")
        if enthaelt(text, #"privatrezept|arzneiverordnungsblatt|\bpzn\b|\bapo-?ik\b|apotheken-?nr|apothekennummer|abgabedatum|taxe\b|gesamt-?brutto"#) {
            return true
        }
        // „Löwen-Apotheke", „Apotheke am Markt" — aber nicht „apothekenpflichtig"
        return zeilen.prefix(max(8, zeilen.count / 2)).contains { enthaelt($0, #"apotheke\b"#) }
    }

    /// Was gekauft wurde: auf dem Rezept die Zeilen hinter „Rp.", auf dem
    /// Bon die Zeilen mit Preis (ohne Summe, Bar, Rückgeld …). Höchstens
    /// drei Namen, ohne Packungsgröße. `nil`, wenn nichts Sicheres dasteht.
    static func arzneimittel(_ zeilen: [String]) -> String? {
        let ende = #"^\s*(dr\.|prof\.|praxis|facharzt|fachärztin|ärztin|arzt\b)|apotheke\b|\bpzn\b|abgabedatum|,\s*den\s+\d|gesamt|summe|unterschrift|stempel"#
        let nichtWare = #"summe|gesamt|betrag|zu zahlen|total|zwischen|bar\b|gegeben|rückgeld|rueckgeld|wechselgeld|mwst|ust\.?|steuer|ec-?karte|karte|girocard|zuzahlung|tel\.|fax|bon\b|kasse\b|^\s*\d"#
        var namen: [String] = []
        func aufnehmen(_ roh: String) {
            var n = roh
            // Menge, Packungsgröße, Preis am Ende weg
            n = n.replacingOccurrences(of: #"\s+\d+\s*(stück|stk\.?|st\.?|x)\b.*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            n = n.replacingOccurrences(of: #"\s+\bN[123]\b.*$"#, with: "", options: .regularExpression)
            n = n.replacingOccurrences(of: #"\s+\d{1,4},\d{2}\s*(€|eur)?\s*[a-z]?\s*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            n = n.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–·\t"))
            guard n.count >= 3, n.rangeOfCharacter(from: .letters) != nil,
                  !namen.contains(n) else { return }
            namen.append(String(n.prefix(40)))
        }
        // Rezept: hinter „Rp." bis zum Arzt, zur Apotheke oder zur Taxe
        if let start = zeilen.firstIndex(where: { enthaelt($0, #"^\s*rp\.?(\s|$)"#) }) {
            let erste = zeilen[start].replacingOccurrences(of: #"^\s*rp\.?\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
            if !erste.isEmpty { aufnehmen(erste) }
            for z in zeilen[(start + 1)...] {
                if enthaelt(z, ende) || namen.count >= 3 { break }
                aufnehmen(z)
            }
        }
        // Bon: Zeilen mit Preis am Ende
        if namen.isEmpty {
            for z in zeilen where namen.count < 3 {
                guard !enthaelt(z, nichtWare), enthaelt(z, #"\d{1,4},\d{2}\s*(€|eur)?\s*[a-z]?\s*$"#) else { continue }
                aufnehmen(z)
            }
        }
        guard !namen.isEmpty else { return nil }
        let text = namen.joined(separator: ", ")
        return text.count > 70 ? String(text.prefix(70)) : text
    }

    static func apothekenname(_ zeilen: [String]) -> String? {
        for z in zeilen where enthaelt(z, #"apotheke\b"#) {
            if enthaelt(z, #"^(herrn?|frau)\b|^\s*apotheke\s*:?\s*$"#) { continue }
            let text = aufraeumen(abschnitt(z, mit: "apotheke"))
            if text.count >= 6 { return text }
        }
        return nil
    }

    // MARK: - Direktabrechnung

    /// Krankenhaus oder Klinik hat mit der privaten Krankenversicherung
    /// direkt abgerechnet; berechnet wird nur der Rest (der Beihilfeanteil).
    static func istPflege(_ zeilen: [String]) -> Bool {
        let text = zeilen.joined(separator: "\n")
        // Häusliche KRANKENpflege und Behandlungspflege zahlt die
        // Krankenversicherung (SGB V), auch wenn ein Pflegedienst abrechnet.
        if enthaelt(text, #"häusliche krankenpflege|behandlungspflege|sgb v\b"#) { return false }
        return enthaelt(text, #"pflegeversicherung|pflegepflichtversicherung|pflegekasse|pflegegrad|pflegestufe|pflegesachleistung|pflegegeld|verhinderungspflege|kurzzeitpflege|tagespflege|nachtpflege|entlastungsbetrag|entlastungsleistung|pflegehilfsmittel|wohnumfeldverbesserung|pflegeberatung|beratungseinsatz|sgb xi|sgb 11|§ ?\d+[a-z]? (abs\. ?\d+ )?sgb xi|pflegeleistung"#)
    }

    static func istDirektabrechnung(_ zeilen: [String]) -> Bool {
        let text = zeilen.joined(separator: "\n")
        return enthaelt(text, #"direktabrechnung|direkt mit ihrer (privaten )?kranken(versicherung|kasse)|klinik-?card|card für privatversicherte|(abzüglich|abzgl\.?) (der )?(zahlung|leistung|erstattung|anteil)\w* (ihrer|der) (privaten )?kranken(versicherung|kasse)|von ihrer (privaten )?kranken(versicherung|kasse) (bereits |direkt )?(bezahlt|beglichen|übernommen)|beihilfeanteil|beihilfefähiger restbetrag"#)
    }

    // MARK: - Mahnung

    /// Erkennt eine Zahlungserinnerung oder Mahnung samt Stufe und Gebühr.
    /// Ein bloßer Hinweis auf einer Rechnung („bei Verzug berechnen wir
    /// eine Mahngebühr") zählt nicht.
    static func mahnung(_ zeilen: [String]) -> (stufe: Int, gebuehr: Int?)? {
        let hinweis = #"\b(bei|im\s+falle|falls|sollten)\b.*(verzug|mahn)"#
        let kopf = zeilen.filter { !enthaelt($0, hinweis) }
        let text = kopf.joined(separator: "\n")
        guard enthaelt(text, #"zahlungserinnerung|\bmahnung\b|mahnstufe|\d\.\s*mahnung|letzte\s+mahnung"#) else { return nil }

        var stufe = 1
        if enthaelt(text, #"letzte\s+mahnung|inkasso|mahnbescheid|gerichtlich"#) {
            stufe = 3
        } else if let g = treffer(#"(\d)\s*\.\s*mahnung|mahnstufe\s*:?\s*(\d)"#, text).first,
                  let n = Int(g[1] ?? g[2] ?? "") {
            stufe = max(1, min(3, n))
        } else if !enthaelt(text, #"\bmahnung\b"#) {
            stufe = 0  // nur „Zahlungserinnerung"
        }

        var gebuehr: Int?
        for z in zeilen where enthaelt(z, #"mahngebühr|mahngebuehr|mahnkosten|mahnspesen|mahnauslagen|säumnis|saeumnis"#) && !enthaelt(z, hinweis) {
            if let b = betraege(in: ohneDaten(z)).last, b > 0 { gebuehr = (gebuehr ?? 0) + b }
        }
        return (stufe, gebuehr)
    }

    // MARK: - Werkzeug

    private static func treffer(_ muster: String, _ text: String,
                                optionen: NSRegularExpression.Options = [.caseInsensitive]) -> [[String?]] {
        guard let re = try? NSRegularExpression(pattern: muster, options: optionen) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? nil : ns.substring(with: r)
            }
        }
    }

    private static func enthaelt(_ text: String, _ muster: String) -> Bool {
        !treffer(muster, text).isEmpty
    }

    private static let monate: [String: Int] = [
        "januar": 1, "jan": 1, "februar": 2, "feb": 2, "märz": 3, "maerz": 3, "mär": 3, "mrz": 3,
        "april": 4, "apr": 4, "mai": 5, "juni": 6, "jun": 6, "juli": 7, "jul": 7,
        "august": 8, "aug": 8, "september": 9, "sept": 9, "sep": 9, "oktober": 10, "okt": 10,
        "november": 11, "nov": 11, "dezember": 12, "dez": 12,
    ]

    /// Alle Daten in einer Zeile, in der Reihenfolge ihres Auftretens.
    static func daten(in zeile: String) -> [Kalendertag] {
        var funde: [(Int, Kalendertag)] = []
        let ns = zeile as NSString
        func sammle(_ muster: String, _ bau: ([String?]) -> Kalendertag?) {
            guard let re = try? NSRegularExpression(pattern: muster, options: [.caseInsensitive]) else { return }
            for m in re.matches(in: zeile, range: NSRange(location: 0, length: ns.length)) {
                let g = (0..<m.numberOfRanges).map { i -> String? in
                    let r = m.range(at: i)
                    return r.location == NSNotFound ? nil : ns.substring(with: r)
                }
                if let t = bau(g) { funde.append((m.range.location, t)) }
            }
        }
        // 03.12.2026 · 3.12.26 · 03. 12. 2026
        sammle(#"(?<![\d.,])(\d{1,2})\s?\.\s?(\d{1,2})\s?\.\s?(\d{4}|\d{2})(?![\d,])"#) { g in
            guard let t = Int(g[1] ?? ""), let m = Int(g[2] ?? ""), var j = Int(g[3] ?? "") else { return nil }
            if j < 100 { j += 2000 }
            return Kalendertag(jahr: j, monat: m, tag: t)
        }
        // 3. Dezember 2026 · 3. Dez. 2026
        sammle(#"(?<!\d)(\d{1,2})\.?\s*(januar|jan|februar|feb|märz|maerz|mär|mrz|april|apr|mai|juni|jun|juli|jul|august|aug|september|sept|sep|oktober|okt|november|nov|dezember|dez)\.?\s+(\d{4})"#) { g in
            guard let t = Int(g[1] ?? ""), let m = monate[(g[2] ?? "").lowercased()], let j = Int(g[3] ?? "") else { return nil }
            return Kalendertag(jahr: j, monat: m, tag: t)
        }
        // 2026-12-03
        sammle(#"(?<!\d)(\d{4})-(\d{2})-(\d{2})(?!\d)"#) { g in
            guard let j = Int(g[1] ?? ""), let m = Int(g[2] ?? ""), let t = Int(g[3] ?? "") else { return nil }
            return Kalendertag(jahr: j, monat: m, tag: t)
        }
        return funde.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// Alle Beträge im deutschen Format („1.234,56") in einer Zeile.
    static func betraege(in zeile: String) -> [Int] {
        treffer(#"(?<![\d.,])(-?\d{1,3}(?:\.\d{3})+|-?\d+),(\d{2})(?![\d.,]*\d)"#, zeile).compactMap { g in
            guard let ganz = g[1], let nach = g[2] else { return nil }
            return Geld.cent(aus: ganz + "," + nach)
        }
    }

    private static func ohneDaten(_ zeile: String) -> String {
        var s = zeile
        for muster in [#"\d{1,2}\s?\.\s?\d{1,2}\s?\.\s?\d{2,4}"#, #"\d{4}-\d{2}-\d{2}"#] {
            s = s.replacingOccurrences(of: muster, with: " ", options: .regularExpression)
        }
        return s
    }

    // MARK: - Rechnungsdatum

    private static let geburt = #"geb\.|geboren|geburt|geb\s*:"#

    static func rechnungsdatum(_ zeilen: [String], heute: Kalendertag) -> Kalendertag? {
        let grenze = heute.plus(tage: 3)
        func plausibel(_ t: Kalendertag) -> Bool { t <= grenze && t.jahr >= heute.jahr - 6 }

        // 1. Ausdrücklich benannt
        let schluessel = #"rechnungsdatum|rechnungs-datum|rechnung vom|datum der rechnung|rg\.?\s?-?\s?datum|re\.?\s?-?\s?datum|belegdatum|ausstellungsdatum|ausgestellt am|liquidation vom|liquidationsdatum"#
        if let t = beiSchluessel(zeilen, schluessel, plausibel) { return t }

        // 2. „München, den 03.12.2026" — Ort, Komma, Datum am Zeilenende
        for z in zeilen where !enthaelt(z, geburt) {
            if enthaelt(z, #"^[A-ZÄÖÜ][\wäöüß.\- /()]{1,40},\s*(den\s+)?(\d{1,2}\.|\d{4}-)"#),
               let t = daten(in: z).last, plausibel(t) {
                return t
            }
        }

        // 3. Nur „Datum"
        if let t = beiSchluessel(zeilen, #"(?<![a-zäöüß])datum(?![a-zäöüß])"#, plausibel,
                                 ausser: #"geburt|behandlung|leistung|druck|eingang|zahlung|fällig"#) {
            return t
        }

        // 4. Das späteste plausible Datum außerhalb von Geburtszeilen —
        //    Behandlungstage liegen vor dem Rechnungsdatum.
        let alle = zeilen.filter { !enthaelt($0, geburt) }.flatMap { daten(in: $0) }.filter(plausibel)
        return alle.max()
    }

    /// Datum in der Zeile mit dem Schlüssel (hinter dem Schlüssel), sonst in
    /// den nächsten beiden Zeilen — für Kopfblöcke, in denen die Werte unter
    /// den Überschriften stehen.
    private static func beiSchluessel(_ zeilen: [String], _ schluessel: String,
                                      _ passt: (Kalendertag) -> Bool,
                                      ausser: String? = nil) -> Kalendertag? {
        for (i, z) in zeilen.enumerated() {
            guard let fund = treffer(schluessel, z).first?.first ?? nil,
                  !enthaelt(z, geburt) else { continue }
            if let ausser, enthaelt(z, ausser) { continue }
            let rest: String
            if let r = z.range(of: fund) { rest = String(z[r.upperBound...]) } else { rest = z }
            if let t = daten(in: rest).first(where: passt) { return t }
            for j in (i + 1)..<min(i + 3, zeilen.count) where !enthaelt(zeilen[j], geburt) {
                if let t = daten(in: zeilen[j]).first(where: passt) { return t }
            }
        }
        return nil
    }

    // MARK: - Zahlungsziel

    static func zahlungsziel(_ zeilen: [String], rechnungsdatum: Kalendertag?) -> (datum: Kalendertag?, frist: Int?) {
        let schluessel = #"zahlbar|fällig|faellig|zahlungsziel|zahlungsfrist|spätestens|spaetestens|bis zum|bis\s+\d|begleichen|überweisen|ueberweisen|zahlungseingang"#
        for (i, z) in zeilen.enumerated() where enthaelt(z, schluessel) && !enthaelt(z, geburt) {
            let nachbarn = [z] + (i + 1 < zeilen.count ? [zeilen[i + 1]] : [])
            for n in nachbarn {
                if let t = daten(in: n).first(where: { rechnungsdatum == nil || $0 > rechnungsdatum! }) {
                    return (t, nil)
                }
            }
        }
        let ganz = zeilen.joined(separator: " ")
        let fristMuster = [
            #"(?:innerhalb|binnen)\s+(?:von\s+)?(\d{1,3})\s+(?:kalender|werk)?tag"#,
            #"zahlungs(?:ziel|frist)\s*:?\s*(\d{1,3})\s*tag"#,
            #"(\d{1,3})\s+tage\s+(?:nach|ab)\s+(?:erhalt|zugang|rechnungs|eingang)"#,
            #"(?:innerhalb|binnen)\s+(?:von\s+)?(zwei|drei|vier)\s+wochen"#,
            #"(?:innerhalb|binnen)\s+(?:eines|einem)\s+monat"#,
        ]
        let worte = ["zwei": 14, "drei": 21, "vier": 28]
        for (n, muster) in fristMuster.enumerated() {
            guard let g = treffer(muster, ganz).first else { continue }
            let frist: Int?
            switch n {
            case 3: frist = worte[(g[1] ?? "").lowercased()]
            case 4: frist = 30
            default: frist = Int(g[1] ?? "")
            }
            if let frist, (1...120).contains(frist) {
                return (rechnungsdatum?.plus(tage: frist), frist)
            }
        }
        return (nil, nil)
    }

    // MARK: - Betrag

    static func betrag(_ zeilen: [String]) -> Int? {
        let stark = ["rechnungsbetrag", "gesamtbetrag", "zu zahlender betrag", "zu zahlen", "zahlbetrag",
                     "endbetrag", "offener betrag", "noch offen", "bitte überweisen", "rechnungssumme",
                     "gesamtsumme", "zahlbar", "honorar gesamt", "liquidationsbetrag", "forderungsbetrag",
                     "gesamt-brutto", "gesamtbrutto", "endsumme", "summe eur"]
        let schwach = ["summe", "gesamt", "total", "betrag"]
        let ausser = #"zwischensumme|übertrag|uebertrag|minderung|abzüglich|abzueglich|anzahlung|bereits|teilzahlung|mwst|umsatzsteuer|einzelbetrag"#

        for (gruppe, nachbar) in [(stark, true), (schwach, false)] {
            for wort in gruppe {
                var letzter: Int?
                for (i, z) in zeilen.enumerated() {
                    let klein = z.lowercased()
                    guard klein.contains(wort), !enthaelt(z, ausser) else { continue }
                    if let b = betraege(in: ohneDaten(z)).last, b > 0 {
                        letzter = b
                    } else if nachbar, i + 1 < zeilen.count,
                              let b = betraege(in: ohneDaten(zeilen[i + 1])).first, b > 0 {
                        letzter = b
                    }
                }
                if let letzter { return letzter }
            }
        }
        // Notnagel: der größte Betrag mit Euro-Zeichen, sonst der größte überhaupt
        let mitEuro = zeilen.filter { $0.contains("€") || $0.uppercased().contains("EUR") }
            .flatMap { betraege(in: ohneDaten($0)) }
        if let m = mitEuro.max(), m > 0 { return m }
        return zeilen.flatMap { betraege(in: ohneDaten($0)) }.max().flatMap { $0 > 0 ? $0 : nil }
    }

    // MARK: - Nummer

    static func rechnungsnummer(_ zeilen: [String]) -> String? {
        let schluessel = #"(rechnungs?\s?-?\s?nr\.?|rechnungsnummer|rechnungs-nummer|rechnung\s+nr\.?|rechnung\s+nummer|rg\.?\s?-?\s?nr\.?|re\.?\s?-?\s?nr\.?|beleg\s?-?\s?nr\.?|belegnummer|liquidations?\s?-?\s?nr\.?)"#
        func nummer(_ s: String) -> String? {
            for g in treffer(#"(?<![\w])([A-Z0-9][A-Z0-9\-/.]{2,24})(?![\w])"#, s) {
                guard let n = g[1] else { continue }
                let rein = n.trimmingCharacters(in: CharacterSet(charactersIn: ".-/"))
                if rein.contains(where: \.isNumber), daten(in: rein).isEmpty, betraege(in: rein).isEmpty,
                   rein.count >= 3 {
                    return rein
                }
            }
            return nil
        }
        for (i, z) in zeilen.enumerated() {
            guard let g = treffer(schluessel, z).first, let fund = g[0],
                  let r = z.range(of: fund) else { continue }
            let rest = String(z[r.upperBound...]).replacingOccurrences(of: #"^[\s:.#]+"#, with: "", options: .regularExpression)
            if let n = nummer(rest) { return n }
            if i + 1 < zeilen.count {
                // Kopfblock: „Rechnungsdatum  Rechnungsnummer  Kundennummer" und
                // darunter „03.12.2026  4711  0815" — die Spalte zählt.
                let kopf = z.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
                let werte = zeilen[i + 1].split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
                if kopf.count == werte.count,
                   let spalte = kopf.firstIndex(where: { !treffer(schluessel, $0).isEmpty }),
                   let n = nummer(werte[spalte]) {
                    return n
                }
                if let n = ohneDaten(zeilen[i + 1]).split(whereSeparator: { $0 == " " || $0 == "\t" }).lazy.compactMap({ nummer(String($0)) }).first {
                    return n
                }
            }
        }
        return nil
    }

    // MARK: - Bank

    static func iban(_ zeilen: [String]) -> String? {
        if let i = ibanSuchen(zeilen) { return i }
        // Über zwei Zeilen umbrochen: „IBAN DE89 3704 0044" / „0532 0130 00".
        guard zeilen.count > 1 else { return nil }
        var paare: [String] = []
        for i in 0..<(zeilen.count - 1) {
            let paar: String = zeilen[i] + " " + zeilen[i + 1]
            paare.append(paar)
        }
        return ibanSuchen(paare)
    }

    /// Sucht Kandidaten: Ländercode, zwei Prüfziffern (eine davon darf als
    /// O, I, S … verlesen sein), dann Blöcke — getrennt durch Leerzeichen, Punkt oder
    /// Bindestrich, wie die Texterkennung Lücken eben liest.
    private static func ibanSuchen(_ zeilen: [String]) -> String? {
        for z in zeilen {
            let gross = z.uppercased()
            // Als Vorausschau: Jede Stelle ist ein eigener Kandidat. Sonst
            // schluckte „…CHEN IBAN DE89 …" als ein falscher Treffer die
            // echte IBAN dahinter.
            let muster = #"(?=([A-Z]{2}[\s.\-]?(?:[0-9][0-9OIDQLSBZG]|[0-9OIDQLSBZG][0-9])(?:[\s.\-]?[A-Z0-9]){11,30}))"#
            for g in treffer(muster, gross, optionen: []) {
                guard let roh = g[1] else { continue }
                if let i = ibanPruefen(roh) { return i }
            }
        }
        return nil
    }

    /// Alte Angabe „Konto-Nr. 1234567 · BLZ 370 400 44": die deutsche IBAN
    /// daraus errechnen (DE + Prüfziffern + BLZ + Kontonummer auf zehn
    /// Stellen). Das stimmt für fast alle Banken; einige wenige haben
    /// Sonderregeln — deshalb als „errechnet" markiert.
    static func ibanAusKonto(_ zeilen: [String]) -> String? {
        let text = zeilen.joined(separator: "\n")
        guard let b = treffer(#"\bblz\.?\s*:?\s*(\d{3}\s?\d{3}\s?\d{2})(?!\d)"#, text).first?[1],
              let k = treffer(#"(?:\bkonto(?:-?\s?nr\.?|nummer)|\bkto\.?(?:\s?-?\s?nr\.?)?)\s*:?\s*(\d(?:\s?\d){2,9})(?!\d)"#, text).first?[1]
        else { return nil }
        let blz = b.filter(\.isNumber)
        let konto = k.filter(\.isNumber)
        guard blz.count == 8, (3...10).contains(konto.count) else { return nil }
        let bban = blz + String(repeating: "0", count: 10 - konto.count) + konto
        // Prüfziffern nach ISO 7064: BBAN + „DE00" als Zahl (D = 13, E = 14).
        var rest = 0
        for c in bban + "131400" {
            rest = (rest * 10 + (c.wholeNumberValue ?? 0)) % 97
        }
        let pruef = 98 - rest
        let iban = "DE" + (pruef < 10 ? "0" : "") + String(pruef) + bban
        return ibanGueltig(iban) ? ibanGruppiert(iban) : nil
    }

    /// Für die Texterkennung: Vision liefert je Textstück mehrere Lesarten.
    /// Sieht die erste nach IBAN aus, besteht aber die Prüfsumme nicht,
    /// gilt die erste Lesart, die sie besteht.
    static func besteLesart(_ lesarten: [String]) -> String {
        guard let erste = lesarten.first else { return "" }
        guard lesarten.count > 1, iban([erste]) == nil,
              !treffer(#"[A-Z]{2}\s?[0-9OIS]{2}(?:\s?[A-Z0-9]){8,}"#, erste.uppercased(), optionen: []).isEmpty
        else { return erste }
        return lesarten.dropFirst().first { iban([$0]) != nil } ?? erste
    }

    /// Steht eine Bankverbindung auf der Seite, aber keine gültige IBAN
    /// wurde gelesen? Dann lohnt ein zweiter Durchgang.
    static func bankdatenNachlesen(_ zeilen: [String]) -> Bool {
        guard iban(zeilen) == nil, ibanAusKonto(zeilen) == nil else { return false }
        return zeilen.contains { enthaelt($0, #"\biban\b|\bkonto\b|\bkto\b|bankverbindung"#) }
    }

    /// Prüft und bereinigt eine IBAN. Für deutsche IBANs werden typische
    /// Verwechslungen der Texterkennung (O/0, I/1, S/5, B/8) zurückgedreht —
    /// eine deutsche IBAN hat hinter „DE" nur Ziffern. Gültig ist nur, was
    /// die Prüfsumme besteht.
    static func ibanPruefen(_ eingabe: String) -> String? {
        var s = eingabe.uppercased().filter { $0.isLetter || $0.isNumber }
        guard s.count >= 15 else { return nil }
        let land = String(s.prefix(2))
        if land == "DE" {
            let ersatz: [Character: Character] = ["O": "0", "D": "0", "Q": "0", "I": "1", "L": "1", "S": "5", "B": "8", "Z": "2", "G": "6"]
            let rest = s.dropFirst(2).prefix(20).map { ersatz[$0] ?? $0 }
            s = "DE" + String(rest)
            guard s.count == 22 else { return nil }
        }
        let laengen: [String: Int] = ["DE": 22, "AT": 20, "CH": 21, "LU": 20, "NL": 18, "BE": 16, "FR": 27, "IT": 27, "ES": 24, "LI": 21]
        if let l = laengen[land] {
            guard s.count >= l else { return nil }
            s = String(s.prefix(l))
        }
        guard ibanGueltig(s) else { return nil }
        return ibanGruppiert(s)
    }

    static func ibanGueltig(_ iban: String) -> Bool {
        let s = iban.uppercased().filter { !$0.isWhitespace }
        guard s.count >= 15, s.count <= 34 else { return false }
        let umgestellt = s.dropFirst(4) + s.prefix(4)
        var rest = 0
        for c in umgestellt {
            if let d = c.wholeNumberValue, c.isASCII {
                rest = (rest * 10 + d) % 97
            } else if let a = c.asciiValue, c.isLetter {
                let wert = Int(a) - 55
                rest = (rest * 100 + wert) % 97
            } else {
                return false
            }
        }
        return rest == 1
    }

    static func ibanGruppiert(_ iban: String) -> String {
        let s = iban.uppercased().filter { !$0.isWhitespace }
        return stride(from: 0, to: s.count, by: 4).map { i -> String in
            let a = s.index(s.startIndex, offsetBy: i)
            let b = s.index(a, offsetBy: min(4, s.count - i))
            return String(s[a..<b])
        }.joined(separator: " ")
    }

    static func bic(_ zeilen: [String]) -> String? {
        for z in zeilen {
            // „BIC", auch als „B1C"/„BlC" gelesen, oder „SWIFT".
            if let g = treffer(#"(?:\bb[i1l]c|swift)(?:[\s\-/]*code)?\s*[:.]?\s*([A-Z]{4}\s?[A-Z]{2}\s?[A-Z0-9]{2}(?:\s?[A-Z0-9]{3})?)(?![A-Z0-9])"#, z).first,
               let b = g[1] {
                let rein = b.uppercased().filter { !$0.isWhitespace }
                if rein.count == 8 || rein.count == 11 { return rein }
            }
        }
        return nil
    }

    /// Ohne „BIC" davor: ein Wort aus GROSSBUCHSTABEN mit dem Aufbau einer
    /// BIC (vier Buchstaben Bank, Land der IBAN, zwei Zeichen Ort,
    /// wahlweise drei Zeichen Filiale) — nur in Zeilen der Bankverbindung.
    static func bicOhneMarke(_ zeilen: [String], iban: String?) -> String? {
        let land = iban.map { String($0.prefix(2)) } ?? "DE"
        for z in zeilen where enthaelt(z, #"iban|bank|konto|kto|sparkasse|swift|blz"#) {
            for g in treffer(#"(?<![A-Za-z0-9])([A-Z]{4}"# + land + #"[A-Z0-9]{2}(?:[A-Z0-9]{3})?)(?![A-Za-z0-9])"#, z, optionen: []) {
                if let b = g[1], b.count == 8 || b.count == 11 { return b }
            }
        }
        return nil
    }

    /// Wer das Geld bekommt. Starke Marken gelten auch ohne Doppelpunkt
    /// („Kontoinhaber Dr. med. Huber"), schwache nur mit („Empfänger:").
    /// NIE „Leistungsempfänger" oder „Rechnungsempfänger" — das ist der
    /// Patient. Der Name endet an der Nachbarspalte (Tabulator) oder vor
    /// „IBAN", „Bank", „Tel." …
    static func kontoinhaber(_ zeilen: [String]) -> String? {
        let stark = #"(?<![a-zäöüß])(?:konto-?\s?inhaber(?:in)?|kto\.?-?\s?inh(?:aber(?:in)?|\.)|zahlungsempfänger(?:in)?|begünstigte[r]?|account\s+holder)\s*[:.]?\s+([^\t]{3,90})"#
        let schwach = #"(?<![a-zäöüß])(?:empfänger(?:in)?|inhaber(?:in)?)\s*:\s*([^\t]{3,90})"#
        for muster in [stark, schwach] {
            for z in zeilen {
                guard let n = treffer(muster, z).first?[1] else { continue }
                if let name = namenEnde(n) { return name }
            }
        }
        return nil
    }

    private static func namenEnde(_ roh: String) -> String? {
        var t = roh.components(separatedBy: CharacterSet(charactersIn: "·•|,;")).first ?? roh
        if let r = t.range(of: #"\s+(?:iban|bic|swift|bankverbindung|bank\b|konto|kto\b|blz|tel\b|tel\.|telefon|fax|e-?mail|www\.|ust|steuer|st\.-?nr|sparkasse|volksbank|raiffeisen|apobank|apotheker-\s?und|deutsche\s+bank|commerzbank|postbank|hypovereinsbank|unicredit)"#,
                           options: [.regularExpression, .caseInsensitive]) {
            t = String(t[..<r.lowerBound])
        }
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " \t:.-–"))
        guard t.count >= 3, t.contains(where: \.isLetter), !enthaelt(t, #"\biban\b|\bbic\b|^\d"#) else { return nil }
        return t
    }

    static func verwendungszweck(_ zeilen: [String]) -> String? {
        for z in zeilen {
            if let g = treffer(#"verwendungszweck\s*:\s*(.{3,80})"#, z).first, let t = g[1] {
                return t.trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    static func standardzweck(_ v: Lesevorschlag) -> String? {
        var teile: [String] = []
        if let n = v.rechnungsnummer { teile.append("Rechnung \(n)") }
        if let d = v.rechnungsdatum { teile.append("vom \(d.text)") }
        if let p = v.patient { teile.append(p) }
        return teile.isEmpty ? nil : teile.joined(separator: " ")
    }

    // MARK: - Wer

    private static let abrechnungsmarken = [
        #"privatärztliche\s+verrechnungsstelle"#, #"verrechnungsstelle"#, #"\bpvs\b"#, #"\bmedas\b"#,
        #"\bunimed\b"#, #"dr\.\s*meindl"#, #"mediserv"#, #"health\s+ag"#, #"bfs\s+health"#, #"\bzmv\b"#,
        #"\bdzr\b"#, #"\babz\b"#, #"abrechnungsstelle"#, #"abrechnungszentrum"#, #"abrechnungsgesellschaft"#,
        #"rechenzentrum"#, #"\barz\b"#, #"\bnelly\b"#, #"factoring"#, #"\bpas\b"#, #"verrechnungs"#,
    ]

    static func abrechnungsstelle(_ zeilen: [String]) -> String? {
        let bereich = zeilen.prefix(max(12, zeilen.count * 2 / 3))
        for z in bereich {
            for marke in abrechnungsmarken where enthaelt(z, marke) {
                if enthaelt(z, #"herrn|frau\s|patient"#) { continue }
                return abschnitt(z, mit: marke)
            }
        }
        return nil
    }

    private static let arztmarken = [
        #"dr\.\s*med"#, #"\bdr\.\s"#, #"\bdr\."#, #"\bprof\."#, #"gemeinschaftspraxis"#, #"\bpraxis"#,
        #"facharzt"#, #"fachärztin"#, #"zahnarzt"#, #"zahnärzt"#, #"\bmvz\b"#, #"versorgungszentrum"#,
        #"klinik"#, #"krankenhaus"#, #"\blabor"#, #"radiolog"#, #"physiotherap"#, #"heilpraktiker"#,
        #"psychotherap"#, #"orthopäd"#, #"kardiolog"#, #"dermatolog"#, #"augenarzt"#, #"augenärzt"#,
        #"hautarzt"#, #"frauenarzt"#, #"gynäkolog"#, #"kinderarzt"#, #"hausarzt"#, #"internist"#,
        #"chirurg"#, #"urolog"#, #"\bhno\b"#, #"zahnmedizin"#, #"kieferorthop"#, #"neurolog"#,
        #"ärztin"#, #"arzt\b"#, #"ergotherap"#, #"logopäd"#, #"osteopath"#,
    ]

    static func aussteller(_ zeilen: [String], ohne stelle: String?) -> String? {
        // 1. Ausdrücklich genannt — bei Rechnungen über eine Abrechnungsstelle
        let hinweis = #"(?:leistungserbringer(?:in)?|behandelnde[rs]?\s+(?:arzt|ärztin)|rechnungssteller(?:in)?|im\s+auftrag\s+(?:von|der|des)|für\s+(?:die\s+)?(?:ärztlichen\s+)?leistungen\s+(?:von|der|des)|liquidierende[rs]?\s+(?:arzt|ärztin))\s*:?\s*(.*)"#
        for (i, z) in zeilen.enumerated() {
            guard let g = treffer(hinweis, z).first else { continue }
            var name = (g[1] ?? "").trimmingCharacters(in: .whitespaces)
            if name.count < 3, i + 1 < zeilen.count { name = zeilen[i + 1] }
            // „Dr. med. Petra Wolf, Hautärztin" → der Name vor dem Komma
            if let vorn = name.split(separator: ",").first, vorn.count >= 3 { name = String(vorn) }
            let rein = aufraeumen(name)
            if rein.count >= 3 { return rein }
        }

        // 2. Die beste Zeile mit einer Arztmarke, bevorzugt oben auf der Seite
        var bester: (punkte: Int, text: String)?
        let n = zeilen.count
        for (i, z) in zeilen.enumerated() {
            let klein = z.lowercased()
            if enthaelt(z, #"^(herrn?|frau|familie|an\s|patient|versichert|empfänger|kontoinhaber)\b"#) { continue }
            if enthaelt(z, #"iban|\bbic\b|bankverbindung|steuer|ust-|finanzamt|seite\s+\d|geb\.|geburt"#),
               !klein.contains("dr.") { continue }
            // Zeile direkt unter „Herrn"/„Frau" ist die Anschrift des Patienten
            let davor = zeilen[max(0, i - 2)..<i].map { $0.lowercased() }
            if davor.contains(where: { ["herrn", "herr", "frau", "familie", "an"].contains($0) || $0.hasPrefix("herrn ") }) {
                continue
            }
            if let stelle, z.contains(stelle) { continue }
            guard let marke = arztmarken.first(where: { enthaelt(z, $0) }) else { continue }
            var punkte = 10
            if enthaelt(z, #"dr\.\s*med|praxis|facharzt|fachärztin|mvz|zahnarzt|zahnärzt"#) { punkte += 4 }
            if i < max(3, n / 4) { punkte += 4 } else if i < n / 2 { punkte += 1 } else { punkte -= 4 }
            if z.count > 80 { punkte -= 3 }
            if enthaelt(z, #"\d{5}\s"#) { punkte -= 1 }  // eine Postleitzahl: eher eine Absenderzeile
            let text = abschnitt(z, mit: marke)
            if text.count < 4 { continue }
            if bester == nil || punkte > bester!.punkte { bester = (punkte, text) }
        }
        return bester.map { aufraeumen($0.text) }
    }

    /// Aus „Dr. med. A. Müller · Hauptstr. 1 · 80331 München" das Stück mit
    /// der Marke.
    private static func abschnitt(_ zeile: String, mit marke: String) -> String {
        let teile = zeile
            .replacingOccurrences(of: " - ", with: "·")
            .replacingOccurrences(of: " – ", with: "·")
            .components(separatedBy: CharacterSet(charactersIn: "·•|,;\t"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return teile.first(where: { enthaelt($0, marke) }) ?? zeile
    }

    private static func aufraeumen(_ s: String) -> String {
        var t = s.replacingOccurrences(of: #"^(absender|von)\s*:\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
        t = t.components(separatedBy: CharacterSet(charactersIn: "·•|\t")).first ?? t
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–"))
        if t.count > 70 { t = String(t.prefix(70)) }
        return t
    }

    static func patient(_ zeilen: [String]) -> String? {
        let muster = #"(?:patient(?:in)?|behandelte\s+person|versicherte\s+person|leistungsempfänger(?:in)?|behandlung\s+(?:von|für))\s*:\s*(.{2,60})"#
        for z in zeilen {
            guard let g = treffer(muster, z).first, var n = g[1] else { continue }
            n = n.replacingOccurrences(of: #"^(herrn?|frau)\s+"#, with: "", options: [.regularExpression, .caseInsensitive])
            n = n.replacingOccurrences(of: #"\s*,?\s*(geb\.|geboren|\*|\d{1,2}\.\d{1,2}\.).*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            n = n.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:"))
            if n.count >= 2 { return n }
        }
        return nil
    }

    // MARK: - Was

    static func behandlung(_ zeilen: [String], rechnungsdatum: Kalendertag?) -> String? {
        func spanne(_ d: [Kalendertag]) -> String? {
            guard let a = d.min(), let b = d.max() else { return nil }
            return a == b ? a.text : "\(a.text) – \(b.text)"
        }
        let schluessel = #"behandlungszeitraum|behandlungsdatum|behandlungstag|behandlung\s+(?:vom|am)|leistungszeitraum|leistungsdatum|zeitraum"#
        for (i, z) in zeilen.enumerated() where enthaelt(z, schluessel) {
            var d = daten(in: z)
            if d.isEmpty, i + 1 < zeilen.count { d = daten(in: zeilen[i + 1]) }
            if let s = spanne(d) { return s }
        }
        // Die Tage aus der Leistungstabelle: Zeilen mit Datum UND Betrag
        let tabelle = zeilen.filter { !enthaelt($0, geburt) && !betraege(in: ohneDaten($0)).isEmpty }
            .flatMap { daten(in: $0) }
            .filter { rechnungsdatum == nil || $0 <= rechnungsdatum! }
        return spanne(tabelle)
    }

    private static let leistungen: [(String, String)] = [
        (#"beratung"#, "Beratung"),
        (#"untersuchung"#, "Untersuchung"),
        (#"vorsorge|früherkennung|check-?up"#, "Vorsorge"),
        (#"blutentnahme|laborator|\blabor|blutbild|\bbsg\b|\bcrp\b|\btsh\b"#, "Labor"),
        (#"sonograph|ultraschall|duplex|doppler"#, "Ultraschall"),
        (#"röntgen|roentgen"#, "Röntgen"),
        (#"magnetresonanz|\bmrt\b|kernspin"#, "MRT"),
        (#"computertomograph|\bct\b"#, "CT"),
        (#"elektrokardiogra|\bekg\b|belastungs-?ekg"#, "EKG"),
        (#"lungenfunktion|spirometr"#, "Lungenfunktion"),
        (#"impfung|vakzin"#, "Impfung"),
        (#"injektion|infusion"#, "Injektion"),
        (#"zahnreinigung|\bpzr\b|prophylaxe"#, "Zahnreinigung"),
        (#"füllung|kompositfüllung|inlay"#, "Füllung"),
        (#"\bkrone|brücke|implantat"#, "Zahnersatz"),
        (#"wurzelkanal|wurzelbehandlung"#, "Wurzelbehandlung"),
        (#"krankengymnastik|physiotherap|manuelle therapie|lymphdrainage"#, "Physiotherapie"),
        (#"massage"#, "Massage"),
        (#"psychotherap|tiefenpsycholog|verhaltenstherap"#, "Psychotherapie"),
        (#"operation|operativ|eingriff|exzision|naht"#, "Eingriff"),
        (#"narkose|anästhes|anaesthes"#, "Narkose"),
        (#"akupunktur"#, "Akupunktur"),
        (#"endoskop|gastroskop|koloskop|darmspiegelung|magenspiegelung"#, "Endoskopie"),
        (#"hautkrebs|dermatoskop"#, "Hautkrebsvorsorge"),
        (#"sehschärfe|refraktion|augenhintergrund|tonometr"#, "Augenuntersuchung"),
        (#"hausbesuch|besuch"#, "Hausbesuch"),
        (#"bericht|gutachten|attest|bescheinigung"#, "Bericht"),
    ]

    static func leistung(_ zeilen: [String]) -> String? {
        let ganz = zeilen.joined(separator: "\n")
        var gefunden: [String] = []
        for (muster, name) in leistungen where enthaelt(ganz, muster) && !gefunden.contains(name) {
            gefunden.append(name)
        }
        var fach: String?
        if let g = treffer(#"fach(?:arzt|ärztin|aerztin|praxis)\s+für\s+([A-Za-zÄÖÜäöüß\- ]{4,40}?)(?:\s*[·•|,\n]|$)"#, ganz).first {
            fach = g[1]?.trimmingCharacters(in: .whitespaces)
        }
        var diagnose: String?
        for z in zeilen {
            if let g = treffer(#"diagnosen?\s*:\s*(.{3,80})"#, z).first, let d = g[1] {
                diagnose = d.trimmingCharacters(in: .whitespaces)
                break
            }
        }
        let liste = gefunden.prefix(4).joined(separator: ", ")
        var teile: [String] = []
        if let fach, !fach.isEmpty { teile.append(fach) }
        if !liste.isEmpty { teile.append(liste) }
        if teile.isEmpty, let diagnose { teile.append(diagnose) }
        guard !teile.isEmpty else { return nil }
        return teile.joined(separator: ": ")
    }
}
