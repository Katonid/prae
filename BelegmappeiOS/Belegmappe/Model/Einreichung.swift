import Foundation

// MARK: - Druckaufträge (Sicherheitsnetz)

/// Ein an den Drucker geschickter Auftrag — gemerkt, damit er sich
/// zurücknehmen lässt (Ansage des Nutzers, 1.0.9: „wenn der Druck
/// fehlgeschlagen wäre, müsste ich mühsam zusammensuchen, was noch
/// gedruckt werden muss"). iOS meldet nur, dass der Auftrag ABGESCHICKT
/// ist, nicht, dass Papier herauskam (Stau, leerer Toner). Zurücknehmen
/// zieht die Ausdrucke wieder ab; die Belege stehen dann wieder in der
/// Druckliste.
struct Druckauftrag: Codable, Identifiable, Hashable, Sendable {
    struct Posten: Codable, Hashable, Sendable {
        var rechnungID: UUID
        var titel: String
        var exemplare: Int
    }

    var id = UUID()
    var datum: Date
    var name: String
    var posten: [Posten]
    var zurueckgenommen = false

    var exemplare: Int { posten.reduce(0) { $0 + $1.exemplare } }

    /// Zieht die Ausdrucke dieses Auftrags von der Rechnung ab. Bleibt
    /// nichts gedruckt, verschwindet auch „gedruckt am".
    func zuruecknehmen(an r: inout Rechnung) {
        let n = posten.filter { $0.rechnungID == r.id }.reduce(0) { $0 + $1.exemplare }
        guard n > 0 else { return }
        r.gedruckt = max(0, r.gedruckt - n)
        if r.gedruckt == 0 { r.gedrucktAm = nil }
    }

    /// Die jüngsten zuerst, höchstens `anzahl`, nichts älter als 60 Tage.
    static func aufraeumen(_ liste: [Druckauftrag], jetzt: Date = Date(), anzahl: Int = 20) -> [Druckauftrag] {
        let grenze = jetzt.addingTimeInterval(-60 * 24 * 3600)
        return Array(liste.filter { $0.datum >= grenze }.sorted { $0.datum > $1.datum }.prefix(anzahl))
    }
}

// MARK: - Einreichen (Zahlen für den Antrag)

/// Wo eingereicht wird.
enum Einreichziel: String, CaseIterable, Identifiable, Sendable {
    case beihilfe, kasse

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .beihilfe: return "Beihilfe"
        case .kasse: return "Krankenkasse"
        }
    }

    var eingereicht: WritableKeyPath<Rechnung, Date?> {
        switch self {
        case .beihilfe: return \.beihilfeEingereichtAm
        case .kasse: return \.kasseEingereichtAm
        }
    }

    var erstattetBetrag: WritableKeyPath<Rechnung, Int?> {
        switch self {
        case .beihilfe: return \.beihilfeErstattetCent
        case .kasse: return \.kasseErstattetCent
        }
    }

    var erstattet: WritableKeyPath<Rechnung, Date?> {
        switch self {
        case .beihilfe: return \.beihilfeErstattetAm
        case .kasse: return \.kasseErstattetAm
        }
    }
}

/// Anzahl und Summe — was der Antrag der Beihilfe (oder der Kasse) wissen
/// will (Ansage des Nutzers, 1.0.9: „wie viele Belege und wie hoch die
/// Gesamtsumme der Aufwendungen").
struct Einreichsumme: Equatable, Sendable {
    var anzahl = 0
    /// Summe der Rechnungsbeträge in Cent.
    var summeCent = 0
    /// Belege ohne Betrag — zählen mit, fehlen aber in der Summe.
    var ohneBetrag = 0
}

