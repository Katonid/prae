import Foundation

// MARK: - Kalendertag

/// Ein Tag aus drei Zahlen — kein Augenblick auf der Weltuhr.
///
/// Ein Rechnungsdatum ist „der 3. Dezember", nicht „3. Dezember, 0:00 Uhr
/// in Berlin". Als `Date` gespeichert, rutscht es auf einem Gerät mit
/// anderer Zeitzone (iPad auf Reisen) auf den Vortag. Deshalb wird es als
/// Zeichenkette „2026-12-03" abgelegt und erst zum Anzeigen in ein `Date`
/// verwandelt (Mittag Ortszeit, also weit weg von jeder Tagesgrenze).
struct Kalendertag: Hashable, Comparable, Codable, Sendable {
    let jahr: Int
    let monat: Int
    let tag: Int

    init?(jahr: Int, monat: Int, tag: Int) {
        guard (1900...2200).contains(jahr), (1...12).contains(monat), tag >= 1 else { return nil }
        var teile = DateComponents()
        teile.year = jahr
        teile.month = monat
        guard let ersterTag = Calendar.gregorianisch.date(from: teile),
              let tage = Calendar.gregorianisch.range(of: .day, in: .month, for: ersterTag),
              tage.contains(tag)
        else { return nil }
        self.jahr = jahr
        self.monat = monat
        self.tag = tag
    }

    init(_ datum: Date, kalender: Calendar = .current) {
        let teile = kalender.dateComponents([.year, .month, .day], from: datum)
        jahr = teile.year ?? 2000
        monat = teile.month ?? 1
        tag = teile.day ?? 1
    }

    static var heute: Kalendertag { Kalendertag(Date()) }

    /// Mittag Ortszeit — für DatePicker, Benachrichtigungen und Rechnungen.
    var datum: Date {
        var teile = DateComponents()
        teile.year = jahr
        teile.month = monat
        teile.day = tag
        teile.hour = 12
        return Calendar.current.date(from: teile) ?? Date()
    }

    func plus(tage anzahl: Int) -> Kalendertag {
        let neu = Calendar.gregorianisch.date(byAdding: .day, value: anzahl, to: mittagUTC) ?? mittagUTC
        return Kalendertag(neu, kalender: .gregorianisch)
    }

    /// Ganze Tage von hier bis `ziel` (negativ, wenn `ziel` davor liegt).
    func tage(bis ziel: Kalendertag) -> Int {
        Calendar.gregorianisch.dateComponents([.day], from: mittagUTC, to: ziel.mittagUTC).day ?? 0
    }

    private var mittagUTC: Date {
        var teile = DateComponents()
        teile.year = jahr
        teile.month = monat
        teile.day = tag
        teile.hour = 12
        return Calendar.gregorianisch.date(from: teile) ?? Date()
    }

    /// „03.12.2026"
    var text: String { String(format: "%02d.%02d.%04d", tag, monat, jahr) }
    /// „2026-12-03" — für Dateinamen und die Ablage.
    var iso: String { String(format: "%04d-%02d-%02d", jahr, monat, tag) }

    /// „Do., 3. Dez. 2026"
    var lang: String {
        datum.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year().locale(Locale(identifier: "de_DE")))
    }

    /// „3. Dez."
    var kurz: String {
        datum.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "de_DE")))
    }

    static func < (a: Kalendertag, b: Kalendertag) -> Bool {
        (a.jahr, a.monat, a.tag) < (b.jahr, b.monat, b.tag)
    }

    init(iso: String) throws {
        let teile = iso.split(separator: "-").compactMap { Int($0) }
        guard teile.count == 3, let t = Kalendertag(jahr: teile[0], monat: teile[1], tag: teile[2]) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Kein Datum: \(iso)"))
        }
        self = t
    }

    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        try self.init(iso: text)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(iso)
    }
}

extension Calendar {
    /// Gregorianisch in UTC — nur zum Rechnen mit Kalendertagen.
    static let gregorianisch: Calendar = {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = TimeZone(identifier: "UTC")!
        return k
    }()
}

// MARK: - Geld

