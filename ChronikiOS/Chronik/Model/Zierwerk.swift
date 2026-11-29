import CoreGraphics
import CoreText
import Foundation
import UIKit

// SCHMUCKTEXT — DIE EFFEKTE (ab 1.0.58).
//
// Ansage des Nutzers, 11/2026: „eine weitere Art von Textfeld … Zunächst
// brauche ich es für die Titelseite … auch auf anderen Seiten … Der Text …
// soll bitte über den anderen Elementen der Seite liegen, also über Fotos,
// Hintergrund und eventuell anderen Texten. Ich möchte die Schriftgröße für
// jedes dieser Textfelder frei einstellen können, ebenso die Schriftart,
// Farbe und Schattierung. Es sollen auch weitere visuelle Effekte möglich
// sein, so wie zum Beispiel Schatten und so weiter. Das Ganze soll Glamour
// und Wow erzeugen."
//
// Ein Schmucktext ist ein gewöhnlicher `.text`-Block, dessen
// `abweichung.zier` gesetzt ist. Er erbt damit alles, was ein Textblock
// kann (anfassen, drehen, Schrift, Farbe, Größe, Umschlag, PDF), und
// bekommt dazu die Effekte hier. Gezeichnet wird in
// `Seitensatz.zeichneText` — derselbe Setzer für Bildschirm und PDF.
//
// Alle Längen sind ANTEILE DER SCHRIFTGRÖSSE: Wer den Titel größer zieht,
// bekommt einen ebenso großen Schatten und eine ebenso dicke Kontur. Eine
// feste Zahl in Punkten sähe bei 20 pt wuchtig und bei 120 pt verloren aus.
struct Zierwerk: Codable, Hashable {
    /// Zweite Farbe eines Verlaufs von oben (Schriftfarbe) nach unten.
    var verlauf: Farbwert?
    var kontur: Farbwert?
    var konturbreite: Double = 0.03
    var schatten: Farbwert?
    var schattenX: Double = 0.04
    var schattenY: Double = 0.06
    var schattenWeich: Double = 0.08
    var leuchten: Farbwert?
    var leuchtweite: Double = 0.25
    var deckkraft: Double = 1

    init(verlauf: Farbwert? = nil, kontur: Farbwert? = nil, konturbreite: Double = 0.03,
         schatten: Farbwert? = nil, schattenX: Double = 0.04, schattenY: Double = 0.06,
         schattenWeich: Double = 0.08, leuchten: Farbwert? = nil, leuchtweite: Double = 0.25,
         deckkraft: Double = 1)
    {
        self.verlauf = verlauf
        self.kontur = kontur
        self.konturbreite = konturbreite
        self.schatten = schatten
        self.schattenX = schattenX
        self.schattenY = schattenY
        self.schattenWeich = schattenWeich
        self.leuchten = leuchten
        self.leuchtweite = leuchtweite
        self.deckkraft = deckkraft
    }

    // Von Hand gelesen (siehe `Model/Nachsicht.swift`): Ein künftiges Feld
    // darf keinen gespeicherten Schmucktext unlesbar machen.
    init(from decoder: Decoder) throws {
        let b = try decoder.container(keyedBy: CodingKeys.self)
        verlauf = b.wahlweise(.verlauf)
        kontur = b.wahlweise(.kontur)
        konturbreite = b.wert(.konturbreite, 0.03)
        schatten = b.wahlweise(.schatten)
        schattenX = b.wert(.schattenX, 0.04)
        schattenY = b.wert(.schattenY, 0.06)
        schattenWeich = b.wert(.schattenWeich, 0.08)
        leuchten = b.wahlweise(.leuchten)
        leuchtweite = b.wert(.leuchtweite, 0.25)
        deckkraft = b.wert(.deckkraft, 1)
    }

    // MARK: - Fertige Stile

    /// Ein Stil ist Schriftfarbe PLUS Effekte — beides gehört zusammen,
    /// Gold ohne goldene Grundfarbe wäre keines.
    struct Stil: Identifiable {
        var id: String { name }
        var name: String
        var farbe: Farbwert
        var zier: Zierwerk
    }

