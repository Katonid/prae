import SwiftUI

private func quelle(_ name: String) -> URL { URL(string: "https://katonid.github.io/prae/alpen-webcams/\(name).js")! }

extension Ort {
    static let berchtesgaden = Ort(
        id: "berchtesgaden",
        name: "Berchtesgaden & Salzburg",
        liste: quelle("berchtesgaden"),
        akzent: Color(hex: "#ffc08a"),
        aufAkzent: Color(hex: "#2d1706"),
        grund: Color(hex: "#0b1630"),
        himmel: [Color(hex: "#1d2f6b"), Color(hex: "#5a5596"), Color(hex: "#b87888")],
        silhouette: Watzmann.male,
        bewegt: Watzmann.wellen,
        land: "Alpen & Bodensee")

    static let wagrain = Ort(
        id: "wagrain",
        name: "Wagrain & Flachau",
        liste: quelle("wagrain"),
        akzent: Color(hex: "#a8ccff"),
        aufAkzent: Color(hex: "#081d3a"),
        grund: Color(hex: "#0d1734"),
        himmel: [Color(hex: "#1a2a62"), Color(hex: "#4560a8"), Color(hex: "#8f8fc4")],
        silhouette: Skiberg.male,
        bewegt: Skiberg.faehrt,
        land: "Alpen & Bodensee")
}

/// Schroffe Gipfel. Punkte in Anteilen von `m`, damit sie auf keinem Fenster gestaucht werden.
enum Fels {
    static func mass(_ g: CGSize) -> CGFloat { min(g.height * 0.5, g.width * 0.9) }

    /// Gezackter Grat über die ganze Breite; `samen` bestimmt den Verlauf.
    static func grat(_ c: inout GraphicsContext, _ g: CGSize, _ m: CGFloat, hoch: ClosedRange<CGFloat>, samen: Double, _ farbe: Color, schnee: Color? = nil) {
        func zufall(_ i: Int) -> CGFloat {
            let w = sin(Double(i) * 12.9898 + samen) * 43758.5453
            return CGFloat(w - w.rounded(.down))
        }
        let schritt = m * 0.13, anzahl = Int(g.width / schritt) + 3
        // Gipfel und Scharten wechseln sich ab.
        let p = (0..<anzahl).map { i -> CGPoint in
            let t = i.isMultiple(of: 2) ? 0.55 + 0.45 * zufall(i) : 0.45 * zufall(i)
            return CGPoint(x: (CGFloat(i) - 0.5 + 0.35 * (zufall(i + 99) - 0.5)) * schritt,
                           y: g.height - m * (hoch.lowerBound + (hoch.upperBound - hoch.lowerBound) * t))
        }
        c.fill(Path { w in
            w.addLines(p)
            w.addLine(to: CGPoint(x: g.width + schritt, y: g.height))
            w.addLine(to: CGPoint(x: -schritt, y: g.height))
        }, with: .color(farbe))
        guard let schnee else { return }
        var kappen = Path()
        for i in stride(from: 2, to: anzahl - 1, by: 2) { kappen.addPath(kappe(p[i - 1], p[i], p[i + 1], 0.5)) }
        c.fill(kappen, with: .color(schnee))
    }

    /// Schneefeld vom Gipfel `b` bis zum Anteil `t` der beiden Flanken, unten ausgefranst.
    static func kappe(_ a: CGPoint, _ b: CGPoint, _ d: CGPoint, _ t: CGFloat) -> Path {
        func auf(_ z: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: b.x + (z.x - b.x) * t, y: b.y + (z.y - b.y) * t) }
        let l = auf(a, t), r = auf(d, t * 0.8), tief = max(l.y, r.y) - b.y
        return Path { p in
            p.addLines([b, l, CGPoint(x: l.x + (b.x - l.x) * 0.45, y: b.y + tief * 0.62), CGPoint(x: l.x + (b.x - l.x) * 0.8, y: b.y + tief * 1.05),
                        CGPoint(x: b.x + (r.x - b.x) * 0.3, y: b.y + tief * 0.55), CGPoint(x: b.x + (r.x - b.x) * 0.6, y: b.y + tief * 0.9), r])
            p.closeSubpath()
        }
    }
}

