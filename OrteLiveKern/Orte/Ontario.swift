import SwiftUI

private func quelle(_ name: String) -> URL { URL(string: "https://katonid.github.io/prae/ontario-webcams/\(name).js")! }
private let osten = TimeZone(identifier: "America/Toronto")

extension Ort {
    static let toronto = Ort(
        id: "toronto",
        name: "Toronto",
        liste: quelle("toronto"),
        akzent: Color(hex: "#ff9f8c"),
        aufAkzent: Color(hex: "#2d0f0a"),
        grund: Color(hex: "#0d1230"),
        himmel: [Color(hex: "#1b2a6b"), Color(hex: "#4a3d8c"), Color(hex: "#9a5478")],
        silhouette: CNTower.male,
        bewegt: CNTower.wellen,
        zeitzone: osten,
        land: "Kanada")

    static let niagara = Ort(
        id: "niagara",
        name: "Niagarafälle",
        liste: quelle("niagara"),
        akzent: Color(hex: "#9fd4ff"),
        aufAkzent: Color(hex: "#06203a"),
        grund: Color(hex: "#081a34"),
        himmel: [Color(hex: "#16306b"), Color(hex: "#3f5fa3"), Color(hex: "#7c86b8")],
        silhouette: Wasserfall.male,
        bewegt: Wasserfall.faellt,
        zeitzone: osten,
        land: "Kanada")

    static let kingston = Ort(
        id: "kingston",
        name: "Kingston & Picton",
        liste: quelle("kingston"),
        akzent: Color(hex: "#ffcf87"),
        aufAkzent: Color(hex: "#2c1b04"),
        grund: Color(hex: "#0a1b38"),
        himmel: [Color(hex: "#1a2f66"), Color(hex: "#4f5590"), Color(hex: "#a8708a")],
        silhouette: Seeufer.male,
        bewegt: Seeufer.wellen,
        zeitzone: osten,
        land: "Kanada")

    static let ottawa = Ort(
        id: "ottawa",
        name: "Ottawa & Gatineau",
        liste: quelle("ottawa"),
        akzent: Color(hex: "#ffa08a"),
        aufAkzent: Color(hex: "#30100a"),
        grund: Color(hex: "#15122c"),
        himmel: [Color(hex: "#2a2a68"), Color(hex: "#5f3f78"), Color(hex: "#a4586a")],
        silhouette: Parlament.male,
        bewegt: Parlament.wellen,
        zeitzone: osten,
        land: "Kanada")
}

/// Maß ist die Höhe, damit auf dem schmalen iPhone nichts gestaucht wird.
private func mass(_ g: CGSize) -> CGFloat { min(g.height * 0.5, g.width * 0.9) }

private extension Path {
    mutating func vieleck(_ p: [(CGFloat, CGFloat)]) {
        addLines(p.map { CGPoint(x: $0.0, y: $0.1) })
        closeSubpath()
    }
}

