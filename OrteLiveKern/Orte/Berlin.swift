import SwiftUI

extension Ort {
    static let berlin = Ort(
        id: "berlin",
        name: "Berlin",
        liste: URL(string: "https://katonid.github.io/prae/berlin-webcams/kameras.js")!,
        akzent: Color(hex: "#ffc14d"),
        aufAkzent: Color(hex: "#2b1a05"),
        grund: Color(hex: "#120f2a"),
        himmel: [Color(hex: "#1f2463"), Color(hex: "#54307a"), Color(hex: "#7a3a6a")],
        silhouette: Skyline.male,
        land: "Städte")
}

/// Berliner Skyline bei Nacht: Häuserreihen mit erleuchteten Fenstern, davor
/// Fernsehturm, Dom und Brandenburger Tor. Maß ist die Höhe, damit auf dem
/// schmalen iPhone nichts gestaucht wird.
enum Skyline {
    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = min(g.height * 0.5, g.width * 0.9), boden = g.height
        haeuser(&c, g, boden, m, hoch: 0.30...0.46, Color(hex: "#2c1f55").opacity(0.75), samen: 7, licht: 0.10)
        let hell = GraphicsContext.Shading.color(Color(hex: "#1f1743"))
        c.fill(turm(x: g.width * 0.70, boden, m), with: hell)
        c.fill(Path(ellipseIn: CGRect(x: g.width * 0.70 - m * 0.006, y: boden - m * 1.005, width: m * 0.012, height: m * 0.012)), with: .color(Color(hex: "#ff5a4f")))
        c.fill(dom(x: g.width * 0.40, boden, m), with: hell)
        haeuser(&c, g, boden, m, hoch: 0.14...0.27, Color(hex: "#19123a"), samen: 21, licht: 0.20)
        c.fill(tor(x: g.width * 0.14, boden, m), with: .color(Color(hex: "#0c0a1e")))
    }

    static func haeuser(_ c: inout GraphicsContext, _ g: CGSize, _ boden: CGFloat, _ m: CGFloat,
                                hoch: ClosedRange<Double>, _ farbe: Color, samen: UInt64, licht: Double) {
        var z = Zufall(samen), x = -m * 0.05
        var waende = Path(), fenster = Path()
        while x < g.width {
            let b = m * .random(in: 0.07...0.16, using: &z), h = m * .random(in: hoch, using: &z)
            waende.addRect(CGRect(x: x, y: boden - h, width: b + 1, height: h))
            let s = m * 0.022
            for zeile in stride(from: boden - h + s, to: boden - s, by: s) {
                for spalte in stride(from: x + s * 0.6, to: x + b - s * 0.6, by: s) where Double.random(in: 0...1, using: &z) < licht {
                    fenster.addRect(CGRect(x: spalte, y: zeile, width: s * 0.38, height: s * 0.5))
                }
            }
            x += b
        }
        c.fill(waende, with: .color(farbe))
        c.fill(fenster, with: .color(Color(hex: "#ffc14d").opacity(0.5)))
    }

    private static func turm(x: CGFloat, _ boden: CGFloat, _ m: CGFloat) -> Path {
        Path { p in
            p.addLines([CGPoint(x: x - m * 0.022, y: boden), CGPoint(x: x - m * 0.008, y: boden - m * 0.64),
                        CGPoint(x: x + m * 0.008, y: boden - m * 0.64), CGPoint(x: x + m * 0.022, y: boden)])
            p.addEllipse(in: CGRect(x: x - m * 0.046, y: boden - m * 0.72, width: m * 0.092, height: m * 0.092))
            p.addRect(CGRect(x: x - m * 0.009, y: boden - m * 0.80, width: m * 0.018, height: m * 0.09))
            p.addRect(CGRect(x: x - m * 0.003, y: boden - m, width: m * 0.006, height: m * 0.21))
        }
    }

    private static func dom(x: CGFloat, _ boden: CGFloat, _ m: CGFloat) -> Path {
        Path { p in
            func kuppel(_ mitte: CGFloat, _ r: CGFloat, _ fuss: CGFloat) {
                p.addRect(CGRect(x: mitte - r, y: boden - fuss, width: 2 * r, height: fuss))
                p.addEllipse(in: CGRect(x: mitte - r, y: boden - fuss - r * 1.05, width: 2 * r, height: 2.1 * r))
                p.addRect(CGRect(x: mitte - r * 0.16, y: boden - fuss - r * 1.5, width: r * 0.32, height: r * 0.6))
                p.addRect(CGRect(x: mitte - r * 0.04, y: boden - fuss - r * 1.9, width: r * 0.08, height: r * 0.5))
            }
            kuppel(x, m * 0.085, m * 0.33)
            kuppel(x - m * 0.125, m * 0.032, m * 0.31)
            kuppel(x + m * 0.125, m * 0.032, m * 0.31)
            p.addRect(CGRect(x: x - m * 0.17, y: boden - m * 0.29, width: m * 0.34, height: m * 0.29))
        }
    }

    private static func tor(x: CGFloat, _ boden: CGFloat, _ m: CGFloat) -> Path {
        Path { p in
            let b = m * 0.32
            for i in 0..<6 {
                p.addRect(CGRect(x: x - b / 2 + CGFloat(i) * (b - m * 0.026) / 5, y: boden - m * 0.15, width: m * 0.026, height: m * 0.15))
            }
            p.addRect(CGRect(x: x - b / 2 - m * 0.01, y: boden - m * 0.18, width: b + m * 0.02, height: m * 0.035))
            p.addRect(CGRect(x: x - b * 0.36, y: boden - m * 0.205, width: b * 0.72, height: m * 0.03))
            // Quadriga, nur angedeutet.
            p.addRect(CGRect(x: x - m * 0.035, y: boden - m * 0.235, width: m * 0.07, height: m * 0.032))
            p.addEllipse(in: CGRect(x: x - m * 0.011, y: boden - m * 0.262, width: m * 0.022, height: m * 0.034))
        }
    }

    /// Fester Samen: Die Stadt sieht bei jedem Zeichnen gleich aus.
    private struct Zufall: RandomNumberGenerator {
        var s: UInt64
        init(_ samen: UInt64) { s = samen &* 0x9E37_79B9_7F4A_7C15 }
        mutating func next() -> UInt64 {
            s ^= s << 13; s ^= s >> 7; s ^= s << 17
            return s
        }
    }
}
