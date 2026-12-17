import Foundation

// MARK: - Person

/// Eine versicherte Person mit ihrem eigenen Beihilfesatz.
///
/// Die Beihilfe trägt `beihilfeProzent`, die private Krankenversicherung
/// den Rest. Im Grundzustand 50:50; je nach Personenkreis 70:30 (Ehegatte,
/// Versorgungsempfänger) oder 80:20 (Kinder). Ein Satz von 0 heißt: Diese
/// Person ist nicht beihilfeberechtigt, die Beihilfe-Schritte entfallen.
struct Person: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var name: String
    var beihilfeProzent: Int
    var farbe: Int
    var kasse: String
    var beihilfestelle: String
    var geaendert: Date

    init(id: UUID = UUID(), name: String, beihilfeProzent: Int = 50, farbe: Int = 0,
         kasse: String = "", beihilfestelle: String = "") {
        self.id = id
        self.name = name
        self.beihilfeProzent = beihilfeProzent
        self.farbe = farbe
        self.kasse = kasse
        self.beihilfestelle = beihilfestelle
        self.geaendert = Date()
    }

    var kasseProzent: Int { 100 - beihilfeProzent }
    var hatBeihilfe: Bool { beihilfeProzent > 0 }
    var hatKasse: Bool { beihilfeProzent < 100 }

    var initialen: String {
        let teile = name.split(separator: " ").prefix(2)
        let s = teile.compactMap { $0.first.map(String.init) }.joined()
        return s.isEmpty ? "?" : s.uppercased()
    }

    var vorname: String { name.split(separator: " ").first.map(String.init) ?? name }

    /// „Beihilfe 70 % · Kasse 30 %"
    var aufteilung: String {
        if !hatBeihilfe { return "Kasse 100 %" }
        if !hatKasse { return "Beihilfe 100 %" }
        return "Beihilfe \(beihilfeProzent) % · Kasse \(kasseProzent) %"
    }

    enum CodingKeys: String, CodingKey {
        case id, name, beihilfeProzent, farbe, kasse, beihilfestelle, geaendert
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = c.wert(.name, "")
        beihilfeProzent = c.wert(.beihilfeProzent, 50)
        farbe = c.wert(.farbe, 0)
        kasse = c.wert(.kasse, "")
        beihilfestelle = c.wert(.beihilfestelle, "")
        geaendert = c.wert(.geaendert, Date.distantPast)
    }
}

// MARK: - Rechnung

struct Rechnung: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var personID: UUID?

    // Was auf der Rechnung steht
    var aussteller: String
    var abrechnungsstelle: String
    var leistung: String
    var behandlung: String
    var rechnungsnummer: String
    var rechnungsdatum: Kalendertag?
    var betragCent: Int?
    var faelligAm: Kalendertag?
    /// Das Zahlungsziel stand nicht auf der Rechnung, sondern wurde
    /// angenommen (Rechnungsdatum + 30 Tage). Das steht dann dabei.
    var faelligAngenommen: Bool

    // Zahlungsdaten
    var empfaenger: String
    var iban: String
    var bic: String
    var verwendungszweck: String

    // Fortschritt — ein Schritt gilt als erledigt, sobald ein Zeitpunkt da ist.
    var bezahltAm: Date?
    var kasseEingereichtAm: Date?
    var beihilfeEingereichtAm: Date?
    var kasseErstattetAm: Date?
    var beihilfeErstattetAm: Date?
    var kasseErstattetCent: Int?
    var beihilfeErstattetCent: Int?

    /// `nil` = automatisch (archiviert, wenn alles erledigt ist);
    /// `true`/`false` = von Hand ins Archiv gelegt bzw. herausgeholt.
    var archivVonHand: Bool?

    var notiz: String
    var seiten: Int
    var texterkennung: String
    var erfasstAm: Date
    var geaendert: Date
    /// Wo die gut benannte Kopie im Ordner liegt (relativ), damit sie beim
    /// Umbenennen gefunden und ersetzt wird.
    var ordnerpfad: String?

    init(id: UUID = UUID(), personID: UUID? = nil) {
        self.id = id
        self.personID = personID
        aussteller = ""
        abrechnungsstelle = ""
        leistung = ""
        behandlung = ""
        rechnungsnummer = ""
        rechnungsdatum = nil
        betragCent = nil
        faelligAm = nil
        faelligAngenommen = false
        empfaenger = ""
        iban = ""
        bic = ""
        verwendungszweck = ""
        notiz = ""
        seiten = 0
        texterkennung = ""
        erfasstAm = Date()
        geaendert = Date()
    }

    enum CodingKeys: String, CodingKey {
        case id, personID, aussteller, abrechnungsstelle, leistung, behandlung, rechnungsnummer
        case rechnungsdatum, betragCent, faelligAm, faelligAngenommen
        case empfaenger, iban, bic, verwendungszweck
        case bezahltAm, kasseEingereichtAm, beihilfeEingereichtAm, kasseErstattetAm, beihilfeErstattetAm
        case kasseErstattetCent, beihilfeErstattetCent, archivVonHand
        case notiz, seiten, texterkennung, erfasstAm, geaendert, ordnerpfad
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        personID = c.wahlweise(.personID)
        aussteller = c.wert(.aussteller, "")
        abrechnungsstelle = c.wert(.abrechnungsstelle, "")
        leistung = c.wert(.leistung, "")
        behandlung = c.wert(.behandlung, "")
        rechnungsnummer = c.wert(.rechnungsnummer, "")
        rechnungsdatum = c.wahlweise(.rechnungsdatum)
        betragCent = c.wahlweise(.betragCent)
        faelligAm = c.wahlweise(.faelligAm)
        faelligAngenommen = c.wert(.faelligAngenommen, false)
        empfaenger = c.wert(.empfaenger, "")
        iban = c.wert(.iban, "")
        bic = c.wert(.bic, "")
        verwendungszweck = c.wert(.verwendungszweck, "")
        bezahltAm = c.wahlweise(.bezahltAm)
        kasseEingereichtAm = c.wahlweise(.kasseEingereichtAm)
        beihilfeEingereichtAm = c.wahlweise(.beihilfeEingereichtAm)
        kasseErstattetAm = c.wahlweise(.kasseErstattetAm)
        beihilfeErstattetAm = c.wahlweise(.beihilfeErstattetAm)
        kasseErstattetCent = c.wahlweise(.kasseErstattetCent)
        beihilfeErstattetCent = c.wahlweise(.beihilfeErstattetCent)
        archivVonHand = c.wahlweise(.archivVonHand)
        notiz = c.wert(.notiz, "")
        seiten = c.wert(.seiten, 0)
        texterkennung = c.wert(.texterkennung, "")
        erfasstAm = c.wert(.erfasstAm, Date())
        geaendert = c.wert(.geaendert, Date.distantPast)
        ordnerpfad = c.wahlweise(.ordnerpfad)
    }
}