/// Beträge werden in CENT gerechnet, nie als Gleitkommazahl. 0,1 + 0,2 ist
/// in `Double` nicht 0,3 — und bei einer Erstattung, die auf den Cent mit
/// dem Bescheid verglichen wird, wäre genau das eine falsche Abweichung.
enum Geld {
    /// „1.234,56 €"
    static func text(_ cent: Int, zeichen: Bool = true) -> String {
        let negativ = cent < 0
        let betrag = abs(cent)
        let euro = betrag / 100
        let rest = betrag % 100
        var ziffern = String(euro)
        var gruppiert = ""
        while ziffern.count > 3 {
            let ende = ziffern.index(ziffern.endIndex, offsetBy: -3)
            gruppiert = "." + ziffern[ende...] + gruppiert
            ziffern = String(ziffern[..<ende])
        }
        gruppiert = ziffern + gruppiert
        let zahl = (negativ ? "−" : "") + gruppiert + "," + String(format: "%02d", rest)
        return zeichen ? zahl + " €" : zahl
    }

    /// Liest „1.234,56", „1234,56 €", „EUR 12,00", „12.5", „12" — und gibt
    /// `nil` zurück, wenn kein Betrag darin steht.
    static func cent(aus eingabe: String) -> Int? {
        var s = eingabe.replacingOccurrences(of: "−", with: "-")
        s = String(s.filter { "0123456789,.-".contains($0) })
        guard s.contains(where: \.isNumber) else { return nil }
        let negativ = s.hasPrefix("-")
        s = s.replacingOccurrences(of: "-", with: "")

        var ganz = s
        var nachkomma = ""
        if let komma = s.lastIndex(of: ",") {
            ganz = String(s[..<komma]).replacingOccurrences(of: ".", with: "")
            nachkomma = String(s[s.index(after: komma)...]).replacingOccurrences(of: ".", with: "")
        } else if let punkt = s.lastIndex(of: ".") {
            let danach = String(s[s.index(after: punkt)...])
            let punkte = s.filter { $0 == "." }.count
            if punkte > 1 || danach.count == 3 {
                // „1.234" und „1.234.567" sind Tausender, nicht Nachkommastellen
                ganz = s.replacingOccurrences(of: ".", with: "")
            } else {
                ganz = String(s[..<punkt]).replacingOccurrences(of: ".", with: "")
                nachkomma = danach
            }
        }
        if ganz.isEmpty { ganz = "0" }
        guard let euro = Int(ganz) else { return nil }
        let zwei = String((nachkomma + "00").prefix(2))
        guard let c = Int(zwei) else { return nil }
        let wert = euro * 100 + c
        return negativ ? -wert : wert
    }

    /// Anteil in Prozent, kaufmännisch auf den Cent gerundet.
    static func anteil(_ cent: Int, prozent: Int) -> Int {
        let p = max(0, min(100, prozent))
        return Int((Double(cent) * Double(p) / 100).rounded())
    }
}

// MARK: - Nachsichtiges Lesen

/// Liest einen Wert, wenn er da ist und passt — sonst die Vorgabe.
///
/// Ein neues Feld darf eine gespeicherte Rechnung nie unlesbar machen
/// (Lehre aus dem Reisebuch 1.0.3 und 1.0.12: Jeder Typ, der wächst,
/// bekommt seinen Leser, bevor er wächst).
extension KeyedDecodingContainer {
    func wert<T: Decodable>(_ schluessel: Key, _ vorgabe: T) -> T {
        (try? decodeIfPresent(T.self, forKey: schluessel)) ?? vorgabe
    }

    func wahlweise<T: Decodable>(_ schluessel: Key) -> T? {
        (try? decodeIfPresent(T.self, forKey: schluessel)) ?? nil
    }
}

// MARK: - Belegart

/// Was eingescannt wurde. Eine Arztrechnung ist DIN A4 und wird überwiesen;
/// ein Apothekenbeleg (Privatrezept mit Taxe der Apotheke, Quittung,
/// Kassenbon) ist kleiner und an der Kasse schon bezahlt — eingereicht bei
/// Kasse und Beihilfe wird er trotzdem (Ansage des Nutzers, 12/2026).
enum Belegart: String, Codable, CaseIterable, Identifiable, Sendable {
    case arztrechnung, apotheke

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .arztrechnung: return "Arztrechnung"
        case .apotheke: return "Apotheke"
        }
    }

    var symbol: String {
        switch self {
        case .arztrechnung: return "stethoscope"
        case .apotheke: return "pills.fill"
        }
    }
}

// MARK: - Papierformat

