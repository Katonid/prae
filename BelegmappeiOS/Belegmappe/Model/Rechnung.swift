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
    /// Wie viele Ausdrucke je Rechnung gebraucht werden (Ansage des Nutzers,
    /// 12/2026): 0 = alles per App, keine Ausdrucke; 1 = das erhaltene
    /// Exemplar geht an die Kasse, eine Kopie an die Beihilfe; 2 = zwei
    /// Ausdrucke von jeder Rechnung.
    var kopien: Int
    /// Wie viele Ausfertigungen je Beleg diese Person braucht (1.0.15,
    /// Ansage des Nutzers: „eine Vorgabe je Person"). `nil` = der Standard
    /// des Geräts (`Einstellungen.ausfertigungen`, Sammeldruck).
    var ausfertigungen: Int?
    var geaendert: Date

    init(id: UUID = UUID(), name: String, beihilfeProzent: Int = 50, farbe: Int = 0,
         kasse: String = "", beihilfestelle: String = "", kopien: Int = 0,
         ausfertigungen: Int? = nil) {
        self.id = id
        self.name = name
        self.beihilfeProzent = beihilfeProzent
        self.farbe = farbe
        self.kasse = kasse
        self.beihilfestelle = beihilfestelle
        self.kopien = kopien
        self.ausfertigungen = ausfertigungen.map { max(1, min(9, $0)) }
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
        case id, name, beihilfeProzent, farbe, kasse, beihilfestelle, kopien, ausfertigungen, geaendert
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = c.wert(.name, "")
        beihilfeProzent = c.wert(.beihilfeProzent, 50)
        farbe = c.wert(.farbe, 0)
        kasse = c.wert(.kasse, "")
        beihilfestelle = c.wert(.beihilfestelle, "")
        kopien = max(0, min(2, c.wert(.kopien, 0)))
        let eigene: Int? = c.wahlweise(.ausfertigungen)
        ausfertigungen = eigene.map { max(1, min(9, $0)) }
        geaendert = c.wert(.geaendert, Date.distantPast)
    }

    /// Benötigte Ausfertigungen je Beleg: eigene Vorgabe, sonst `standard`.
    func benoetigt(standard: Int) -> Int { ausfertigungen ?? standard }

    /// „2 Ausfertigungen" bzw. „Standard (2)"
    func ausfertigungenText(standard: Int) -> String {
        guard let n = ausfertigungen else { return "Standard (\(standard))" }
        return n == 1 ? "1 Ausfertigung" : "\(n) Ausfertigungen"
    }

    /// „1 Ausdruck je Rechnung"
    var kopienText: String {
        switch kopien {
        case 0: return "keine Ausdrucke"
        case 1: return "1 Ausdruck je Rechnung"
        default: return "\(kopien) Ausdrucke je Rechnung"
        }
    }
}

// MARK: - Mahnung