// MARK: - Rechnen

extension Rechnung {
    var titel: String {
        let a = aussteller.trimmingCharacters(in: .whitespaces)
        if !a.isEmpty { return a }
        let b = abrechnungsstelle.trimmingCharacters(in: .whitespaces)
        return b.isEmpty ? "Rechnung" : b
    }

    var bezahlt: Bool { bezahltAm != nil }

    func erwartetBeihilfe(_ p: Person?) -> Int? {
        guard let betragCent else { return nil }
        return Geld.anteil(betragCent, prozent: p?.beihilfeProzent ?? 50)
    }

    func erwartetKasse(_ p: Person?) -> Int? {
        guard let betragCent, let b = erwartetBeihilfe(p) else { return nil }
        return betragCent - b
    }

    /// Erstattung für diesen Teil vollständig? Entfällt er (0 %), zählt er
    /// als erledigt.
    func kasseFertig(_ p: Person?) -> Bool { !(p?.hatKasse ?? true) || kasseErstattetAm != nil }
    func beihilfeFertig(_ p: Person?) -> Bool { !(p?.hatBeihilfe ?? true) || beihilfeErstattetAm != nil }

    func vollstaendig(_ p: Person?) -> Bool { bezahlt && kasseFertig(p) && beihilfeFertig(p) }

    func imArchiv(_ p: Person?) -> Bool { archivVonHand ?? vollstaendig(p) }

    /// Summe der eingetragenen Erstattungen.
    var erstattetCent: Int { (kasseErstattetCent ?? 0) + (beihilfeErstattetCent ?? 0) }

    /// Was nach den eingetragenen Erstattungen selbst getragen wird — nur
    /// sinnvoll, wenn beide Teile erstattet sind.
    func eigenanteil(_ p: Person?) -> Int? {
        guard let betragCent, kasseFertig(p), beihilfeFertig(p) else { return nil }
        return betragCent - erstattetCent
    }

    /// Wie viel Erstattung noch aussteht (erwartet, nicht eingetragen).
    func ausstehendeErstattung(_ p: Person?) -> Int {
        var summe = 0
        if !kasseFertig(p) { summe += erwartetKasse(p) ?? 0 }
        if !beihilfeFertig(p) { summe += erwartetBeihilfe(p) ?? 0 }
        return summe
    }

    /// Tage bis zur Fälligkeit; `nil`, wenn bezahlt oder ohne Ziel.
    func tageBisFaellig(heute: Kalendertag = .heute) -> Int? {
        guard !bezahlt, let faelligAm else { return nil }
        return heute.tage(bis: faelligAm)
    }