/// Wie groß ein Beleg in Wirklichkeit ist — damit er in DIESER Größe gedruckt
/// wird und nicht auf A4 aufgeblasen (Ansage des Nutzers, 12/2026: „ein
/// Rezept im A6-Format wird flächenfüllend auf A4 gedruckt").
///
/// Das Kassen- und Privatrezept (Muster 16) ist DIN A6 quer, 148 × 105 mm.
/// Die Form eines Scans sagt A4 und A5 NICHT auseinander (beide 1 : 1,41);
/// deshalb erkennt die App nur, was sie sicher erkennen kann, und der Nutzer
/// stellt den Rest ein.
enum Papierformat: String, Codable, CaseIterable, Identifiable, Sendable {
    case a4, a5, a6, rezept, bon, eigen

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .a4: return "DIN A4"
        case .a5: return "DIN A5"
        case .a6: return "DIN A6"
        case .rezept: return "Rezept"
        case .bon: return "Kassenbon"
        case .eigen: return "Eigene Breite"
        }
    }

    var hinweis: String {
        switch self {
        case .a4: return "210 × 297 mm · Rechnung, Brief"
        case .a5: return "148 × 210 mm · halbe Seite"
        case .a6: return "105 × 148 mm · Postkarte, Quittung"
        case .rezept: return "148 × 105 mm · DIN A6 quer, Muster 16"
        case .bon: return "8 cm breit · Kasse, Apotheke"
        case .eigen: return "Breite selbst angeben"
        }
    }

    var symbol: String {
        switch self {
        case .a4, .a5, .a6: return "doc"
        case .rezept: return "cross.case"
        case .bon: return "scroll"
        case .eigen: return "ruler"
        }
    }

    /// Kurze und lange Seite in mm; `nil` = nur die Breite steht fest, die
    /// Höhe ergibt sich aus dem Scan.
    var masse: (kurz: Double, lang: Double)? {
        switch self {
        case .a4: return (210, 297)
        case .a5: return (148, 210)
        case .a6, .rezept: return (105, 148)
        case .bon, .eigen: return nil
        }
    }

    static let bonBreiteMM = 80
    static let eigeneVorgabeMM = 120

    /// Die Seitengröße in mm für eine Seite mit dieser Form (Breite und Höhe
    /// in beliebiger Einheit). Bei den DIN-Formaten wird die Seite so groß,
    /// dass sie in das Format passt — hochkant oder quer, wie der Scan liegt.
    /// Ein Scan ist nie genau 1 : 1,41; er wird nicht verzerrt.
    func seite(breite: Double, hoehe: Double, eigeneBreiteMM: Int? = nil) -> (breite: Double, hoehe: Double) {
        let b = max(breite, 1), h = max(hoehe, 1)
        if let m = masse {
            let quer = b > h
            let fb = quer ? m.lang : m.kurz
            let fh = quer ? m.kurz : m.lang
            let s = min(fb / b, fh / h)
            return (b * s, h * s)
        }
        let breiteMM = Double(self == .bon ? Papierformat.bonBreiteMM : (eigeneBreiteMM ?? Papierformat.eigeneVorgabeMM))
        return (breiteMM, breiteMM * h / b)
    }

    /// Millimeter in PDF-Punkt (1/72 Zoll).
    static func punkte(_ mm: Double) -> Double { mm * 72 / 25.4 }
    static func millimeter(_ punkte: Double) -> Double { punkte * 25.4 / 72 }

    /// Steht auf dem Beleg, dass er ein Rezept ist? Nur eindeutige Marken —
    /// „Rezept" allein steht auch auf Arztrechnungen (GOÄ 2:
    /// „Wiederholungsrezept").
    static func rezeptMarke(_ text: String) -> Bool {
        let t = text.lowercased()
        let marken = ["muster 16", "privatrezept", "privat-rezept", "aut idem", "aut-idem", "noctu",
                      "gebühr frei", "gebühr pfl", "geb.-pfl", "gebühren-pfl", "betriebsstätten-nr",
                      "kostenträgerkennung", "btm-rezept", "grünes rezept", "apotheken-nummer", "apotheken-nr"]
        return marken.contains { t.contains($0) }
    }

    /// Format aus der Form der ersten Seite und dem gelesenen Text.
    /// - Lang und schmal (Höhe > 1,8 × Breite): Kassenbon.
    /// - Rezeptmarke im Text: Rezept — auch wenn es hochkant gescannt wurde.
    /// - Quer: Rezept (das häufigste querliegende Blatt beim Arzt).
    /// - Hochkant: Apothekenbeleg A5, sonst A4.
    static func erkennen(breite: Double, hoehe: Double, text: String, art: Belegart) -> Papierformat {
        let verhaeltnis = hoehe / max(breite, 1)
        if verhaeltnis > 1.8 { return .bon }
        if rezeptMarke(text) { return .rezept }
        if verhaeltnis < 0.85 { return .rezept }
        return art == .apotheke ? .a5 : .a4
    }
}