/// Toronto vom See: Hochhäuser, davor CN Tower und Stadionkuppel.
private enum CNTower {
    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = mass(g), boden = g.height - m * 0.10
        Skyline.haeuser(&c, g, boden, m, hoch: 0.26...0.52, Color(hex: "#2c2a63").opacity(0.75), samen: 33, licht: 0.12)
        let dunkel = GraphicsContext.Shading.color(Color(hex: "#1a1846")), x = g.width * 0.66
        c.fill(Path { p in
            p.vieleck([(x - m * 0.030, boden), (x - m * 0.009, boden - m * 0.62), (x + m * 0.009, boden - m * 0.62), (x + m * 0.030, boden)])
            // Aussichtskorb
            p.vieleck([(x - m * 0.020, boden - m * 0.595), (x - m * 0.046, boden - m * 0.625), (x - m * 0.046, boden - m * 0.645),
                       (x - m * 0.030, boden - m * 0.672), (x + m * 0.030, boden - m * 0.672), (x + m * 0.046, boden - m * 0.645),
                       (x + m * 0.046, boden - m * 0.625), (x + m * 0.020, boden - m * 0.595)])
            p.addRect(CGRect(x: x - m * 0.008, y: boden - m * 0.79, width: m * 0.016, height: m * 0.13))
            p.addEllipse(in: CGRect(x: x - m * 0.015, y: boden - m * 0.795, width: m * 0.030, height: m * 0.022))
            p.addRect(CGRect(x: x - m * 0.003, y: boden - m, width: m * 0.006, height: m * 0.22))
        }, with: dunkel)
        c.fill(Path(CGRect(x: x - m * 0.043, y: boden - m * 0.640, width: m * 0.086, height: m * 0.007)), with: .color(Color(hex: "#ff6a5c").opacity(0.9)))
        c.fill(Path(ellipseIn: CGRect(x: x - m * 0.006, y: boden - m * 1.005, width: m * 0.012, height: m * 0.012)), with: .color(Color(hex: "#ff6a5c")))
        let kuppel = CGRect(x: x + m * 0.05, y: boden - m * 0.17, width: m * 0.30, height: m * 0.20)
        c.fill(Path(ellipseIn: kuppel), with: .color(Color(hex: "#242057")))
        Skyline.haeuser(&c, g, boden, m, hoch: 0.06...0.20, Color(hex: "#15133a"), samen: 58, licht: 0.22)
        c.fill(Path(CGRect(x: 0, y: boden - 1, width: g.width, height: g.height - boden + 1)), with: .color(Color(hex: "#15133a")))
    }

    static func wellen(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = mass(g)
        Kueste.welle(&c, g, oben: g.height - m * 0.095, hub: m * 0.007, laenge: m * 0.5, zeit * 0.05, Color(hex: "#1c2358"))
        Kueste.welle(&c, g, oben: g.height - m * 0.050, hub: m * 0.010, laenge: m * 0.8, 1.2 - zeit * 0.07, Color(hex: "#0d1230"))
    }
}