    enum Dringlichkeit: Int, Comparable {
        case ueberfaellig, heute, bald, offen, ohneZiel, bezahlt
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    func dringlichkeit(vorlauf: Int = 7, heute: Kalendertag = .heute) -> Dringlichkeit {
        if bezahlt { return .bezahlt }
        guard let t = tageBisFaellig(heute: heute) else { return .ohneZiel }
        if t < 0 { return .ueberfaellig }
        if t == 0 { return .heute }
        if t <= vorlauf { return .bald }
        return .offen
    }

    /// „in 3 Tagen", „heute fällig", „seit 2 Tagen überfällig"
    func faelligText(heute: Kalendertag = .heute) -> String? {
        if let bezahltAm {
            return "bezahlt am " + Kalendertag(bezahltAm).text
        }
        guard let t = tageBisFaellig(heute: heute) else { return nil }
        switch t {
        case ..<(-1): return "seit \(-t) Tagen überfällig"
        case -1: return "seit gestern überfällig"
        case 0: return "heute fällig"
        case 1: return "morgen fällig"
        default: return "fällig in \(t) Tagen"
        }
    }

    /// Wie viele der Schritte erledigt sind — für den Fortschrittsring.
    func fortschritt(_ p: Person?) -> (erledigt: Int, gesamt: Int) {
        var gesamt = 1
        var erledigt = bezahlt ? 1 : 0
        if p?.hatKasse ?? true {
            gesamt += 2
            if kasseEingereichtAm != nil || kasseErstattetAm != nil { erledigt += 1 }
            if kasseErstattetAm != nil { erledigt += 1 }
        }
        if p?.hatBeihilfe ?? true {
            gesamt += 2
            if beihilfeEingereichtAm != nil || beihilfeErstattetAm != nil { erledigt += 1 }
            if beihilfeErstattetAm != nil { erledigt += 1 }
        }
        return (erledigt, gesamt)
    }

    /// Text, in dem die Suche sucht.
    var suchtext: String {
        [aussteller, abrechnungsstelle, leistung, behandlung, rechnungsnummer, notiz,
         rechnungsdatum?.text ?? "", betragCent.map { Geld.text($0) } ?? ""]
            .joined(separator: " ")
    }
}

// MARK: - Sortierung

enum Sortierung: String, CaseIterable, Identifiable, Codable {
    case dringlichkeit, rechnungsdatum, name, betrag, erfasst
    var id: String { rawValue }

    var titel: String {
        switch self {
        case .dringlichkeit: return "Dringlichkeit"
        case .rechnungsdatum: return "Rechnungsdatum"
        case .name: return "Name"
        case .betrag: return "Betrag"
        case .erfasst: return "Zuletzt erfasst"
        }
    }

    var symbol: String {
        switch self {
        case .dringlichkeit: return "exclamationmark.circle"
        case .rechnungsdatum: return "calendar"
        case .name: return "textformat"
        case .betrag: return "eurosign.circle"
        case .erfasst: return "clock.arrow.circlepath"
        }
    }

    func sortiere(_ liste: [Rechnung], absteigend: Bool) -> [Rechnung] {
        let sortiert: [Rechnung]
        switch self {
        case .dringlichkeit:
            // Unbezahlte nach Zahlungsziel (das nächste zuerst), dann solche
            // ohne Ziel, zuletzt die bezahlten — jüngste zuerst.
            sortiert = liste.sorted { a, b in
                switch (a.bezahlt, b.bezahlt) {
                case (false, true): return true
                case (true, false): return false
                case (true, true):
                    return (a.bezahltAm ?? .distantPast) > (b.bezahltAm ?? .distantPast)
                case (false, false):
                    switch (a.faelligAm, b.faelligAm) {
                    case let (x?, y?): return x == y ? a.erfasstAm > b.erfasstAm : x < y
                    case (.some, nil): return true
                    case (nil, .some): return false
                    case (nil, nil): return a.erfasstAm > b.erfasstAm
                    }
                }
            }
        case .rechnungsdatum:
            sortiert = liste.sorted { ($0.rechnungsdatum ?? Kalendertag($0.erfasstAm)) > ($1.rechnungsdatum ?? Kalendertag($1.erfasstAm)) }
        case .name:
            sortiert = liste.sorted { $0.titel.localizedStandardCompare($1.titel) == .orderedAscending }
        case .betrag:
            sortiert = liste.sorted { ($0.betragCent ?? 0) > ($1.betragCent ?? 0) }
        case .erfasst:
            sortiert = liste.sorted { $0.erfasstAm > $1.erfasstAm }
        }
        return absteigend ? sortiert.reversed() : sortiert
    }
}