// MARK: - Aufteilung

/// Wer eine Rechnung trägt (Ansage des Nutzers, 12/2026): Bei hohen
/// Rechnungen rechnet etwa ein Krankenhaus direkt mit der Krankenkasse ab,
/// und nur der Rest geht — voll — an die Beihilfe.
enum Aufteilung: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Nach dem Satz der Person (etwa Beihilfe 70 %, Kasse 30 %).
    case geteilt
    /// Die Kasse hat ihren Teil direkt bezahlt; der Betrag dieser Rechnung
    /// geht ganz an die Beihilfe. Der Kassenteil gilt als erledigt.
    case nurBeihilfe
    /// Umgekehrt: nur die Kasse (etwa Wahlleistungen ohne Beihilfe).
    case nurKasse

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .geteilt: return "Nach Satz aufteilen"
        case .nurBeihilfe: return "Ganz an die Beihilfe"
        case .nurKasse: return "Ganz an die Krankenkasse"
        }
    }

    var symbol: String {
        switch self {
        case .geteilt: return "chart.pie"
        case .nurBeihilfe: return "building.columns"
        case .nurKasse: return "cross.case"
        }
    }
}

// MARK: - Versicherung

/// Zu welcher Versicherung ein Beleg gehört (Ansage des Nutzers, 1.0.10):
/// Krankenversicherung oder Pflegeversicherung. Beide werden getrennt
/// eingereicht — bei der Beihilfe als eigene Aufwendungen, bei der privaten
/// Versicherung an die Pflegepflichtversicherung statt an die
/// Krankenversicherung. Der Satz der Person gilt für beide.
enum Versicherung: String, Codable, CaseIterable, Identifiable, Sendable {
    case kranken
    case pflege

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .kranken: return "Krankenversicherung"
        case .pflege: return "Pflegeversicherung"
        }
    }

    /// Kurz, für Umschalter und Marken.
    var kurz: String {
        switch self {
        case .kranken: return "Krankheit"
        case .pflege: return "Pflege"
        }
    }

    /// Wie die „Kasse" dieser Versicherung heißt.
    var kasse: String {
        switch self {
        case .kranken: return "Krankenkasse"
        case .pflege: return "Pflegekasse"
        }
    }

    var symbol: String {
        switch self {
        case .kranken: return "cross.case"
        case .pflege: return "heart.circle"
        }
    }
}

// MARK: - Seitenart und Blatt

/// Was auf EINER gescannten Seite steht (Ansage des Nutzers, 12/2026: „ich
/// scanne die Verordnung mit — ein Posten kann Rechnung, Verordnung, Rezept
/// enthalten"). Jede Seite hat ihr eigenes Papierformat.
enum Seitenart: String, Codable, CaseIterable, Identifiable, Sendable {
    case rechnung, rezept, verordnung, quittung, befund, sonstiges

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .rechnung: return "Rechnung"
        case .rezept: return "Rezept"
        case .verordnung: return "Verordnung"
        case .quittung: return "Quittung/Bon"
        case .befund: return "Befund/Arztbrief"
        case .sonstiges: return "Sonstiges"
        }
    }

    var symbol: String {
        switch self {
        case .rechnung: return "doc.text"
        case .rezept: return "cross.case"
        case .verordnung: return "list.clipboard"
        case .quittung: return "receipt"
        case .befund: return "stethoscope"
        case .sonstiges: return "doc"
        }
    }

    /// Wird diese Seite nach Betrag, Datum, IBAN gelesen? Eine mitgescannte
    /// Verordnung oder ein Rezept darf das Rechnungsdatum nicht stellen und
    /// eine Arztrechnung nicht zum Apothekenbeleg machen.
    var zaehltFuerLeser: Bool { self == .rechnung || self == .quittung }

    private static func hat(_ t: String, _ worte: [String]) -> Bool { worte.contains { t.contains($0) } }

    /// Art einer Seite aus ihrem Text und ihrer Form. Eine Seite ohne
    /// eigene Merkmale setzt die vorige fort (Seite 2 einer Rechnung).
    static func erkennen(text: String, breite: Double, hoehe: Double,
                         vorherige: Seitenart?, belegart: Belegart) -> Seitenart {
        let t = text.lowercased()
        let verhaeltnis = hoehe / max(breite, 1)
        if hat(t, ["rechnungsnummer", "rechnungs-nr", "rechnung nr", "rechnungsbetrag", "rechnungsdatum",
                   "rechnungssumme", "liquidation", "zahlbar", "iban", "gesamtbetrag", "endbetrag", "goä",
                   "goz", "gebührenordnung", "zu zahlender betrag", "steigerungssatz", "zwischensumme", "übertrag"]) {
            return .rechnung
        }
        if Papierformat.rezeptMarke(text) { return .rezept }
        if hat(t, ["verordnung", "überweisungsschein", "überweisung an", "einweisung", "muster 13",
                   "krankenbeförderung", "transportschein"]) {
            return .verordnung
        }
        if hat(t, ["quittung", "kassenbon", "bar erhalten", "dankend erhalten", "ec-cash", "kartenzahlung",
                   "bon-nr", "summe eur"]) {
            return .quittung
        }
        if hat(t, ["arztbrief", "befundbericht", "entlassungsbericht", "entlassbrief", "liebe kollegin",
                   "lieber kollege", "sehr geehrte frau kollegin", "sehr geehrter herr kollege", "laborbefund"]) {
            return .befund
        }
        if verhaeltnis > 1.8 { return .quittung }
        if verhaeltnis < 0.85 { return .rezept }
        return vorherige ?? (belegart == .apotheke ? .quittung : .rechnung)
    }
}