/// Hufeisenfall: Felsen links und rechts, dazwischen stürzt das Wasser in die Gischt.
private enum Wasserfall {
    private static func kante(_ g: CGSize, _ m: CGFloat, _ t: CGFloat) -> CGPoint {
        // t von -1 bis 1, in der Mitte liegt die Kante weiter hinten, also höher.
        let breit = min(g.width * 0.42, m * 0.95)
        return CGPoint(x: g.width * 0.5 + t * breit, y: g.height - m * (0.60 - 0.10 * t * t))
    }
    private static func fuss(_ g: CGSize, _ m: CGFloat, _ t: CGFloat) -> CGPoint {
        let k = kante(g, m, t)
        return CGPoint(x: k.x, y: g.height - m * (0.20 - 0.06 * t * t))
    }
    private static let schritte = stride(from: CGFloat(-1), through: 1, by: 0.05)

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = mass(g), l = kante(g, m, -1), r = kante(g, m, 1)
        // Der Fluss oberhalb
        c.fill(Path { p in
            p.move(to: CGPoint(x: 0, y: l.y - m * 0.16))
            p.addLine(to: CGPoint(x: g.width, y: r.y - m * 0.16))
            p.addLine(to: CGPoint(x: g.width, y: r.y))
            for t in schritte.reversed() { p.addLine(to: kante(g, m, t)) }
            p.addLine(to: CGPoint(x: 0, y: l.y))
        }, with: .linearGradient(Gradient(colors: [Color(hex: "#5f78b4").opacity(0.5), Color(hex: "#8fb4e6").opacity(0.55)]),
                                 startPoint: CGPoint(x: 0, y: l.y - m * 0.2), endPoint: CGPoint(x: 0, y: l.y)))
        c.fill(Path { p in
            for (i, t) in schritte.enumerated() { i == 0 ? p.move(to: kante(g, m, t)) : p.addLine(to: kante(g, m, t)) }
            p.addLine(to: CGPoint(x: r.x, y: g.height))
            p.addLine(to: CGPoint(x: l.x, y: g.height))
        }, with: .linearGradient(Gradient(colors: [Color(hex: "#a9d0f7"), Color(hex: "#5585c8"), Color(hex: "#1a3c78")]),
                                 startPoint: CGPoint(x: 0, y: g.height - m * 0.6), endPoint: CGPoint(x: 0, y: g.height - m * 0.1)))
        c.fill(Path { p in
            p.vieleck([(0, l.y - m * 0.02), (l.x * 0.7, l.y - m * 0.03), (l.x + m * 0.02, l.y + m * 0.01), (l.x + m * 0.05, l.y + m * 0.22), (l.x + m * 0.03, g.height), (0, g.height)])
            p.vieleck([(g.width, r.y - m * 0.04), (r.x + (g.width - r.x) * 0.4, r.y - m * 0.03), (r.x - m * 0.02, r.y + m * 0.01), (r.x - m * 0.04, r.y + m * 0.20), (r.x - m * 0.02, g.height), (g.width, g.height)])
        }, with: .color(Color(hex: "#0c1f40")))
    }

    static func faellt(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = mass(g)
        var hell = Path()
        for i in 0..<46 {
            let t = -0.93 + 1.86 * CGFloat(i) / 45, o = kante(g, m, t), u = fuss(g, m, t)
            let hoehe = u.y - o.y, lauf = (zeit * (0.30 + 0.05 * Double(i * i % 5)) + Double(i * i) * 0.371).truncatingRemainder(dividingBy: 1)
            for k in 0..<2 {
                let a = (lauf + Double(k) * 0.5).truncatingRemainder(dividingBy: 1)
                let y = o.y + hoehe * a
                hell.move(to: CGPoint(x: o.x, y: y))
                hell.addLine(to: CGPoint(x: o.x, y: min(u.y, y + hoehe * 0.22)))
            }
        }
        c.stroke(hell, with: .color(.white.opacity(0.14)), style: StrokeStyle(lineWidth: m * 0.014, lineCap: .round))
        c.drawLayer { nebel in
            nebel.addFilter(.blur(radius: m * 0.035))
            for i in 0..<9 {
                let t = -0.9 + 1.8 * CGFloat(i) / 8, u = fuss(g, m, t)
                let steigt = CGFloat(sin(zeit * 0.5 + Double(i) * 1.9)) * m * 0.03, r = m * (0.10 + 0.03 * CGFloat(i % 3))
                nebel.fill(Path(ellipseIn: CGRect(x: u.x - r * 1.3, y: u.y - r - steigt, width: r * 2.6, height: r * 2)), with: .color(Color(hex: "#dbeaff").opacity(0.26)))
            }
        }
        Kueste.welle(&c, g, oben: g.height - m * 0.10, hub: m * 0.010, laenge: m * 0.6, zeit * 0.08, Color(hex: "#12305f"))
        Kueste.welle(&c, g, oben: g.height - m * 0.045, hub: m * 0.012, laenge: m * 0.9, 0.7 - zeit * 0.10, Color(hex: "#081a34"))
    }
}

