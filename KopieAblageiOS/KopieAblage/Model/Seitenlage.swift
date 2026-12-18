import Foundation

/// Das Papier im Drucker.
enum Bogen: String, CaseIterable, Identifiable, Codable, Sendable {
    case a4, a5, letter

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .a4: return "A4"
        case .a5: return "A5"
        case .letter: return "Letter"
        }
    }

    var breite: Double {
        switch self {
        case .a4: return 210
        case .a5: return 148
        case .letter: return 215.9
        }
    }

    var hoehe: Double {
        switch self {
        case .a4: return 297
        case .a5: return 210
        case .letter: return 279.4
        }
    }
}

/// Wo und wie groß eine gescannte Seite auf dem Druckbogen liegt — in mm,
/// gemessen von der linken oberen Ecke des Papiers.
struct Lage: Equatable, Codable, Sendable {
    var x: Double
    var y: Double
    var breite: Double
    var hoehe: Double

    var mitteX: Double { x + breite / 2 }
    var mitteY: Double { y + hoehe / 2 }
}

/// Die Rechnerei der Druckvorschau, ohne Oberfläche (mit Tests).
enum Seitenlage {

    /// So viel Rand lassen die meisten Drucker unbedruckt (mm).
    static let druckrand = 4.0
    /// Kleiner wird eine Seite nicht (mm Breite).
    static let mindestbreite = 15.0
    /// So viel der Seite bleibt beim Verschieben mindestens auf dem Papier.
    static let haltebereich = 12.0
    /// Innerhalb dieses Abstands rastet eine Kante oder die Mitte ein (mm).
    static let einrasten = 2.5

    /// Die Seite in ihrer Größe, mittig auf dem Bogen.
    static func zentriert(breite: Double, hoehe: Double, auf bogen: Bogen) -> Lage {
        Lage(x: (bogen.breite - breite) / 2, y: (bogen.hoehe - hoehe) / 2, breite: breite, hoehe: hoehe)
    }

    /// Anfangslage: in Originalgröße und mittig, solange die Seite aufs
    /// Papier passt. Ist sie größer (A4 auf A5, Letter …), wird sie auf den
    /// Bogen verkleinert — dann meldet `verkleinert` das.
    static func anfang(breite: Double, hoehe: Double, auf bogen: Bogen) -> (lage: Lage, verkleinert: Bool) {
        // Auf einen halben Millimeter genau gleich groß zählt als „passt".
        if breite <= bogen.breite + 0.5, hoehe <= bogen.hoehe + 0.5 {
            return (zentriert(breite: breite, hoehe: hoehe, auf: bogen), false)
        }
        return (eingepasst(breite: breite, hoehe: hoehe, auf: bogen, rand: 0), true)
    }

    /// So groß wie möglich innerhalb des Bogens abzüglich `rand`, mittig.
    static func eingepasst(breite: Double, hoehe: Double, auf bogen: Bogen, rand: Double) -> Lage {
        let platzB = bogen.breite - 2 * rand
        let platzH = bogen.hoehe - 2 * rand
        let s = min(platzB / max(breite, 0.1), platzH / max(hoehe, 0.1))
        return zentriert(breite: breite * s, hoehe: hoehe * s, auf: bogen)
    }

    /// Vergrößert oder verkleinert um `faktor`, die Mitte bleibt stehen.
    static func skaliert(_ lage: Lage, faktor: Double, auf bogen: Bogen) -> Lage {
        let grenze = 3 * max(bogen.breite, bogen.hoehe)
        var neueBreite = lage.breite * faktor
        neueBreite = min(max(neueBreite, mindestbreite), grenze)
        let s = neueBreite / max(lage.breite, 0.1)
        let neu = Lage(x: lage.mitteX - lage.breite * s / 2,
                       y: lage.mitteY - lage.hoehe * s / 2,
                       breite: lage.breite * s,
                       hoehe: lage.hoehe * s)
        return gehalten(neu, auf: bogen)
    }

    /// Setzt eine bestimmte Breite (mm), die Mitte bleibt stehen.
    static func mitBreite(_ lage: Lage, breite: Double, auf bogen: Bogen) -> Lage {
        skaliert(lage, faktor: breite / max(lage.breite, 0.1), auf: bogen)
    }

    /// Verschiebt um `dx`, `dy` (mm). Ein Stück bleibt immer auf dem Papier.
    static func verschoben(_ lage: Lage, dx: Double, dy: Double, auf bogen: Bogen) -> Lage {
        var neu = lage
        neu.x += dx
        neu.y += dy
        return gehalten(neu, auf: bogen)
    }

    /// Hält die Seite so, dass mindestens `haltebereich` mm auf dem Papier
    /// bleiben — sonst verschwände sie beim Ziehen.
    static func gehalten(_ lage: Lage, auf bogen: Bogen) -> Lage {
        var l = lage
        let hb = min(haltebereich, l.breite), hh = min(haltebereich, l.hoehe)
        l.x = min(max(l.x, hb - l.breite), bogen.breite - hb)
        l.y = min(max(l.y, hh - l.hoehe), bogen.hoehe - hh)
        return l
    }

    /// Nach dem Ziehen: Mitte, Papierkante und Druckrand rasten ein, wenn
    /// sie näher als `einrasten` mm daneben liegen.
    static func eingerastet(_ lage: Lage, auf bogen: Bogen) -> Lage {
        var l = lage
        l.x = rasten(start: l.x, laenge: l.breite, gesamt: bogen.breite)
        l.y = rasten(start: l.y, laenge: l.hoehe, gesamt: bogen.hoehe)
        return l
    }

    private static func rasten(start: Double, laenge: Double, gesamt: Double) -> Double {
        let ziele: [Double] = [
            (gesamt - laenge) / 2,          // mittig
            0, druckrand,                   // vordere Kante
            gesamt - laenge, gesamt - laenge - druckrand, // hintere Kante
        ]
        var bestes = start
        var abstand = einrasten
        for z in ziele where abs(z - start) < abstand {
            abstand = abs(z - start)
            bestes = z
        }
        return bestes
    }

    /// Liegt ein Teil der Seite dort, wo der Drucker nicht hinkommt (Rand)
    /// oder ganz neben dem Papier?
    static func angeschnitten(_ lage: Lage, auf bogen: Bogen) -> Bool {
        let t = 0.3
        return lage.x < druckrand - t || lage.y < druckrand - t
            || lage.x + lage.breite > bogen.breite - druckrand + t
            || lage.y + lage.hoehe > bogen.hoehe - druckrand + t
    }

    /// Maßstab in Prozent der Originalgröße, gerundet.
    static func prozent(_ lage: Lage, originalBreite: Double) -> Int {
        Int((lage.breite / max(originalBreite, 0.1) * 100).rounded())
    }
}
