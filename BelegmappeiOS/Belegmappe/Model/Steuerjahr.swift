import Foundation

/// Jahresübersicht für die Steuererklärung (Ansage des Nutzers, 1.0.13).
/// Krankheits- und Pflegekosten sind außergewöhnliche Belastungen — es
/// zählt, was im Jahr BEZAHLT wurde, abzüglich der Erstattungen. Noch nicht
/// erstattete Teile werden mit dem Satz der Person GESCHÄTZT und als
/// „erwartet" markiert. Reine Foundation, ohne iPhone prüfbar.
///
/// Keine Steuerberatung: Die zumutbare Belastung zieht das Finanzamt ab,
/// und was genau abziehbar ist, sagt die Anleitung zur Steuererklärung.
struct Steuerposten: Equatable, Sendable {
    var rechnungID: UUID
    var person: String
    var bezahlt: Kalendertag
    var aussteller: String
    var leistung: String
    var versicherung: Versicherung
    var betragCent: Int
    var kasseCent: Int
    var beihilfeCent: Int
    /// Kasse bzw. Beihilfe noch nicht erstattet — Betrag geschätzt.
    var kasseErwartet: Bool
    var beihilfeErwartet: Bool

    var erstattungCent: Int { kasseCent + beihilfeCent }
    var eigenanteilCent: Int { betragCent - erstattungCent }
    var geschaetzt: Bool { kasseErwartet || beihilfeErwartet }
}

struct Steuersumme: Equatable, Sendable {
    var anzahl = 0
    var betragCent = 0
    var kasseCent = 0
    var beihilfeCent = 0
    var eigenanteilCent = 0
    var geschaetzt = 0

    mutating func dazu(_ p: Steuerposten) {
        anzahl += 1
        betragCent += p.betragCent
        kasseCent += p.kasseCent
        beihilfeCent += p.beihilfeCent
        eigenanteilCent += p.eigenanteilCent
        if p.geschaetzt { geschaetzt += 1 }
    }
}

enum Steuerjahr {
    /// Jahre, in denen etwas bezahlt wurde — das jüngste zuerst.
    static func jahre(_ rechnungen: [Rechnung]) -> [Int] {
        var menge = Set<Int>()
        for r in rechnungen {
            if let b = r.bezahltAm, r.betragCent != nil { menge.insert(Kalendertag(b).jahr) }
        }
        return menge.sorted(by: >)
    }

    /// Alle im Jahr bezahlten Rechnungen mit Betrag, nach Person und Datum.
    static func posten(_ rechnungen: [Rechnung], jahr: Int, personID: UUID? = nil,
                       person: (UUID?) -> Person?) -> [Steuerposten] {
        var liste: [Steuerposten] = []
        for r in rechnungen {
            guard personID == nil || r.personID == personID,
                  let b = r.bezahltAm, let betrag = r.betragCent, Kalendertag(b).jahr == jahr else { continue }
            let p = person(r.personID)
            var kasse = 0, kasseErwartet = false
            if r.hatKasse(p) {
                if let k = r.kasseErstattetCent, r.kasseErstattetAm != nil {
                    kasse = k
                } else {
                    kasse = r.erwartetKasse(p) ?? 0
                    kasseErwartet = true
                }
            }
            var beihilfe = 0, beihilfeErwartet = false
            if r.hatBeihilfe(p) {
                if let bh = r.beihilfeErstattetCent, r.beihilfeErstattetAm != nil {
                    beihilfe = bh
                } else {
                    beihilfe = r.erwartetBeihilfe(p) ?? 0
                    beihilfeErwartet = true
                }
            }
            liste.append(Steuerposten(rechnungID: r.id, person: p?.name ?? "Ohne Person", bezahlt: Kalendertag(b),
                                      aussteller: r.titel, leistung: r.leistung, versicherung: r.versicherung,
                                      betragCent: betrag, kasseCent: kasse, beihilfeCent: beihilfe,
                                      kasseErwartet: kasseErwartet, beihilfeErwartet: beihilfeErwartet))
        }
        return liste.sorted { a, b in a.person != b.person ? a.person < b.person : a.bezahlt < b.bezahlt }
    }

    static func summe(_ posten: [Steuerposten], versicherung: Versicherung? = nil) -> Steuersumme {
        var s = Steuersumme()
        for p in posten where versicherung == nil || p.versicherung == versicherung { s.dazu(p) }
        return s
    }

    /// Nach Person zusammengefasst, in der Reihenfolge der Posten.
    static func jePerson(_ posten: [Steuerposten]) -> [(person: String, posten: [Steuerposten])] {
        var ergebnis: [(person: String, posten: [Steuerposten])] = []
        for p in posten {
            if let i = ergebnis.firstIndex(where: { $0.person == p.person }) {
                ergebnis[i].posten.append(p)
            } else {
                ergebnis.append((person: p.person, posten: [p]))
            }
        }
        return ergebnis
    }
}