/// Ontariosee: Martello-Turm und Rathauskuppel von Kingston, Leuchtturm und Segelboote.
private enum Seeufer {
    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let (m, wasser) = Kueste.mass(g)
        let land = Color(hex: "#1b2c58")
        c.fill(Path { p in
            p.move(to: CGPoint(x: 0, y: wasser + m * 0.05))
            p.addLine(to: CGPoint(x: 0, y: wasser - m * 0.07))
            p.addQuadCurve(to: CGPoint(x: g.width * 0.62, y: wasser + m * 0.02), control: CGPoint(x: g.width * 0.36, y: wasser - m * 0.09))
            p.addLine(to: CGPoint(x: g.width * 0.62, y: wasser + m * 0.05))
        }, with: .color(land))
        let x = g.width * 0.36, y = wasser - m * 0.04
        c.fill(Path { p in   // Rathaus
            p.addRect(CGRect(x: x - m * 0.20, y: y - m * 0.11, width: m * 0.40, height: m * 0.14))
            p.addRect(CGRect(x: x - m * 0.055, y: y - m * 0.20, width: m * 0.11, height: m * 0.10))
            p.addEllipse(in: CGRect(x: x - m * 0.060, y: y - m * 0.265, width: m * 0.12, height: m * 0.14))
            p.addRect(CGRect(x: x - m * 0.012, y: y - m * 0.31, width: m * 0.024, height: m * 0.06))
            p.addRect(CGRect(x: x - m * 0.002, y: y - m * 0.36, width: m * 0.004, height: m * 0.06))
        }, with: .color(Color(hex: "#16264e")))
        var fenster = Path()
        for i in 0..<9 { fenster.addRect(CGRect(x: x - m * 0.18 + CGFloat(i) * m * 0.0425, y: y - m * 0.075, width: m * 0.013, height: m * 0.028)) }
        c.fill(fenster, with: .color(Color(hex: "#ffcf87").opacity(0.6)))
        let t = g.width * 0.12
        c.fill(Path { p in   // Martello-Turm
            p.vieleck([(t - m * 0.085, wasser + m * 0.03), (t - m * 0.072, wasser - m * 0.13), (t + m * 0.072, wasser - m * 0.13), (t + m * 0.085, wasser + m * 0.03)])
            p.vieleck([(t - m * 0.088, wasser - m * 0.13), (t, wasser - m * 0.215), (t + m * 0.088, wasser - m * 0.13)])
        }, with: .color(Color(hex: "#122044")))
        Kueste.leuchtturm(&c, x: g.width * 0.86, wasser, m)
    }

    static func wellen(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let (m, wasser) = Kueste.mass(g)
        Kueste.welle(&c, g, oben: wasser - m * 0.01, hub: m * 0.008, laenge: m * 0.55, zeit * 0.05, Color(hex: "#2a4478"))
        boot(&c, x: lauf(zeit, 190, g, m), wasser + m * 0.05 + m * 0.005 * sin(zeit * 1.1), m * 0.15)
        Kueste.welle(&c, g, oben: wasser + m * 0.07, hub: m * 0.014, laenge: m * 0.80, 1.7 - zeit * 0.07, Color(hex: "#1b3162"))
        boot(&c, x: g.width - lauf(zeit + 60, 150, g, m), wasser + m * 0.17 + m * 0.008 * sin(zeit * 0.9), m * 0.22)
        Kueste.welle(&c, g, oben: wasser + m * 0.20, hub: m * 0.020, laenge: m * 1.15, 0.6 + zeit * 0.09, Color(hex: "#0a1b38"))
    }

    /// Überquert das Fenster in `dauer` Sekunden.
    private static func lauf(_ zeit: TimeInterval, _ dauer: Double, _ g: CGSize, _ m: CGFloat) -> CGFloat {
        -m * 0.2 + (g.width + m * 0.4) * (zeit / dauer).truncatingRemainder(dividingBy: 1)
    }

    private static func boot(_ c: inout GraphicsContext, x: CGFloat, _ y: CGFloat, _ h: CGFloat) {
        c.fill(Path { p in
            p.vieleck([(x - h * 0.02, y - h * 0.12), (x - h * 0.02, y - h), (x - h * 0.42, y - h * 0.14)])
            p.vieleck([(x + h * 0.03, y - h * 0.12), (x + h * 0.03, y - h * 0.86), (x + h * 0.32, y - h * 0.14)])
        }, with: .color(Color(hex: "#f3dcc8").opacity(0.62)))
        c.fill(Path { p in p.vieleck([(x - h * 0.42, y - h * 0.09), (x + h * 0.40, y - h * 0.09), (x + h * 0.27, y + h * 0.06), (x - h * 0.30, y + h * 0.06)]) },
               with: .color(Color(hex: "#101d3e")))
    }
}