/// Eine Zahlungserinnerung oder Mahnung zu einer Rechnung.
///
/// Der Nutzer überweist auch nach einer Mahnung nur den Rechnungsbetrag,
/// ohne Mahngebühr (seine Entscheidung, 12/2026). Die Mahnung wird
/// festgehalten, damit sichtbar bleibt, wie dringend es inzwischen ist:
/// Ihre Frist ersetzt das alte Zahlungsziel, ihre Stufe steht an der Karte.
struct Mahnung: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var datum: Kalendertag
    /// 0 = Zahlungserinnerung, 1 = 1. Mahnung, 2 = 2. Mahnung,
    /// 3 = letzte Mahnung (Inkasso oder Mahnbescheid angedroht).
    var stufe: Int
    var gebuehrCent: Int?
    /// Was die Mahnung insgesamt fordert (mit Gebühr) — nur zur Ansicht.
    var forderungCent: Int?
    var frist: Kalendertag?
    var fristAngenommen: Bool
    var hatScan: Bool
    var ordnerpfad: String?
    var notiz: String

    init(id: UUID = UUID(), datum: Kalendertag, stufe: Int, gebuehrCent: Int? = nil, forderungCent: Int? = nil,
         frist: Kalendertag? = nil, hatScan: Bool = false, notiz: String = "") {
        self.id = id
        self.datum = datum
        self.stufe = max(0, min(3, stufe))
        self.gebuehrCent = gebuehrCent
        self.forderungCent = forderungCent
        // Ohne Frist auf der Mahnung: eine Woche — lieber zu früh als zu spät.
        self.frist = frist ?? datum.plus(tage: 7)
        self.fristAngenommen = frist == nil
        self.hatScan = hatScan
        self.ordnerpfad = nil
        self.notiz = notiz
    }

    var titel: String { Mahnung.titel(stufe) }

    static func titel(_ stufe: Int) -> String {
        switch stufe {
        case ...0: return "Zahlungserinnerung"
        case 3...: return "Letzte Mahnung"
        default: return "\(stufe). Mahnung"
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, datum, stufe, gebuehrCent, forderungCent, frist, fristAngenommen, hatScan, ordnerpfad, notiz
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        datum = c.wert(.datum, Kalendertag.heute)
        stufe = c.wert(.stufe, 1)
        gebuehrCent = c.wahlweise(.gebuehrCent)
        forderungCent = c.wahlweise(.forderungCent)
        frist = c.wahlweise(.frist)
        fristAngenommen = c.wert(.fristAngenommen, false)
        hatScan = c.wert(.hatScan, false)
        ordnerpfad = c.wahlweise(.ordnerpfad)
        notiz = c.wert(.notiz, "")
    }
}

// MARK: - Rechnung

struct Rechnung: Identifiable, Hashable, Codable, Sendable {
    var id: UUID
    var personID: UUID?
    var art: Belegart

    // Was auf der Rechnung steht
    /// Arzt oder Praxis — bei einem Apothekenbeleg die Apotheke.
    var aussteller: String
    /// Nur beim Apothekenbeleg: wer das Rezept ausgestellt hat.
    var verordnetVon: String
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

