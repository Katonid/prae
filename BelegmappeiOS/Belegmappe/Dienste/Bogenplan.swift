import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Wie die Belege auf A4-Blätter kommen — reine Foundation, ohne iPhone
/// prüfbar. `Druckwerk.bogen` zeichnet nach diesem Plan.
///
/// - Ein Beleg mit mehreren Seiten (oder eine große Seite) bekommt je Seite
///   eine Druckseite. BEIDSEITIG (Ansage des Nutzers, 1.0.9: „doppelseitige
///   Rechnungen kamen als zwei einzelne Ausdrucke") steht eine zweiseitige
///   Rechnung auf Vorder- und Rückseite EINES Blatts; hat ein Beleg eine
///   ungerade Seitenzahl, folgt eine leere Rückseite, damit der nächste Beleg
///   auf einem neuen Blatt beginnt — sonst klebte er auf der Rückseite des
///   vorigen und ließe sich nicht getrennt einreichen.
/// - Kleine einseitige Belege (Rezept, Kassenbon) kommen in Originalgröße
///   nebeneinander auf Sammelblätter, mit Schnittlinie. Beidseitig bleibt
///   deren Rückseite leer — sonst zerschnitte man beim Ausschneiden den
///   Beleg auf der Rückseite.
/// - `sammeln: false` (1.0.19, Ansage des Nutzers: „ich möchte für jedes
///   Rezept einen eigenen Ausdruck"): Jeder kleine Beleg — auch jedes
///   weitere Exemplar — bekommt ein eigenes Blatt, in Originalgröße oben
///   links mit Schnittlinie.
enum Bogenplan {
    static let a4 = CGSize(width: 595, height: 842)
    static let rand: CGFloat = 28
    static let abstand: CGFloat = 14

    /// Eine Stelle auf einem Sammelblatt (UIKit-Lage: oben links).
    struct Platz: Equatable {
        var beleg: Int
        var rahmen: CGRect
    }

    enum Blatt: Equatable {
        /// Leere Seite — die Rückseite eines ungeraden Belegs.
        case leer
        /// Eine Seite eines Belegs allein: groß mittig, klein oben links.
        case seite(beleg: Int, seite: Int, klein: Bool)
        /// Mehrere kleine einseitige Belege nebeneinander.
        case sammel([Platz])
    }

    static func klein(_ g: CGSize) -> Bool { g.width <= 440 && g.height <= 440 }

    /// - Parameter belege: je Beleg die Seitengrößen (Punkt) und wie oft.
    static func planen(_ belege: [(seiten: [CGSize], exemplare: Int)], beidseitig: Bool,
                       sammeln: Bool = true) -> [Blatt] {
        var blaetter: [Blatt] = []
        var kleine: [(beleg: Int, groesse: CGSize)] = []
        for (b, beleg) in belege.enumerated() where beleg.exemplare > 0 && !beleg.seiten.isEmpty {
            let einzelnKlein = sammeln && beleg.seiten.count == 1 && klein(beleg.seiten[0])
            for _ in 0..<beleg.exemplare {
                if einzelnKlein {
                    kleine.append((b, beleg.seiten[0]))
                    continue
                }
                for (s, g) in beleg.seiten.enumerated() {
                    blaetter.append(.seite(beleg: b, seite: s, klein: klein(g)))
                }
                if beidseitig && beleg.seiten.count % 2 == 1 { blaetter.append(.leer) }
            }
        }
        for sammel in sammelblaetter(kleine) {
            blaetter.append(.sammel(sammel))
            if beidseitig { blaetter.append(.leer) }
        }
        // Eine leere letzte Seite braucht niemand.
        while blaetter.last == .leer { blaetter.removeLast() }
        return blaetter
    }

    /// Regalprinzip: von links nach rechts, Reihe um Reihe, Blatt um Blatt.
    static func sammelblaetter(_ kleine: [(beleg: Int, groesse: CGSize)]) -> [[Platz]] {
        var ergebnis: [[Platz]] = []
        var aktuell: [Platz] = []
        var x = rand, y = rand, reihe: CGFloat = 0
        let nutzbar = a4.width - 2 * rand
        for k in kleine {
            var g = k.groesse
            if g.width > nutzbar { g = CGSize(width: nutzbar, height: g.height * nutzbar / g.width) }
            if !aktuell.isEmpty, x + g.width > a4.width - rand + 0.5 {
                x = rand
                y += reihe + abstand
                reihe = 0
            }
            if aktuell.isEmpty || y + g.height > a4.height - rand + 0.5 {
                if !aktuell.isEmpty { ergebnis.append(aktuell) }
                aktuell = []
                x = rand
                y = rand
                reihe = 0
            }
            aktuell.append(Platz(beleg: k.beleg, rahmen: CGRect(x: x, y: y, width: g.width, height: g.height)))
            x += g.width + abstand
            reihe = max(reihe, g.height)
        }
        if !aktuell.isEmpty { ergebnis.append(aktuell) }
        return ergebnis
    }
}