/// Parlamentshügel mit Peace Tower über dem Ottawa, dahinter die Gatineau-Hügel.
private enum Parlament {
    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = mass(g), boden = g.height - m * 0.24, x = g.width * 0.62
        Berge.kette(&c, g, m, [0.40, 0.47, 0.43, 0.50, 0.42, 0.46, 0.39], Color(hex: "#3a2b5c").opacity(0.55))
        Berge.kette(&c, g, m, [0.20, 0.22, 0.25, 0.28, 0.28, 0.26, 0.22], Color(hex: "#211a40"))
        let stein = GraphicsContext.Shading.color(Color(hex: "#2a2150")), turm = GraphicsContext.Shading.color(Color(hex: "#1b1539"))
        let kupfer = GraphicsContext.Shading.color(Color(hex: "#4a3a72"))
        func dach(_ mitte: CGFloat, _ halb: CGFloat, _ fuss: CGFloat, _ hoch: CGFloat) -> Path {
            Path { p in p.vieleck([(mitte - halb, fuss), (mitte - halb * 0.55, fuss - hoch), (mitte + halb * 0.55, fuss - hoch), (mitte + halb, fuss)]) }
        }
        let halb = m * 0.36
        c.fill(Path(CGRect(x: x - halb, y: boden - m * 0.17, width: halb * 2, height: m * 0.20)), with: stein)
        c.fill(dach(x - halb * 0.52, halb * 0.46, boden - m * 0.17, m * 0.055), with: kupfer)
        c.fill(dach(x + halb * 0.52, halb * 0.46, boden - m * 0.17, m * 0.055), with: kupfer)
        for s in [-1.0, 1.0] {
            let e = x + s * halb
            c.fill(Path(CGRect(x: e - m * 0.045, y: boden - m * 0.21, width: m * 0.09, height: m * 0.24)), with: stein)
            c.fill(dach(e, m * 0.055, boden - m * 0.21, m * 0.09), with: kupfer)
        }
        var fenster = Path()
        for zeile in 0..<2 { for i in 0..<20 where abs(CGFloat(i) - 9.5) > 1.6 {
            fenster.addRect(CGRect(x: x - halb * 0.86 + CGFloat(i) * halb * 1.72 / 19 - m * 0.005, y: boden - m * (0.135 - 0.065 * CGFloat(zeile)), width: m * 0.010, height: m * 0.030))
        } }
        c.fill(fenster, with: .color(Color(hex: "#ffc98f").opacity(0.55)))
        c.fill(Path { p in   // Peace Tower
            p.addRect(CGRect(x: x - m * 0.038, y: boden - m * 0.50, width: m * 0.076, height: m * 0.53))
            p.vieleck([(x - m * 0.050, boden - m * 0.50), (x - m * 0.044, boden - m * 0.545), (x + m * 0.044, boden - m * 0.545), (x + m * 0.050, boden - m * 0.50)])
        }, with: turm)
        c.fill(Path { p in p.vieleck([(x - m * 0.040, boden - m * 0.545), (x - m * 0.006, boden - m * 0.68), (x + m * 0.006, boden - m * 0.68), (x + m * 0.040, boden - m * 0.545)]) }, with: kupfer)
        c.fill(Path(ellipseIn: CGRect(x: x - m * 0.025, y: boden - m * 0.485, width: m * 0.05, height: m * 0.05)), with: .color(Color(hex: "#ffe0b0").opacity(0.9)))
        c.fill(Path(CGRect(x: x - m * 0.002, y: boden - m * 0.77, width: m * 0.004, height: m * 0.10)), with: turm)
        c.fill(Path(CGRect(x: x + m * 0.002, y: boden - m * 0.768, width: m * 0.052, height: m * 0.028)), with: .color(Color(hex: "#e8594f")))
    }

    static func wellen(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = mass(g)
        Kueste.welle(&c, g, oben: g.height - m * 0.13, hub: m * 0.007, laenge: m * 0.5, zeit * 0.05, Color(hex: "#2f2a5c"))
        Kueste.welle(&c, g, oben: g.height - m * 0.07, hub: m * 0.011, laenge: m * 0.85, 1.1 - zeit * 0.07, Color(hex: "#15122c"))
    }
}