    private static func f(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Farbwert {
        Farbwert(rot: r, gruen: g, blau: b, deckung: a)
    }

    static let stile: [Stil] = [
        Stil(name: "Gold", farbe: f(1.0, 0.93, 0.62),
             zier: Zierwerk(verlauf: f(0.72, 0.50, 0.12), kontur: f(0.42, 0.27, 0.04),
                            konturbreite: 0.02, schatten: f(0, 0, 0, 0.55),
                            schattenX: 0.03, schattenY: 0.05, schattenWeich: 0.07)),
        Stil(name: "Silber", farbe: f(0.98, 0.98, 1.0),
             zier: Zierwerk(verlauf: f(0.55, 0.58, 0.64), kontur: f(0.30, 0.32, 0.36),
                            konturbreite: 0.018, schatten: f(0, 0, 0, 0.5))),
        Stil(name: "Neon", farbe: f(1, 1, 1),
             zier: Zierwerk(leuchten: f(1.0, 0.18, 0.62), leuchtweite: 0.3)),
        Stil(name: "Kino", farbe: f(1, 1, 1),
             zier: Zierwerk(kontur: f(0, 0, 0), konturbreite: 0.035,
                            schatten: f(0, 0, 0, 0.75), schattenX: 0.05, schattenY: 0.08,
                            schattenWeich: 0.12)),
        Stil(name: "Feuer", farbe: f(1.0, 0.93, 0.35),
             zier: Zierwerk(verlauf: f(0.90, 0.20, 0.05), leuchten: f(1.0, 0.45, 0.05, 0.9),
                            leuchtweite: 0.22)),
        Stil(name: "Eis", farbe: f(0.92, 0.98, 1.0),
             zier: Zierwerk(verlauf: f(0.45, 0.75, 0.95), leuchten: f(0.55, 0.85, 1.0, 0.8),
                            leuchtweite: 0.18)),
        Stil(name: "Prägung", farbe: f(0.93, 0.90, 0.84),
             zier: Zierwerk(kontur: f(0.55, 0.50, 0.42, 0.6), konturbreite: 0.01,
                            schatten: f(0, 0, 0, 0.45), schattenX: 0.0, schattenY: 0.03,
                            schattenWeich: 0.03)),
        Stil(name: "Schlicht mit Schatten", farbe: f(1, 1, 1),
             zier: Zierwerk(schatten: f(0, 0, 0, 0.6), schattenX: 0.03, schattenY: 0.04,
                            schattenWeich: 0.1)),
    ]

    /// Der Stil, mit dem ein neuer Schmucktext beginnt.
    static var anfang: Stil { stile[0] }
}

extension Seitensatz {
    // DER SCHMUCKTEXT WIRD IN EBENEN GEZEICHNET (ab 1.0.58).
    //
    // Der Kontext ist hier schon gespiegelt (CoreText), `flaeche` ist das
    // gespiegelte Rechteck des Textes. Reihenfolge von unten nach oben:
    //   1. Leuchten — ein Hof ohne Versatz, zweimal für Kraft.
    //   2. Kontur und Füllung zusammen in EINER durchsichtigen Ebene, damit
    //      der Schlagschatten den Umriss des Ganzen wirft und nicht je
    //      Schicht einen eigenen.
    // Umgefärbt wird über `sourceIn`: Erst die Glyphen zeichnen, dann die
    // Farbe (oder den Verlauf) NUR dorthin, wo schon Glyphen sind. So
    // braucht es keine zweite Fassung des Textes mit anderen Farben, und
    // Bildschirm und PDF sehen gleich aus.
    //
    // Unschärfe und Versatz eines Schattens gelten im GERÄTEraum und folgen
    // der Skalierung nicht — deshalb der Maßstab aus der Matrix des
    // Kontexts, wie beim einfachen Schatten in `zeichneText`.
    static func zeichneZier(_ rahmen: CTFrame, zier: Zierwerk, bild: Schriftbild,
                            flaeche: CGRect, in z: CGContext)
    {
        let t = z.userSpaceToDeviceSpaceTransform
        let m = max(Double(hypot(t.a, t.b)), 0.01)
        let g = max(bild.groesse, 1)
        let weit = flaeche.insetBy(dx: -CGFloat(g * 2), dy: -CGFloat(g * 2))

        func fuellung() {
            guard let zweite = zier.verlauf else {
                CTFrameDraw(rahmen, z)
                return
            }
            z.saveGState()
            z.beginTransparencyLayer(auxiliaryInfo: nil)
            CTFrameDraw(rahmen, z)
            z.setBlendMode(.sourceIn)
            let raum = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
            if let verlauf = CGGradient(colorsSpace: raum,
                                        colors: [bild.farbe.cgFarbe, zweite.cgFarbe] as CFArray,
                                        locations: [0, 1]) {
                // Gespiegelt: OBEN ist hier `maxY`.
                z.drawLinearGradient(verlauf,
                                     start: CGPoint(x: flaeche.midX, y: flaeche.maxY),
                                     end: CGPoint(x: flaeche.midX, y: flaeche.minY),
                                     options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            z.endTransparencyLayer()
            z.restoreGState()
        }

        z.saveGState()
        z.setAlpha(CGFloat(min(max(zier.deckkraft, 0.05), 1)))
        z.beginTransparencyLayer(auxiliaryInfo: nil)

        if let licht = zier.leuchten {
            for _ in 0 ..< 2 {
                z.saveGState()
                z.setShadow(offset: .zero, blur: CGFloat(g * zier.leuchtweite * m),
                            color: licht.cgFarbe)
                z.beginTransparencyLayer(auxiliaryInfo: nil)
                fuellung()
                z.endTransparencyLayer()
                z.restoreGState()
            }
        }

        z.saveGState()
        if let schatten = zier.schatten {
            z.setShadow(offset: CGSize(width: g * zier.schattenX * m, height: g * zier.schattenY * m),
                        blur: CGFloat(g * zier.schattenWeich * m), color: schatten.cgFarbe)
        }
        z.beginTransparencyLayer(auxiliaryInfo: nil)
        if let kontur = zier.kontur, zier.konturbreite > 0 {
            z.saveGState()
            z.beginTransparencyLayer(auxiliaryInfo: nil)
            z.setTextDrawingMode(.stroke)
            // Der Strich liegt je zur Hälfte innen und außen; die Füllung
            // darüber deckt die innere Hälfte — sichtbar bleibt der Umriss.
            z.setLineWidth(CGFloat(g * zier.konturbreite * 2))
            z.setLineJoin(.round)
            CTFrameDraw(rahmen, z)
            z.setTextDrawingMode(.fill)
            z.setBlendMode(.sourceIn)
            z.setFillColor(kontur.cgFarbe)
            z.fill(weit)
            z.endTransparencyLayer()
            z.restoreGState()
        }
        z.setTextDrawingMode(.fill)
        fuellung()
        z.endTransparencyLayer()
        z.restoreGState()

        z.endTransparencyLayer()
        z.restoreGState()
    }
}
