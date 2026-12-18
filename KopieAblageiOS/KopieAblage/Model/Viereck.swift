import Foundation

/// Ein Punkt in relativen Bildkoordinaten: 0…1, Ursprung OBEN links
/// (wie auf dem Bildschirm — nicht wie bei Vision, das von unten zählt).
struct Eckpunkt: Equatable, Codable {
    var x: Double
    var y: Double
}

/// Die vier Ecken des Blattes auf dem Ausgangsbild. Daraus wird die
/// Seite gerade gezogen (`CIPerspectiveCorrection`). Reine Foundation,
/// mit Tests.
struct Viereck: Equatable, Codable {
    var obenLinks: Eckpunkt
    var obenRechts: Eckpunkt
    var untenRechts: Eckpunkt
    var untenLinks: Eckpunkt

    /// Das ganze Bild — nichts wird beschnitten.
    static let ganz = Viereck(obenLinks: .init(x: 0, y: 0), obenRechts: .init(x: 1, y: 0),
                              untenRechts: .init(x: 1, y: 1), untenLinks: .init(x: 0, y: 1))

    /// Im Uhrzeigersinn ab oben links.
    var punkte: [Eckpunkt] { [obenLinks, obenRechts, untenRechts, untenLinks] }

    init(obenLinks: Eckpunkt, obenRechts: Eckpunkt, untenRechts: Eckpunkt, untenLinks: Eckpunkt) {
        self.obenLinks = obenLinks
        self.obenRechts = obenRechts
        self.untenRechts = untenRechts
        self.untenLinks = untenLinks
    }

    /// Aus Vision-Koordinaten (Ursprung UNTEN links).
    init(visionObenLinks ol: (Double, Double), obenRechts or: (Double, Double),
         untenRechts ur: (Double, Double), untenLinks ul: (Double, Double)) {
        self.init(obenLinks: .init(x: ol.0, y: 1 - ol.1), obenRechts: .init(x: or.0, y: 1 - or.1),
                  untenRechts: .init(x: ur.0, y: 1 - ur.1), untenLinks: .init(x: ul.0, y: 1 - ul.1))
    }

    /// Ecke Nummer `i` (0 = oben links, im Uhrzeigersinn).
    subscript(i: Int) -> Eckpunkt {
        get { punkte[i] }
        set {
            switch i {
            case 0: obenLinks = newValue
            case 1: obenRechts = newValue
            case 2: untenRechts = newValue
            default: untenLinks = newValue
            }
        }
    }

    /// Fast das ganze Bild (auf 0,5 % genau)?
    var istGanz: Bool {
        zip(punkte, Viereck.ganz.punkte).allSatisfy { abs($0.x - $1.x) < 0.005 && abs($0.y - $1.y) < 0.005 }
    }

    /// Eine Ecke verschieben — im Bild bleibend und so, dass das Viereck
    /// konvex bleibt (sonst würde das Blatt beim Geradeziehen „umgeklappt").
    /// Geht das nicht, bleibt die Ecke, wo sie war.
    func mitEcke(_ i: Int, auf p: Eckpunkt) -> Viereck {
        var neu = self
        neu[i] = Eckpunkt(x: min(max(p.x, 0), 1), y: min(max(p.y, 0), 1))
        return neu.istKonvex && neu.flaeche > 0.0025 ? neu : self
    }

    /// Alle Kreuzprodukte der Kanten mit gleichem Vorzeichen: konvex, im
    /// Uhrzeigersinn, nicht verdreht.
    var istKonvex: Bool {
        let p = punkte
        var vorzeichen = 0.0
        for i in 0..<4 {
            let a = p[i], b = p[(i + 1) % 4], c = p[(i + 2) % 4]
            let kreuz = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x)
            if abs(kreuz) < 1e-9 { return false }
            if vorzeichen == 0 { vorzeichen = kreuz } else if (kreuz > 0) != (vorzeichen > 0) { return false }
        }
        // Ursprung oben links: im Uhrzeigersinn ist das Kreuzprodukt positiv.
        return vorzeichen > 0
    }

    /// Fläche als Anteil des Bildes (Gaußsche Trapezformel).
    var flaeche: Double {
        let p = punkte
        var s = 0.0
        for i in 0..<4 {
            let a = p[i], b = p[(i + 1) % 4]
            s += a.x * b.y - b.x * a.y
        }
        return abs(s) / 2
    }

    /// Größe des gerade gezogenen Blattes in Bildpunkten, für ein
    /// Ausgangsbild von `breite` × `hoehe`: Mittel der gegenüberliegenden
    /// Kanten — so, wie `CIPerspectiveCorrection` es ungefähr ausgibt.
    func zielgroesse(breite: Double, hoehe: Double) -> (breite: Double, hoehe: Double) {
        func laenge(_ a: Eckpunkt, _ b: Eckpunkt) -> Double {
            let dx = (b.x - a.x) * breite, dy = (b.y - a.y) * hoehe
            return (dx * dx + dy * dy).squareRoot()
        }
        let b = (laenge(obenLinks, obenRechts) + laenge(untenLinks, untenRechts)) / 2
        let h = (laenge(obenLinks, untenLinks) + laenge(obenRechts, untenRechts)) / 2
        return (b, h)
    }

    /// Das Viereck, wenn das Bild um 90° im Uhrzeigersinn gedreht wird.
    /// Aus (x, y) wird (1 − y, x); die Ecken rücken eine Stelle weiter.
    var gedreht: Viereck {
        func d(_ p: Eckpunkt) -> Eckpunkt { Eckpunkt(x: 1 - p.y, y: p.x) }
        return Viereck(obenLinks: d(untenLinks), obenRechts: d(obenLinks),
                       untenRechts: d(obenRechts), untenLinks: d(untenRechts))
    }

    /// Ein Stück nach innen gerückt (Anteil der Bildgröße) — als Start,
    /// wenn kein Blatt erkannt wurde: Die Griffe liegen dann nicht genau
    /// auf dem Bildrand, wo man sie schlecht fassen kann.
    static func eingerueckt(_ r: Double) -> Viereck {
        Viereck(obenLinks: .init(x: r, y: r), obenRechts: .init(x: 1 - r, y: r),
                untenRechts: .init(x: 1 - r, y: 1 - r), untenLinks: .init(x: r, y: 1 - r))
    }
}