enum Einreichung {
    /// Noch nicht bei `ziel` eingereicht, hat dort einen Teil, nicht im Archiv.
    /// Mit `versicherung` nur Belege dieser Versicherung (1.0.10: Kranken-
    /// und Pflegekosten werden getrennt eingereicht).
    static func offen(_ rechnungen: [Rechnung], ziel: Einreichziel, versicherung: Versicherung? = nil,
                      person: (UUID?) -> Person?) -> [Rechnung] {
        rechnungen.filter { r in
            if let versicherung, r.versicherung != versicherung { return false }
            let p = person(r.personID)
            let hatTeil = ziel == .beihilfe ? r.hatBeihilfe(p) : r.hatKasse(p)
            return hatTeil && r[keyPath: ziel.eingereicht] == nil && r[keyPath: ziel.erstattet] == nil && !r.imArchiv(p)
        }
        .sorted { ($0.rechnungsdatum ?? Kalendertag($0.erfasstAm)) < ($1.rechnungsdatum ?? Kalendertag($1.erfasstAm)) }
    }

    static func summe(_ rechnungen: [Rechnung]) -> Einreichsumme {
        var s = Einreichsumme()
        for r in rechnungen {
            s.anzahl += 1
            if let b = r.betragCent { s.summeCent += b } else { s.ohneBetrag += 1 }
        }
        return s
    }

    /// Frühere Einreichungen, nach Tag zusammengefasst, die jüngste zuerst —
    /// zum Nachsehen, was mit welchem Antrag ging.
    static func frueher(_ rechnungen: [Rechnung], ziel: Einreichziel,
                        versicherung: Versicherung? = nil) -> [(tag: Kalendertag, summe: Einreichsumme)] {
        var gruppen: [Kalendertag: [Rechnung]] = [:]
        for r in rechnungen {
            if let versicherung, r.versicherung != versicherung { continue }
            guard let d = r[keyPath: ziel.eingereicht] else { continue }
            gruppen[Kalendertag(d), default: []].append(r)
        }
        return gruppen.map { (tag: $0.key, summe: summe($0.value)) }.sorted { $0.tag > $1.tag }
    }
}

// MARK: - Ordner „Zum Einreichen" (1.0.16)

/// Was im sichtbaren Ordner „Zum Einreichen" liegen soll (Ansage des
/// Nutzers, 12/2026: „in den anderen Apps auf einen Ordner mit PDFs
/// zugreifen"). Die Beihilfe-App und die Kassen-App holen PDFs über
/// „PDF hochladen" aus der Dateien-App — dort soll GENAU das liegen, was
/// noch einzureichen ist, je Empfänger und Person ein Unterordner (jede
/// Person reicht über ihre eigene App bzw. Servicenummer ein). Ist ein
/// Teil als eingereicht markiert, verschwindet die Kopie wieder.
enum Einreichordner {
    static let name = "Zum Einreichen"

    /// „Beihilfe – Karin", „Pflegekasse – Karin", „Beihilfe Pflege – Karin"
    static func unterordner(_ ziel: Einreichziel, _ versicherung: Versicherung, person: String) -> String {
        let wer = person.trimmingCharacters(in: .whitespaces).isEmpty ? "Ohne Person" : person
        let empfaenger: String
        switch (ziel, versicherung) {
        case (.beihilfe, .kranken): empfaenger = "Beihilfe"
        case (.beihilfe, .pflege): empfaenger = "Beihilfe Pflege"
        case (.kasse, _): empfaenger = versicherung.kasse
        }
        return "\(empfaenger) – \(wer)"
    }

    /// Relativer Pfad → Rechnung. `dateiname` liefert den Namen ohne
    /// Endung (wie im Personenordner: Datum vorn). Gleiche Namen im selben
    /// Ordner bekommen „(2)", „(3)" …
    static func plan(_ rechnungen: [Rechnung], person: (UUID?) -> Person?,
                     personenname: (Person?) -> String = { $0?.name ?? "" },
                     dateiname: (Rechnung) -> String) -> [String: UUID] {
        var ergebnis: [String: UUID] = [:]
        for ziel in Einreichziel.allCases {
            for r in Einreichung.offen(rechnungen, ziel: ziel, person: person) {
                let ordner = unterordner(ziel, r.versicherung, person: personenname(person(r.personID)))
                let basis = dateiname(r)
                var pfad = "\(ordner)/\(basis).pdf"
                var n = 2
                while ergebnis[pfad] != nil {
                    pfad = "\(ordner)/\(basis) (\(n)).pdf"
                    n += 1
                }
                ergebnis[pfad] = r.id
            }
        }
        return ergebnis
    }
}
