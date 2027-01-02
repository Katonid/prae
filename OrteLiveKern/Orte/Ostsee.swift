import SwiftUI

extension Ort {
    static let ostsee = Ort(
        id: "ostsee",
        name: "Ostsee",
        liste: URL(string: "https://katonid.github.io/prae/ostsee-webcams/kameras.js")!,
        akzent: Color(hex: "#ffc470"),
        aufAkzent: Color(hex: "#2a1a04"),
        grund: Color(hex: "#071a30"),
        himmel: [Color(hex: "#12305f"), Color(hex: "#2f5a8a"), Color(hex: "#8a6a78")],
        silhouette: Kueste.male,
        bewegt: Kueste.wellen,
        land: "Küste")
}

/// Fehmarnsundbrücke und Leuchtturm über der See. Maß ist die Höhe, damit auf
/// dem schmalen iPhone nichts gestaucht wird.
enum Kueste {
    static func mass(_ g: CGSize) -> (m: CGFloat, wasser: CGFloat) {
        let m = min(g.height * 0.5, g.width * 0.9)
        return (m, g.height - m * 0.34)
    }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let (m, wasser) = mass(g)
        bruecke(&c, g, wasser, m)
        leuchtturm(&c, x: g.width * 0.84, wasser, m)
    }

    static func wellen(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let (m, wasser) = mass(g)
        welle(&c, g, oben: wasser - m * 0.01, hub: m * 0.010, laenge: m * 0.55, zeit * 0.05, Color(hex: "#1b4674"))
        welle(&c, g, oben: wasser + m * 0.09, hub: m * 0.016, laenge: m * 0.80, 1.7 - zeit * 0.07, Color(hex: "#12345c"))
        welle(&c, g, oben: wasser + m * 0.20, hub: m * 0.022, laenge: m * 1.15, 0.6 + zeit * 0.09, Color(hex: "#071a30"))
    }

    private static func bruecke(_ c: inout GraphicsContext, _ g: CGSize, _ wasser: CGFloat, _ m: CGFloat) {
        let farbe = GraphicsContext.Shading.color(Color(hex: "#16345c"))
        let bahn = wasser - m * 0.17, mitte = g.width * 0.40, halb = m * 0.36, hoch = m * 0.25
        var fest = Path()
        fest.addRect(CGRect(x: 0, y: bahn, width: g.width, height: m * 0.022))
        for seite in [-1.0, 1.0] {
            var x = mitte + seite * halb
            while x > -m * 0.1, x < g.width + m * 0.1 {
                fest.addRect(CGRect(x: x - m * 0.009, y: bahn, width: m * 0.018, height: m * 0.2))
                x += seite * m * 0.17
            }
        }
        c.fill(fest, with: farbe)
        func bogen(_ t: CGFloat) -> CGPoint { CGPoint(x: mitte + t * halb, y: bahn - hoch * (1 - t * t)) }
        var rund = Path()
        rund.addLines(stride(from: -1.0, through: 1.0, by: 0.04).map { bogen($0) })
        c.stroke(rund, with: farbe, style: StrokeStyle(lineWidth: m * 0.017, lineCap: .round))
        // Die Hänger kreuzen sich schräg, daran erkennt man den „Kleiderbügel“.
        var seile = Path()
        for t in stride(from: -0.85, through: 0.85, by: 0.17) {
            for s in [-0.16, 0.16] where abs(t + s) < 1 {
                seile.move(to: bogen(t))
                seile.addLine(to: CGPoint(x: mitte + (t + s) * halb, y: bahn))
            }
        }
        c.stroke(seile, with: farbe, lineWidth: max(0.7, m * 0.0035))
    }

    static func leuchtturm(_ c: inout GraphicsContext, x: CGFloat, _ wasser: CGFloat, _ m: CGFloat) {
        let fuss = wasser + m * 0.03, kopf = wasser - m * 0.52
        let dunkel = GraphicsContext.Shading.color(Color(hex: "#0e2746"))
        func breite(_ y: CGFloat) -> CGFloat { m * (0.026 + 0.022 * (y - kopf) / (fuss - kopf)) }
        func stueck(_ a: CGFloat, _ b: CGFloat) -> Path {
            Path { p in
                p.addLines([CGPoint(x: x - breite(a), y: a), CGPoint(x: x + breite(a), y: a),
                            CGPoint(x: x + breite(b), y: b), CGPoint(x: x - breite(b), y: b)])
                p.closeSubpath()
            }
        }
        let licht = CGPoint(x: x, y: kopf - m * 0.032)
        for seite in [-1.0, 1.0] {
            let strahl = Path { p in
                p.move(to: licht)
                p.addLine(to: CGPoint(x: x + seite * m * 0.9, y: licht.y - m * 0.11))
                p.addLine(to: CGPoint(x: x + seite * m * 0.9, y: licht.y + m * 0.05))
                p.closeSubpath()
            }
            c.fill(strahl, with: .linearGradient(Gradient(colors: [Color(hex: "#ffd890").opacity(0.34), .clear]),
                                                 startPoint: licht, endPoint: CGPoint(x: x + seite * m * 0.9, y: licht.y)))
        }
        c.fill(stueck(kopf, fuss), with: dunkel)
        for i in [1.0, 3.0] {
            let h = (fuss - kopf) / 5
            c.fill(stueck(kopf + i * h, kopf + (i + 1) * h), with: .color(Color(hex: "#7c3a48").opacity(0.75)))
        }
        c.fill(Path(CGRect(x: x - m * 0.04, y: kopf - m * 0.006, width: m * 0.08, height: m * 0.012)), with: dunkel)
        c.fill(Path(CGRect(x: x - m * 0.019, y: kopf - m * 0.054, width: m * 0.038, height: m * 0.048)), with: .color(Color(hex: "#ffd890")))
        c.fill(Path { p in
            p.addArc(center: CGPoint(x: x, y: kopf - m * 0.052), radius: m * 0.027, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            p.closeSubpath()
        }, with: dunkel)
    }

    static func welle(_ c: inout GraphicsContext, _ g: CGSize, oben: CGFloat, hub: CGFloat, laenge: CGFloat, _ versatz: Double, _ farbe: Color) {
        let p = Path { p in
            p.move(to: CGPoint(x: 0, y: g.height))
            for x in stride(from: 0, through: g.width + 6, by: 6) {
                let w = x / laenge * 2 * .pi
                p.addLine(to: CGPoint(x: x, y: oben + hub * (sin(w + versatz * 2 * .pi) + 0.4 * sin(w * 2.3 - versatz * 4.1))))
            }
            p.addLine(to: CGPoint(x: g.width + 6, y: g.height))
            p.closeSubpath()
        }
        c.fill(p, with: .color(farbe))
    }
}
