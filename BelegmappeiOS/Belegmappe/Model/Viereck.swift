import Foundation

/// Die vier Ecken eines Blattes in einem Bild — zum nachträglichen
/// Geradeziehen (1.0.20, Ansage des Nutzers: „nachträglich die Ecken eines
/// Dokumentes noch einmal gerade ziehen lassen").
///
/// Gespeichert wird NORMIERT (0…1) mit dem Ursprung OBEN links, wie die
/// Oberfläche denkt. Vision liefert normiert mit Ursprung UNTEN links,
/// CoreImage will Bildpunkte mit Ursprung unten links — beides rechnen die
/// Funktionen hier um (reine Foundation, mit Tests).
struct Viereck: Equatable {
    var obenLinks: CGPoint
    var obenRechts: CGPoint
    var untenRechts: CGPoint
    var untenLinks: CGPoint

    enum Ecke: Int, CaseIterable, Identifiable {
        case obenLinks, obenRechts, untenRechts, untenLinks
        var id: Int { rawValue }
        var name: String {
            switch self {
            case .obenLinks: return "Ecke oben links"
            case .obenRechts: return "Ecke oben rechts"
            case .untenRechts: return "Ecke unten rechts"
            case .untenLinks: return "Ecke unten links"
            }
        }
    }

    /// Das ganze Bild.
    static let voll = Viereck(obenLinks: CGPoint(x: 0, y: 0), obenRechts: CGPoint(x: 1, y: 0),
                              untenRechts: CGPoint(x: 1, y: 1), untenLinks: CGPoint(x: 0, y: 1))

    /// Aus Vision-Punkten (normiert, Ursprung unten links).
    static func ausVision(obenLinks ol: CGPoint, obenRechts or: CGPoint,
                          untenRechts ur: CGPoint, untenLinks ul: CGPoint) -> Viereck {
        func um(_ p: CGPoint) -> CGPoint { begrenzt(CGPoint(x: p.x, y: 1 - p.y)) }
        return Viereck(obenLinks: um(ol), obenRechts: um(or), untenRechts: um(ur), untenLinks: um(ul))
    }

    static func begrenzt(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(max(p.x, 0), 1), y: min(max(p.y, 0), 1))
    }

    subscript(e: Ecke) -> CGPoint {
        get {
            switch e {
            case .obenLinks: return obenLinks
            case .obenRechts: return obenRechts
            case .untenRechts: return untenRechts
            case .untenLinks: return untenLinks
            }
        }
        set {
            let p = Viereck.begrenzt(newValue)
            switch e {
            case .obenLinks: obenLinks = p
            case .obenRechts: obenRechts = p
            case .untenRechts: untenRechts = p
            case .untenLinks: untenLinks = p
            }
        }
    }

    var punkte: [CGPoint] { [obenLinks, obenRechts, untenRechts, untenLinks] }

    /// Bildpunkte für `CIPerspectiveCorrection` (Ursprung unten links), in
    /// der Reihenfolge oben links, oben rechts, unten rechts, unten links.
    func bildpunkte(breite: Double, hoehe: Double) -> [CGPoint] {
        punkte.map { CGPoint(x: Double($0.x) * breite, y: (1 - Double($0.y)) * hoehe) }
    }

    /// Kreuzen sich keine Kanten, und laufen die Ecken oben links → oben
    /// rechts → unten rechts im Uhrzeigersinn (konvex, nicht gespiegelt)?
    /// Sonst gäbe die Entzerrung ein verdrehtes oder gespiegeltes Bild.
    var konvex: Bool {
        let p = punkte
        for i in 0..<4 {
            let a = p[i], b = p[(i + 1) % 4], c = p[(i + 2) % 4]
            // y zeigt nach unten: im Uhrzeigersinn ist das Kreuzprodukt positiv.
            let kreuz = Double((b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x))
            if kreuz <= 1e-9 { return false }
        }
        return true
    }

    /// Fläche als Anteil am Bild (Gaußsche Trapezformel).
    var flaeche: Double {
        let p = punkte
        var s: Double = 0
        for i in 0..<4 {
            let a = p[i], b = p[(i + 1) % 4]
            s += Double(a.x * b.y - b.x * a.y)
        }
        return abs(s) / 2
    }

    /// Lohnt das Geradeziehen? Nein, wenn alle Ecken (fast) in den Ecken des
    /// Bildes liegen — dann bliebe das Bild, wie es ist.
    var istVoll: Bool {
        zip(punkte, Viereck.voll.punkte).allSatisfy { abs($0.x - $1.x) < 0.005 && abs($0.y - $1.y) < 0.005 }
    }

    /// Taugt das Viereck zum Geradeziehen? Konvex und nicht winzig.
    var brauchbar: Bool { konvex && flaeche > 0.05 }
}