/// Watzmann mit Frau und Kindern über dem Königssee, am Ufer St. Bartholomä.
private enum Watzmann {
    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), wasser = g.height - m * 0.20, x = g.width * 0.56
        Fels.grat(&c, g, m, hoch: 0.34...0.58, samen: 4.2, Color(hex: "#5b5590").opacity(0.5))
        func p(_ dx: CGFloat, _ h: CGFloat) -> CGPoint { CGPoint(x: x + dx * m, y: wasser - h * m) }
        let umriss = [p(-1.00, 0.02), p(-0.72, 0.20), p(-0.60, 0.33), p(-0.50, 0.44), p(-0.43, 0.56), p(-0.36, 0.45),
                      p(-0.31, 0.38), p(-0.28, 0.42), p(-0.245, 0.355), p(-0.21, 0.405), p(-0.175, 0.35), p(-0.14, 0.40), p(-0.11, 0.37),
                      p(-0.04, 0.52), p(0.02, 0.66), p(0.06, 0.74), p(0.10, 0.70), p(0.15, 0.755), p(0.20, 0.70), p(0.25, 0.71),
                      p(0.34, 0.56), p(0.46, 0.43), p(0.58, 0.34), p(0.76, 0.20), p(1.05, 0.02)]
        c.fill(Path { w in w.addLines(umriss); w.closeSubpath() },
               with: .linearGradient(Gradient(colors: [Color(hex: "#4a4a86"), Color(hex: "#1d2654")]), startPoint: p(0, 0.75), endPoint: p(0, 0.05)))
        var schnee = Path()
        schnee.addPath(Fels.kappe(p(-0.50, 0.44), p(-0.43, 0.56), p(-0.36, 0.45), 1))
        schnee.addPath(Path { w in
            w.addLines([p(0.06, 0.74), p(0.02, 0.66), p(-0.04, 0.52), p(0.00, 0.55), p(0.02, 0.47), p(0.06, 0.58), p(0.09, 0.43), p(0.13, 0.60),
                        p(0.17, 0.48), p(0.20, 0.58), p(0.25, 0.47), p(0.29, 0.53), p(0.34, 0.56), p(0.25, 0.71), p(0.20, 0.70), p(0.15, 0.755), p(0.10, 0.70)])
            w.closeSubpath()
        })
        c.fill(schnee, with: .color(Color(hex: "#f2dfe4").opacity(0.55)))
        // Die „Kinder“ tragen nur einen Tupfer.
        for dx in [-0.28, -0.21, -0.14] as [CGFloat] {
            let h: CGFloat = dx < -0.25 ? 0.42 : dx < -0.18 ? 0.405 : 0.40
            c.fill(Fels.kappe(p(dx - 0.03, h - 0.06), p(dx, h), p(dx + 0.03, h - 0.06), 0.7), with: .color(Color(hex: "#f2dfe4").opacity(0.42)))
        }
        // Bewaldete Ufer
        Berge.kette(&c, g, m, [0.40, 0.34, 0.27, 0.235, 0.225, 0.25, 0.33, 0.42], Color(hex: "#151f48"))
        kirche(&c, x: g.width * 0.36, wasser + m * 0.005, m)
    }

    /// Rote Zwiebelkuppeln von St. Bartholomä.
    private static func kirche(_ c: inout GraphicsContext, x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        let wand = GraphicsContext.Shading.color(Color(hex: "#d9c4c4").opacity(0.78)), rot = GraphicsContext.Shading.color(Color(hex: "#a8484a"))
        c.fill(Path { p in
            p.addRect(CGRect(x: x - m * 0.10, y: y - m * 0.055, width: m * 0.20, height: m * 0.055))
            p.addRect(CGRect(x: x - m * 0.085, y: y - m * 0.115, width: m * 0.030, height: m * 0.115))
            p.addRect(CGRect(x: x + m * 0.040, y: y - m * 0.095, width: m * 0.030, height: m * 0.095))
        }, with: wand)
        c.fill(Path { p in
            p.addLines([CGPoint(x: x - m * 0.055, y: y - m * 0.055), CGPoint(x: x - m * 0.045, y: y - m * 0.085), CGPoint(x: x + m * 0.035, y: y - m * 0.085), CGPoint(x: x + m * 0.045, y: y - m * 0.055)])
            p.closeSubpath()
            p.addEllipse(in: CGRect(x: x + m * 0.065, y: y - m * 0.078, width: m * 0.05, height: m * 0.045))
            for (t, h) in [(x - m * 0.070, y - m * 0.115), (x + m * 0.055, y - m * 0.095)] {
                p.move(to: CGPoint(x: t - m * 0.018, y: h))
                p.addCurve(to: CGPoint(x: t, y: h - m * 0.050), control1: CGPoint(x: t - m * 0.032, y: h - m * 0.026), control2: CGPoint(x: t - m * 0.004, y: h - m * 0.030))
                p.addCurve(to: CGPoint(x: t + m * 0.018, y: h), control1: CGPoint(x: t + m * 0.004, y: h - m * 0.030), control2: CGPoint(x: t + m * 0.032, y: h - m * 0.026))
                p.closeSubpath()
            }
        }, with: rot)
        var fenster = Path()
        for i in 0..<5 { fenster.addRect(CGRect(x: x - m * 0.045 + CGFloat(i) * m * 0.018, y: y - m * 0.038, width: m * 0.007, height: m * 0.018)) }
        c.fill(fenster, with: .color(Color(hex: "#ffcf87")))
    }

    static func wellen(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), wasser = g.height - m * 0.20
        Kueste.welle(&c, g, oben: wasser, hub: m * 0.004, laenge: m * 0.5, zeit * 0.04, Color(hex: "#34467f"))
        boot(&c, x: -m * 0.2 + (g.width + m * 0.4) * (zeit / 170).truncatingRemainder(dividingBy: 1), wasser + m * 0.055 + m * 0.002 * sin(zeit), m)
        Kueste.welle(&c, g, oben: wasser + m * 0.065, hub: m * 0.007, laenge: m * 0.8, 1.3 - zeit * 0.05, Color(hex: "#1d2c5e"))
        Kueste.welle(&c, g, oben: wasser + m * 0.135, hub: m * 0.010, laenge: m * 1.1, 0.4 + zeit * 0.07, Color(hex: "#0b1630"))
    }

    /// Flaches Elektroboot mit Fensterreihe.
    private static func boot(_ c: inout GraphicsContext, x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        c.fill(Path(roundedRect: CGRect(x: x - m * 0.085, y: y - m * 0.042, width: m * 0.155, height: m * 0.034), cornerRadius: m * 0.006), with: .color(Color(hex: "#6a4438")))
        var fenster = Path()
        for i in 0..<7 { fenster.addRect(CGRect(x: x - m * 0.077 + CGFloat(i) * m * 0.0205, y: y - m * 0.034, width: m * 0.014, height: m * 0.015)) }
        c.fill(fenster, with: .color(Color(hex: "#ffd9a0").opacity(0.85)))
        c.fill(Path { p in
            p.addLines([CGPoint(x: x - m * 0.10, y: y - m * 0.012), CGPoint(x: x + m * 0.12, y: y - m * 0.018), CGPoint(x: x + m * 0.095, y: y + m * 0.014), CGPoint(x: x - m * 0.09, y: y + m * 0.014)])
            p.closeSubpath()
        }, with: .color(Color(hex: "#3a2632")))
    }
}