    var mahnungen: [Mahnung]
    /// Wie viele Ausdrucke DIESE Rechnung braucht (Ansage des Nutzers,
    /// 12/2026: „bei jeder Rechnung einstellen"). `nil` = wie bei der
    /// Person eingestellt — manche Verrechnungsstellen legen schon eine
    /// Kopie bei, dann reicht hier eine weniger.
    var kopien: Int?
    /// Wie viele Exemplare dieses Belegs auf PAPIER schon da sind, ohne die
    /// Ausdrucke der App (Ansage des Nutzers, 12/2026: „beim Erfassen
    /// einstellen, ob es ein Duplikat gibt"): 0 = nur digital (PDF aus der
    /// E-Mail), 1 = Original, 2 = Original + Duplikat. `nil` = nicht
    /// angegeben (vor 1.0.7) — gilt als ein Original.
    var papier: Int?
    /// Wie viele Ausdrucke die App von diesem Beleg schon gemacht hat.
    var gedruckt: Int = 0
    /// Wann die Ausdrucke für die Einreichung gedruckt wurden — damit
    /// „Kopien drucken" in der Übersicht nur noch Fehlendes druckt.
    var gedrucktAm: Date?
    /// Wie groß der Beleg in Wirklichkeit ist; das PDF hat genau diese
    /// Größe, und so wird er gedruckt. `nil` = wie die Datei ist (ältere
    /// Rechnungen, eingelesene PDFs).
    var format: Papierformat?
    /// Je gescannter Seite: Art (Rechnung, Verordnung, Rezept …) und Format.
    /// Leer bei Rechnungen vor 1.0.6 — dann gilt `format` für alle Seiten.
    var blaetter: [Blatt] = []
    /// Wer die Rechnung trägt; Vorgabe: nach dem Satz der Person.
    var aufteilung: Aufteilung = .geteilt
    /// Kranken- oder Pflegeversicherung (1.0.10). Ältere Rechnungen:
    /// Krankenversicherung.
    var versicherung: Versicherung = .kranken
    /// Nur bei `format == .eigen`: Breite in mm.
    var formatBreiteMM: Int?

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
        art = .arztrechnung
        aussteller = ""
        verordnetVon = ""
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
        mahnungen = []
        notiz = ""
        seiten = 0
        texterkennung = ""
        erfasstAm = Date()
        geaendert = Date()
    }

    enum CodingKeys: String, CodingKey {
        case id, personID, art, aussteller, verordnetVon, abrechnungsstelle, leistung, behandlung, rechnungsnummer
        case rechnungsdatum, betragCent, faelligAm, faelligAngenommen
        case empfaenger, iban, bic, verwendungszweck
        case bezahltAm, kasseEingereichtAm, beihilfeEingereichtAm, kasseErstattetAm, beihilfeErstattetAm
        case kasseErstattetCent, beihilfeErstattetCent, mahnungen, kopien, papier, gedruckt, gedrucktAm, format, formatBreiteMM, blaetter, aufteilung, versicherung, archivVonHand
        case notiz, seiten, texterkennung, erfasstAm, geaendert, ordnerpfad
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        personID = c.wahlweise(.personID)
        art = c.wert(.art, Belegart.arztrechnung)
        aussteller = c.wert(.aussteller, "")
        verordnetVon = c.wert(.verordnetVon, "")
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
        mahnungen = c.wert(.mahnungen, [Mahnung]())
        kopien = (c.wahlweise(.kopien) as Int?).map { max(0, min(9, $0)) }
        gedrucktAm = c.wahlweise(.gedrucktAm)
        papier = (c.wahlweise(.papier) as Int?).map { max(0, min(9, $0)) }
        if let g = c.wahlweise(.gedruckt) as Int? {
            gedruckt = max(0, min(99, g))
        } else {
            // Vor 1.0.7: „gedruckt am" ohne Zahl — die damals verlangte
            // Zahl (mindestens einer) gilt als gedruckt.
            gedruckt = gedrucktAm != nil ? max(1, kopien ?? 1) : 0
        }
        format = c.wahlweise(.format)
        aufteilung = c.wert(.aufteilung, Aufteilung.geteilt)
        versicherung = c.wert(.versicherung, Versicherung.kranken)
        blaetter = c.wert(.blaetter, [Blatt]())
        formatBreiteMM = (c.wahlweise(.formatBreiteMM) as Int?).map { max(30, min(300, $0)) }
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
        if !b.isEmpty { return b }
        return art == .apotheke ? "Apotheke" : "Rechnung"
    }

    var istApotheke: Bool { art == .apotheke }
    var istPflege: Bool { versicherung == .pflege }

    // MARK: Mahnungen

    /// Höchste Mahnstufe; `nil`, wenn nie gemahnt wurde.
    var mahnstufe: Int? { mahnungen.map(\.stufe).max() }

    var letzteMahnung: Mahnung? { mahnungen.max { $0.datum < $1.datum } }

    var mahngebuehrenCent: Int { mahnungen.reduce(0) { $0 + ($1.gebuehrCent ?? 0) } }

    /// Bis wann wirklich gezahlt werden muss: die Frist der jüngsten
    /// Mahnung, sonst das Zahlungsziel der Rechnung.
    var zahlenBis: Kalendertag? { letzteMahnung?.frist ?? faelligAm }

    // MARK: Phase und Stand (1.0.12, für die Übersicht)

    /// Was als Nächstes zu tun ist — die Übersicht gruppiert danach.
    enum Phase: Int, CaseIterable, Comparable, Sendable {
        case zahlen, einreichen, erstattung, erledigt

        var titel: String {
            switch self {
            case .zahlen: return "Zu bezahlen"
            case .einreichen: return "Einzureichen"
            case .erstattung: return "Warten auf Erstattung"
            case .erledigt: return "Erledigt"
            }
        }

        var symbol: String {
            switch self {
            case .zahlen: return "creditcard"
            case .einreichen: return "paperplane"
            case .erstattung: return "hourglass"
            case .erledigt: return "checkmark.seal"
            }
        }

        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    /// Zahlen geht vor: Auch wer schon eingereicht hat, muss erst bezahlen.
    func phase(_ p: Person?) -> Phase {
        if !bezahlt { return .zahlen }
        if !eingereicht(p) { return .einreichen }
        if !vollstaendig(p) { return .erstattung }
        return .erledigt
    }

    /// Wie weit ein Teil (Kasse oder Beihilfe) ist.
    enum Teilstand: Equatable, Sendable {
        case offen, eingereicht, erstattet, direkt, entfaellt
    }

    func kasseStand(_ p: Person?) -> Teilstand {
        if kasseDirekt(p) { return .direkt }
        if !hatKasse(p) { return .entfaellt }
        if kasseErstattetAm != nil { return .erstattet }
        return kasseEingereichtAm != nil ? .eingereicht : .offen
    }

    func beihilfeStand(_ p: Person?) -> Teilstand {
        if !hatBeihilfe(p) { return .entfaellt }
        if beihilfeErstattetAm != nil { return .erstattet }
        return beihilfeEingereichtAm != nil ? .eingereicht : .offen
    }

    /// Ist jeder Teil, den es gibt, eingereicht?
    func eingereicht(_ p: Person?) -> Bool {
        let kasse = !hatKasse(p) || kasseEingereichtAm != nil || kasseErstattetAm != nil
        let beihilfe = !hatBeihilfe(p) || beihilfeEingereichtAm != nil || beihilfeErstattetAm != nil
        return kasse && beihilfe
    }

    // MARK: Ausfertigungen

    /// Exemplare auf Papier, die nicht von der App kommen.
    var papierExemplare: Int { papier ?? 1 }

    /// Alles, was auf Papier da ist: eigene Exemplare + Ausdrucke der App.
    var vorhanden: Int { papierExemplare + gedruckt }

    /// Wie viele noch gedruckt werden müssen, wenn insgesamt `benoetigt`
    /// Ausfertigungen gebraucht werden: die Differenz, nie weniger als 0.
    func fehlend(bei benoetigt: Int) -> Int { max(0, benoetigt - vorhanden) }

    /// Fehlt noch etwas auf Papier? Nur, solange nicht eingereicht und
    /// nicht im Archiv.
    func brauchtAusdruck(_ p: Person?, benoetigt: Int) -> Bool {
        fehlend(bei: benoetigt) > 0 && !eingereicht(p) && !imArchiv(p)
    }

    /// „Nur digital", „Original", „Original + Duplikat", „3 Exemplare"
    static func papierText(_ n: Int) -> String {
        switch n {
        case 0: return "Nur digital"
        case 1: return "Original"
        case 2: return "Original + Duplikat"
        default: return "\(n) Exemplare"
        }
    }

    /// „Original + Duplikat · 1× gedruckt"
    var vorhandenText: String {
        let papierteil = Rechnung.papierText(papierExemplare)
        guard gedruckt > 0 else { return papierteil }
        return papierteil + " · \(gedruckt)× gedruckt"
    }

    var bezahlt: Bool { bezahltAm != nil }

    func erwartetBeihilfe(_ p: Person?) -> Int? {
        guard let betragCent else { return nil }
        return Geld.anteil(betragCent, prozent: beihilfeSatz(p))
    }

    func erwartetKasse(_ p: Person?) -> Int? {
        guard let betragCent, let b = erwartetBeihilfe(p) else { return nil }
        return betragCent - b
    }

    /// Erstattung für diesen Teil vollständig? Entfällt er (0 %), zählt er
    /// als erledigt.
    func kasseFertig(_ p: Person?) -> Bool { !hatKasse(p) || kasseErstattetAm != nil }
    func beihilfeFertig(_ p: Person?) -> Bool { !hatBeihilfe(p) || beihilfeErstattetAm != nil }

    // MARK: Seiten

    /// Angaben zu Seite `i` (ab 0): die eigenen, sonst aus der früheren
    /// Angabe für die ganze Rechnung.
    func blatt(_ i: Int) -> Blatt {
        if blaetter.indices.contains(i) { return blaetter[i] }
        let art: Seitenart = blaetter.last?.art ?? (istApotheke ? .quittung : .rechnung)
        return Blatt(art: art, format: format, breiteMM: formatBreiteMM)
    }

    /// „Rechnung + Verordnung" — für die Anzeige, jede Art einmal.
    var seitenartenText: String? {
        var arten: [Seitenart] = []
        for b in blaetter where !arten.contains(b.art) { arten.append(b.art) }
        guard arten.count > 1 else { return nil }
        return arten.map(\.titel).joined(separator: " + ")
    }

    // MARK: Aufteilung

    /// Satz der Beihilfe für DIESE Rechnung: der der Person, außer die
    /// Rechnung geht ganz an einen Teil.
    func beihilfeSatz(_ p: Person?) -> Int {
        switch aufteilung {
        case .geteilt: return p?.beihilfeProzent ?? 50
        case .nurBeihilfe: return 100
        case .nurKasse: return 0
        }
    }

    func kasseSatz(_ p: Person?) -> Int { 100 - beihilfeSatz(p) }

    /// Gibt es für diese Rechnung einen Kassen- bzw. Beihilfeteil?
    func hatKasse(_ p: Person?) -> Bool { beihilfeSatz(p) < 100 }
    func hatBeihilfe(_ p: Person?) -> Bool { beihilfeSatz(p) > 0 }

    /// Die Kasse hat direkt abgerechnet (Krankenhaus) — ihr Teil ist erledigt,
    /// obwohl die Person sonst einen Kassenteil hat. Für die Anzeige.
    func kasseDirekt(_ p: Person?) -> Bool { aufteilung == .nurBeihilfe && (p?.hatKasse ?? true) }
    func beihilfeEntfaellt(_ p: Person?) -> Bool { aufteilung == .nurKasse && (p?.hatBeihilfe ?? true) }

    /// „Beihilfe 70 % · Kasse 30 %", „Beihilfe 100 % · Kasse direkt"
    func aufteilungText(_ p: Person?) -> String {
        switch aufteilung {
        case .geteilt: return p?.aufteilung ?? "50 : 50"
        case .nurBeihilfe: return "Beihilfe 100 % · Kasse direkt"
        case .nurKasse: return "Kasse 100 %"
        }
    }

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
        guard !bezahlt, let ziel = zahlenBis else { return nil }
        return heute.tage(bis: ziel)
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
        // Schon gemahnt: nie mehr „in Ruhe offen".
        return mahnstufe != nil ? .bald : .offen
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
        if hatKasse(p) {
            gesamt += 2
            if kasseEingereichtAm != nil || kasseErstattetAm != nil { erledigt += 1 }
            if kasseErstattetAm != nil { erledigt += 1 }
        }
        if hatBeihilfe(p) {
            gesamt += 2
            if beihilfeEingereichtAm != nil || beihilfeErstattetAm != nil { erledigt += 1 }
            if beihilfeErstattetAm != nil { erledigt += 1 }
        }
        return (erledigt, gesamt)
    }

    /// Text, in dem die Suche sucht.
    var suchtext: String {
        [aussteller, verordnetVon, abrechnungsstelle, leistung, behandlung, rechnungsnummer, notiz,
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
                    switch (a.zahlenBis, b.zahlenBis) {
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
