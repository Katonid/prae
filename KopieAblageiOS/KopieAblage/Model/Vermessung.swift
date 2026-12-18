import Foundation

/// Ein Punkt im Raum, in Metern (ARKit-Weltkoordinaten).
struct Raumpunkt: Equatable {
    var x: Double
    var y: Double
    var z: Double

    func abstand(_ p: Raumpunkt) -> Double {
        let dx = p.x - x, dy = p.y - y, dz = p.z - z
        return (dx * dx + dy * dy + dz * dz).squareRoot()
    }
}

/// Die Größe des Blattes aus seinen vier Ecken im Raum. Reine Foundation,
/// mit Tests.
///
/// ARKit liefert für jede im Kamerabild erkannte Ecke einen Punkt auf der
/// Tischfläche (Raycast, mit LiDAR sofort, sonst nach kurzem Bewegen).
/// Daraus folgen die Kantenlängen. Eine Messung zählt nur, wenn das
/// Viereck im Raum wirklich wie ein Rechteck aussieht — gegenüberliegende
/// Kanten und Diagonalen gleich lang (sonst lag eine Ecke daneben, etwa
/// auf der Hand oder am Tischrand).
enum Vermessung {
    /// Kleinstes und größtes Blatt, das gemessen werden darf (mm).
    static let kleinste = 20.0
    static let groesste = 600.0
    /// Erlaubte Abweichung gegenüberliegender Kanten und der Diagonalen.
    static let rechteckToleranz = 0.08

    /// Kanten in mm: `a` = Mittel aus Kante 0→1 und 2→3, `b` = Mittel aus
    /// 1→2 und 3→0 (Ecken im Umlauf). `nil`, wenn es kein Rechteck ist.
    static func kanten(_ p: [Raumpunkt]) -> (a: Double, b: Double)? {
        guard p.count == 4 else { return nil }
        let k01 = p[0].abstand(p[1]) * 1000, k12 = p[1].abstand(p[2]) * 1000
        let k23 = p[2].abstand(p[3]) * 1000, k30 = p[3].abstand(p[0]) * 1000
        let d02 = p[0].abstand(p[2]) * 1000, d13 = p[1].abstand(p[3]) * 1000
        func gleich(_ u: Double, _ v: Double) -> Bool {
            max(u, v) > 0 && abs(u - v) / max(u, v) <= rechteckToleranz
        }
        guard gleich(k01, k23), gleich(k12, k30), gleich(d02, d13) else { return nil }
        let a = (k01 + k23) / 2, b = (k12 + k30) / 2
        guard min(a, b) >= kleinste, max(a, b) <= groesste else { return nil }
        // Rechter Winkel: Die Diagonale passt zu den Kanten (Pythagoras).
        let diagonale = (d02 + d13) / 2
        guard abs(diagonale - (a * a + b * b).squareRoot()) / diagonale <= rechteckToleranz else { return nil }
        return (a, b)
    }

    /// Breite und Höhe fürs aufrechte Bild: Die längere Kante gehört dahin,
    /// wo auch das gerade gezogene Bild länger ist. So spielt keine Rolle,
    /// wie der Sensor gedreht war.
    static func ausgerichtet(lang: Double, kurz: Double, bildHochkant: Bool) -> (breite: Double, hoehe: Double) {
        bildHochkant ? (kurz, lang) : (lang, kurz)
    }
}

/// Mehrere Messungen hintereinander (einige pro Sekunde). Ergebnis erst,
/// wenn genug da sind und sie übereinstimmen — dann der Median, der
/// Ausreißer übergeht.
struct Messreihe {
    static let mindestens = 5
    static let hoechstens = 15
    /// Größte erlaubte Streuung (Spannweite ÷ Median) der letzten Messungen.
    static let streuung = 0.04

    private(set) var lang: [Double] = []
    private(set) var kurz: [Double] = []

    mutating func hinzufuegen(a: Double, b: Double) {
        lang.append(max(a, b))
        kurz.append(min(a, b))
        if lang.count > Messreihe.hoechstens {
            lang.removeFirst()
            kurz.removeFirst()
        }
    }

    mutating func leeren() {
        lang = []
        kurz = []
    }

    var anzahl: Int { lang.count }

    /// (lang, kurz) in mm — oder `nil`, solange es zu wenige oder zu
    /// unruhige Messungen sind.
    var ergebnis: (lang: Double, kurz: Double)? {
        guard lang.count >= Messreihe.mindestens else { return nil }
        let l = Messreihe.median(lang), k = Messreihe.median(kurz)
        guard Messreihe.ruhig(lang, um: l), Messreihe.ruhig(kurz, um: k) else { return nil }
        return (l, k)
    }

    /// Bester bisheriger Wert, auch wenn er noch nicht ruhig ist — für die
    /// Anzeige während des Messens.
    var vorlaeufig: (lang: Double, kurz: Double)? {
        lang.isEmpty ? nil : (Messreihe.median(lang), Messreihe.median(kurz))
    }

    static func median(_ w: [Double]) -> Double {
        let s = w.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    /// Die letzten `mindestens` Werte liegen eng beisammen.
    private static func ruhig(_ w: [Double], um m: Double) -> Bool {
        let letzte = w.suffix(mindestens)
        guard let lo = letzte.min(), let hi = letzte.max(), m > 0 else { return false }
        return (hi - lo) / m <= streuung
    }
}