extension Papierformat {
    /// Format, das zu einer Seitenart passt. Lang und schmal ist immer ein Bon.
    /// Kassenvordrucke (Überweisung, Einweisung, Heilmittel) sind meist A5;
    /// stimmt es nicht, stellt man es an der Seite um.
    static func vorschlag(fuer art: Seitenart, breite: Double, hoehe: Double) -> Papierformat {
        if hoehe / max(breite, 1) > 1.8 { return .bon }
        switch art {
        case .rezept: return .rezept
        case .verordnung, .quittung: return .a5
        case .rechnung, .befund, .sonstiges: return .a4
        }
    }
}

/// Angaben zu einer Seite: was sie ist und wie groß.
struct Blatt: Codable, Hashable, Sendable {
    var art: Seitenart
    /// `nil` = die Seite bleibt, wie sie ist (eingelesenes PDF mit passender Größe).
    var format: Papierformat?
    /// Nur bei `.eigen`.
    var breiteMM: Int?

    init(art: Seitenart, format: Papierformat?, breiteMM: Int? = nil) {
        self.art = art
        self.format = format
        self.breiteMM = breiteMM
    }

    enum CodingKeys: String, CodingKey { case art, format, breiteMM }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        art = c.wert(.art, Seitenart.sonstiges)
        format = c.wahlweise(.format)
        breiteMM = (c.wahlweise(.breiteMM) as Int?).map { max(30, min(300, $0)) }
    }

    /// Seitengröße in mm für eine Seite dieser Form; `nil` = unverändert.
    func seite(breite: Double, hoehe: Double) -> (breite: Double, hoehe: Double)? {
        format?.seite(breite: breite, hoehe: hoehe, eigeneBreiteMM: breiteMM)
    }

    /// Alle Seiten eines Belegs erkennen. `texte` und `formen` je Seite
    /// (Breite, Höhe in beliebiger Einheit).
    static func erkennen(texte: [String], formen: [(breite: Double, hoehe: Double)],
                         belegart: Belegart) -> [Blatt] {
        var ergebnis: [Blatt] = []
        for (i, form) in formen.enumerated() {
            let text = i < texte.count ? texte[i] : ""
            let art = Seitenart.erkennen(text: text, breite: form.breite, hoehe: form.hoehe,
                                         vorherige: ergebnis.last?.art, belegart: belegart)
            ergebnis.append(Blatt(art: art, format: Papierformat.vorschlag(fuer: art, breite: form.breite, hoehe: form.hoehe)))
        }
        return ergebnis
    }

    /// Text, der für Betrag, Datum und IBAN gelesen wird: nur die Seiten,
    /// die Rechnung oder Quittung sind — gibt es keine, alle.
    static func lesetext(texte: [String], blaetter: [Blatt]) -> String {
        let auswahl = texte.enumerated().filter { i, _ in i < blaetter.count && blaetter[i].art.zaehltFuerLeser }
        let teile = auswahl.isEmpty ? texte : auswahl.map(\.element)
        return teile.joined(separator: "\n\n")
    }
}