/// Verschneite Gipfel, darüber die Gondelbahn; es schneit.
private enum Skiberg {
    private static func seil(_ g: CGSize, _ m: CGFloat, _ t: CGFloat) -> CGPoint {
        // Von links unten nach rechts oben, mit leichtem Durchhang.
        CGPoint(x: g.width * (-0.05 + 1.10 * t), y: g.height - m * (0.34 + 0.38 * t - 0.16 * t * (1 - t)))
    }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g)
        Fels.grat(&c, g, m, hoch: 0.50...0.86, samen: 1.7, Color(hex: "#4d5c9c").opacity(0.65), schnee: Color(hex: "#e6ecff").opacity(0.42))
        Fels.grat(&c, g, m, hoch: 0.30...0.56, samen: 8.9, Color(hex: "#2c3a74"), schnee: Color(hex: "#dfe8ff").opacity(0.40))
        // Pistenhänge
        Berge.kette(&c, g, m, [0.20, 0.25, 0.33, 0.38, 0.36, 0.42, 0.50], Color(hex: "#8ea4d8"))
        Berge.kette(&c, g, m, [0.24, 0.19, 0.21, 0.26, 0.25, 0.28, 0.33], Color(hex: "#5f78b6"))
        var wald = Path()
        for i in 0..<Int(g.width / (m * 0.05)) + 1 {
            let w = CGFloat(abs(sin(Double(i) * 7.31))), x = (CGFloat(i) + w * 0.6) * m * 0.05
            guard sin(Double(i) * 0.55) > -0.25 else { continue }
            let h = m * (0.07 + 0.06 * w), fuss = g.height - m * (0.09 + 0.05 * CGFloat(sin(Double(i) * 0.31)))
            for stufe in 0..<3 {
                let s = CGFloat(stufe), b = h * (0.13 + 0.07 * s)
                wald.addLines([CGPoint(x: x, y: fuss - h * (1 - 0.24 * s)), CGPoint(x: x - b, y: fuss - h * (0.58 - 0.27 * s)), CGPoint(x: x + b, y: fuss - h * (0.58 - 0.27 * s))])
                wald.closeSubpath()
            }
        }
        c.fill(wald, with: .color(Color(hex: "#1a2752")))
        Berge.kette(&c, g, m, [0.10, 0.13, 0.09, 0.12, 0.08, 0.11, 0.13], Color(hex: "#0d1734"))
        let dunkel = GraphicsContext.Shading.color(Color(hex: "#16214a"))
        for t in [0.22, 0.52, 0.82] as [CGFloat] {
            let k = seil(g, m, t)
            c.fill(Path { p in
                p.addLines([CGPoint(x: k.x - m * 0.006, y: k.y), CGPoint(x: k.x + m * 0.006, y: k.y), CGPoint(x: k.x + m * 0.013, y: g.height - m * 0.06), CGPoint(x: k.x - m * 0.013, y: g.height - m * 0.06)])
                p.closeSubpath()
                p.addRect(CGRect(x: k.x - m * 0.035, y: k.y - m * 0.004, width: m * 0.07, height: m * 0.010))
            }, with: dunkel)
        }
        c.stroke(Path { p in p.addLines(stride(from: CGFloat(0), through: 1, by: 0.02).map { seil(g, m, $0) }) },
                 with: .color(Color(hex: "#131d42").opacity(0.9)), lineWidth: max(1, m * 0.004))
    }

    static func faehrt(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), anzahl = max(3, Int(g.width / (m * 0.42)))
        for i in 0..<anzahl {
            let t = CGFloat((zeit / 95 + Double(i) / Double(anzahl)).truncatingRemainder(dividingBy: 1)), k = seil(g, m, t)
            let pendel = m * 0.003 * CGFloat(sin(zeit * 1.3 + Double(i)))
            c.stroke(Path { p in p.move(to: k); p.addLine(to: CGPoint(x: k.x + pendel, y: k.y + m * 0.035)) }, with: .color(Color(hex: "#131d42")), lineWidth: max(1, m * 0.005))
            let kabine = CGRect(x: k.x + pendel - m * 0.030, y: k.y + m * 0.033, width: m * 0.060, height: m * 0.062)
            c.fill(Path(roundedRect: kabine, cornerRadius: m * 0.014), with: .color(Color(hex: i.isMultiple(of: 2) ? "#c8505a" : "#e0e6f8")))
            c.fill(Path(roundedRect: CGRect(x: kabine.minX + m * 0.007, y: kabine.minY + m * 0.010, width: m * 0.046, height: m * 0.026), cornerRadius: m * 0.006), with: .color(Color(hex: "#ffdca0").opacity(0.9)))
        }
        var nah = Path(), fern = Path()
        for i in 0..<110 {
            func zufall(_ a: Double) -> Double { let w = sin(Double(i) * a) * 43758.5453; return w - w.rounded(.down) }
            let vorn = i.isMultiple(of: 3), tempo = (vorn ? 0.055 : 0.032) * (0.8 + 0.4 * zufall(3.7))
            let y = (zufall(78.2) + zeit * tempo).truncatingRemainder(dividingBy: 1)
            let x = zufall(12.9) + 0.012 * sin(zeit * 0.6 + Double(i))
            let r = vorn ? 1.9 : 1.1
            let punkt = CGRect(x: g.width * x - r, y: g.height * y - r, width: 2 * r, height: 2 * r)
            if vorn { nah.addEllipse(in: punkt) } else { fern.addEllipse(in: punkt) }
        }
        c.fill(fern, with: .color(.white.opacity(0.30)))
        c.fill(nah, with: .color(.white.opacity(0.50)))
    }
}
