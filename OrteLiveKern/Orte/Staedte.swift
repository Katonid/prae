import SwiftUI

private func quelle(_ name: String) -> URL { URL(string: "https://katonid.github.io/prae/staedte-webcams/\(name).js")! }

extension Ort {
    static let hamburg = Ort(
        id: "hamburg",
        name: "Hamburg",
        liste: quelle("hamburg"),
        akzent: Color(hex: "#ffb48a"),
        aufAkzent: Color(hex: "#2e1406"),
        grund: Color(hex: "#0a1430"),
        himmel: [Color(hex: "#172a66"), Color(hex: "#4a4a8e"), Color(hex: "#a8607a")],
        silhouette: Hafen.male,
        bewegt: Hafen.faehrt,
        land: "Städte")

    static let muenchen = Ort(
        id: "muenchen",
        name: "München",
        liste: quelle("muenchen"),
        akzent: Color(hex: "#a9ccff"),
        aufAkzent: Color(hex: "#071c38"),
        grund: Color(hex: "#101638"),
        himmel: [Color(hex: "#20347c"), Color(hex: "#5868b0"), Color(hex: "#c08c98")],
        silhouette: Frauenkirche.male,
        land: "Städte")

    static let paris = Ort(
        id: "paris",
        name: "Paris",
        liste: quelle("paris"),
        akzent: Color(hex: "#ffd08a"),
        aufAkzent: Color(hex: "#2c1a04"),
        grund: Color(hex: "#15102e"),
        himmel: [Color(hex: "#25246a"), Color(hex: "#6a4488"), Color(hex: "#c0708a")],
        silhouette: Eiffelturm.male,
        bewegt: Eiffelturm.funkelt,
        land: "Städte")

    static let london = Ort(
        id: "london",
        name: "London",
        liste: quelle("london"),
        akzent: Color(hex: "#ff9c94"),
        aufAkzent: Color(hex: "#300d0a"),
        grund: Color(hex: "#0e122c"),
        himmel: [Color(hex: "#1e2a62"), Color(hex: "#55508a"), Color(hex: "#a86a80")],
        silhouette: Themse.male,
        bewegt: Themse.fliesst,
        zeitzone: TimeZone(identifier: "Europe/London"),
        land: "Städte")
}

/// Maß ist die Höhe, damit auf dem schmalen iPhone nichts gestaucht wird.
private func mass(_ g: CGSize) -> CGFloat { min(g.height * 0.5, g.width * 0.9) }

/// Zeichnet um einen Fußpunkt; Maße in Anteilen von `m`, `h` nach oben.
private struct Stift {
    let x: CGFloat, y: CGFloat, m: CGFloat
    var pfad = Path()
    init(_ x: CGFloat, _ y: CGFloat, _ m: CGFloat) { self.x = x; self.y = y; self.m = m }
    func p(_ dx: CGFloat, _ h: CGFloat) -> CGPoint { CGPoint(x: x + dx * m, y: y - h * m) }
    mutating func kasten(_ dx: CGFloat, _ h: CGFloat, _ breit: CGFloat, _ hoch: CGFloat) {
        pfad.addRect(CGRect(x: x + (dx - breit / 2) * m, y: y - (h + hoch) * m, width: breit * m, height: hoch * m))
    }
    mutating func kreis(_ dx: CGFloat, _ h: CGFloat, _ r: CGFloat) {
        pfad.addEllipse(in: CGRect(x: x + (dx - r) * m, y: y - (h + r) * m, width: 2 * r * m, height: 2 * r * m))
    }
    mutating func vieleck(_ e: [(CGFloat, CGFloat)]) {
        pfad.addLines(e.map { p($0.0, $0.1) })
        pfad.closeSubpath()
    }
}

/// Elbphilharmonie, Michel und Containerkräne; auf der Elbe fahren Schiffe.
private enum Hafen {
    private static func wasser(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.26 }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = mass(g), y = wasser(g, m)
        Skyline.haeuser(&c, g, y, m, hoch: 0.10...0.24, Color(hex: "#35346c").opacity(0.8), samen: 12, licht: 0.14)
        // Michel: Turmschaft, offene Säulenhalle, Kuppelhaube, Spitze
        var turm = Stift(g.width * 0.36, y, m)
        turm.kasten(0.09, 0, 0.26, 0.17)
        turm.vieleck([(-0.05, 0.17), (0.0, 0.25), (0.18, 0.25), (0.23, 0.17)])
        turm.kasten(0, 0, 0.088, 0.40)
        turm.kasten(0, 0.40, 0.104, 0.014)
        for i in 0..<4 { turm.kasten(-0.030 + CGFloat(i) * 0.020, 0.41, 0.008, 0.075) }
        turm.kasten(0, 0.482, 0.082, 0.012)
        turm.vieleck([(-0.040, 0.494), (-0.034, 0.525), (-0.014, 0.550), (-0.006, 0.60), (0, 0.68), (0.006, 0.60), (0.014, 0.550), (0.034, 0.525), (0.040, 0.494)])
        c.fill(turm.pfad, with: .color(Color(hex: "#232354")))
        c.fill(Path(ellipseIn: CGRect(x: turm.x - m * 0.026, y: y - m * 0.37, width: m * 0.052, height: m * 0.052)), with: .color(Color(hex: "#ffd9a0").opacity(0.85)))
        for (x, s) in [(0.10, 1.0), (0.23, 0.86)] as [(CGFloat, CGFloat)] { kran(&c, g.width * x, y, m * s) }
        elbphilharmonie(&c, g.width * 0.72, y, m)
        c.fill(Path(CGRect(x: 0, y: y - 1, width: g.width, height: g.height - y + 1)), with: .color(Color(hex: "#1a2654")))
    }

    private static func elbphilharmonie(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var sockel = Stift(x, y, m)
        sockel.kasten(0, 0, 0.46, 0.17)
        c.fill(sockel.pfad, with: .color(Color(hex: "#5a3040")))
        var luken = Stift(x, y, m)
        for z in 0..<3 { for i in 0..<13 { luken.kasten(-0.204 + CGFloat(i) * 0.034, 0.030 + CGFloat(z) * 0.046, 0.010, 0.014) } }
        c.fill(luken.pfad, with: .color(Color(hex: "#ffc890").opacity(0.5)))
        // Glaskörper mit geschwungenem Dach
        let s = Stift(x, y, m)
        let glas = Path { p in
            p.move(to: s.p(-0.23, 0.185))
            p.addLine(to: s.p(-0.23, 0.47))
            p.addQuadCurve(to: s.p(-0.10, 0.40), control: s.p(-0.165, 0.385))
            p.addQuadCurve(to: s.p(0.03, 0.40), control: s.p(-0.035, 0.455))
            p.addQuadCurve(to: s.p(0.13, 0.43), control: s.p(0.085, 0.36))
            p.addQuadCurve(to: s.p(0.23, 0.56), control: s.p(0.19, 0.44))
            p.addLine(to: s.p(0.23, 0.185))
            p.closeSubpath()
        }
        c.fill(glas, with: .linearGradient(Gradient(colors: [Color(hex: "#b0a8dc"), Color(hex: "#54589c")]), startPoint: s.p(0, 0.56), endPoint: s.p(0, 0.18)))
        c.drawLayer { l in
            l.clip(to: glas)
            var hell = Stift(x, y, m), linien = Stift(x, y, m)
            for z in 0..<12 {
                for i in 0..<19 where (i * 7 + z * 11 + i * z) % 5 == 0 { hell.kasten(-0.216 + CGFloat(i) * 0.024, 0.198 + CGFloat(z) * 0.031, 0.015, 0.016) }
                linien.kasten(0, 0.190 + CGFloat(z) * 0.031, 0.46, 0.003)
            }
            l.fill(linien.pfad, with: .color(Color(hex: "#2c2f6c").opacity(0.45)))
            l.fill(hell.pfad, with: .color(Color(hex: "#ffe0ac").opacity(0.85)))
        }
    }

    /// Containerbrücke mit Ausleger zum Wasser.
    private static func kran(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        s.kasten(-0.055, 0, 0.011, 0.30)
        s.kasten(0.035, 0, 0.011, 0.30)
        s.kasten(-0.010, 0.13, 0.10, 0.009)
        s.kasten(0.000, 0.285, 0.36, 0.016)
        s.kasten(0.035, 0.30, 0.009, 0.13)
        s.kasten(-0.10, 0.262, 0.05, 0.026)
        c.fill(s.pfad, with: .color(Color(hex: "#1b2050")))
        c.stroke(Path { p in
            p.addLines([s.p(-0.17, 0.30), s.p(0.035, 0.43), s.p(0.17, 0.30)])
            p.move(to: s.p(0.035, 0.43)); p.addLine(to: s.p(0.10, 0.30))
            p.move(to: s.p(-0.055, 0.13)); p.addLine(to: s.p(0.035, 0.285))
        }, with: .color(Color(hex: "#1b2050")), lineWidth: max(0.8, m * 0.005))
        c.fill(Path(ellipseIn: CGRect(x: x + m * 0.029, y: y - m * 0.44, width: m * 0.012, height: m * 0.012)), with: .color(Color(hex: "#ff6a5c")))
    }

    static func faehrt(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = mass(g), y = wasser(g, m)
        func weg(_ dauer: Double, _ start: Double) -> CGFloat { -m * 0.6 + (g.width + m * 1.2) * ((zeit + start) / dauer).truncatingRemainder(dividingBy: 1) }
        Kueste.welle(&c, g, oben: y + m * 0.005, hub: m * 0.006, laenge: m * 0.5, zeit * 0.05, Color(hex: "#2c3a78"))
        frachter(&c, g.width - weg(210, 95), y + m * 0.085, m)
        Kueste.welle(&c, g, oben: y + m * 0.082, hub: m * 0.009, laenge: m * 0.8, 1.4 - zeit * 0.06, Color(hex: "#1c2a60"))
        faehre(&c, weg(120, 50), y + m * 0.165 + m * 0.003 * sin(zeit), m)
        Kueste.welle(&c, g, oben: y + m * 0.165, hub: m * 0.012, laenge: m * 1.1, 0.5 + zeit * 0.08, Color(hex: "#0a1430"))
    }

    private static func frachter(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        for z in 0..<3 { for i in 0..<11 where z < 2 || i % 4 != 1 {
            var k = Stift(x, y, m)
            k.kasten(-0.175 + CGFloat(i) * 0.036, 0.055 + CGFloat(z) * 0.022, 0.034, 0.020)
            c.fill(k.pfad, with: .color(Color(hex: ["#a8505a", "#5a70b0", "#d09060", "#7a6aa8", "#c8c0d0"][(i * 3 + z * 2) % 5]).opacity(0.85)))
        } }
        var s = Stift(x, y, m)
        s.vieleck([(-0.29, 0.065), (0.27, 0.055), (0.25, -0.02), (-0.25, -0.02)])
        s.kasten(0.225, 0.05, 0.042, 0.105)
        c.fill(s.pfad, with: .color(Color(hex: "#141a42")))
        var f = Stift(x, y, m)
        f.kasten(0.225, 0.128, 0.036, 0.010)
        c.fill(f.pfad, with: .color(Color(hex: "#ffd9a0")))
    }

    private static func faehre(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        s.vieleck([(-0.10, 0.030), (0.115, 0.030), (0.095, -0.02), (-0.09, -0.02)])
        s.kasten(-0.005, 0.03, 0.165, 0.034)
        s.kasten(0.045, 0.064, 0.05, 0.024)
        c.fill(s.pfad, with: .color(Color(hex: "#d8d0e0").opacity(0.9)))
        var f = Stift(x, y, m)
        for i in 0..<7 { f.kasten(-0.072 + CGFloat(i) * 0.022, 0.041, 0.014, 0.013) }
        c.fill(f.pfad, with: .color(Color(hex: "#ffb860")))
    }
}

/// Frauenkirche und Rathausturm, dahinter die Alpen bei Föhn.
private enum Frauenkirche {
    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = mass(g), boden = g.height
        Fels.grat(&c, g, m, hoch: 0.42...0.66, samen: 5.3, Color(hex: "#7880c0").opacity(0.75), schnee: Color(hex: "#fbe4e4").opacity(0.60))
        Fels.grat(&c, g, m, hoch: 0.30...0.48, samen: 2.9, Color(hex: "#525da2").opacity(0.9), schnee: Color(hex: "#e6ecff").opacity(0.35))
        Skyline.haeuser(&c, g, boden, m, hoch: 0.20...0.34, Color(hex: "#3a4384").opacity(0.9), samen: 41, licht: 0.10)
        olympiaturm(&c, g.width * 0.88, boden, m)
        rathaus(&c, g.width * 0.20, boden, m)
        kirche(&c, g.width * 0.54, boden, m)
        Skyline.haeuser(&c, g, boden, m, hoch: 0.07...0.17, Color(hex: "#161c46"), samen: 77, licht: 0.20)
    }

    private static func kirche(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var schiff = Stift(x, y, m)
        schiff.kasten(0.20, 0, 0.44, 0.30)
        c.fill(schiff.pfad, with: .color(Color(hex: "#4a2c48")))
        var dach = Stift(x, y, m)
        dach.vieleck([(-0.02, 0.30), (-0.02, 0.46), (0.36, 0.46), (0.43, 0.30)])
        c.fill(dach.pfad, with: .color(Color(hex: "#7a3c48")))
        for dx in [-0.095, 0.095] as [CGFloat] {
            var t = Stift(x, y, m)
            t.kasten(dx, 0, 0.115, 0.66)
            c.fill(t.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#6a3c52"), Color(hex: "#351f40")]), startPoint: t.p(0, 0.66), endPoint: t.p(0, 0.1)))
            var h = Stift(x, y, m)
            for z in 0..<4 { h.kasten(dx, 0.20 + CGFloat(z) * 0.115, 0.018, 0.055) }
            c.fill(h.pfad, with: .color(Color(hex: "#ffd9a8").opacity(0.45)))
            var uhr = Stift(x, y, m)
            uhr.kreis(dx, 0.625, 0.022)
            c.fill(uhr.pfad, with: .color(Color(hex: "#ffe2b0").opacity(0.9)))
            // Welsche Haube
            let s = Stift(x, y, m)
            c.fill(Path { p in
                p.move(to: s.p(dx - 0.063, 0.66))
                p.addCurve(to: s.p(dx - 0.014, 0.765), control1: s.p(dx - 0.080, 0.725), control2: s.p(dx - 0.050, 0.760))
                p.addLine(to: s.p(dx - 0.010, 0.785))
                p.addLine(to: s.p(dx, 0.845))
                p.addLine(to: s.p(dx + 0.010, 0.785))
                p.addLine(to: s.p(dx + 0.014, 0.765))
                p.addCurve(to: s.p(dx + 0.063, 0.66), control1: s.p(dx + 0.050, 0.760), control2: s.p(dx + 0.080, 0.725))
                p.closeSubpath()
            }, with: .linearGradient(Gradient(colors: [Color(hex: "#9aa4d8"), Color(hex: "#56609c")]), startPoint: s.p(0, 0.80), endPoint: s.p(0, 0.66)))
        }
    }

    /// Neugotischer Turm des Neuen Rathauses.
    private static func rathaus(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        s.kasten(0, 0, 0.42, 0.22)
        for i in 0..<5 where i != 2 {
            let dx = -0.18 + CGFloat(i) * 0.09
            s.vieleck([(dx - 0.032, 0.22), (dx, 0.285), (dx + 0.032, 0.22)])
        }
        s.kasten(0, 0, 0.078, 0.44)
        s.kasten(0, 0.44, 0.092, 0.012)
        s.kasten(0, 0.45, 0.056, 0.07)
        for dx in [-0.040, 0.040] as [CGFloat] { s.vieleck([(dx - 0.008, 0.45), (dx, 0.51), (dx + 0.008, 0.45)]) }
        s.vieleck([(-0.032, 0.52), (-0.005, 0.64), (0, 0.69), (0.005, 0.64), (0.032, 0.52)])
        c.fill(s.pfad, with: .color(Color(hex: "#262b60")))
        var f = Stift(x, y, m)
        for i in 0..<12 { f.kasten(-0.187 + CGFloat(i) * 0.034, 0.165, 0.012, 0.030) }
        f.kreis(0, 0.40, 0.021)
        c.fill(f.pfad, with: .color(Color(hex: "#ffd28c").opacity(0.8)))
    }

    private static func olympiaturm(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        s.vieleck([(-0.016, 0), (-0.008, 0.52), (0.008, 0.52), (0.016, 0)])
        s.kasten(0, 0.485, 0.056, 0.022)
        s.kasten(0, 0.515, 0.070, 0.030)
        s.kasten(0, 0.545, 0.044, 0.014)
        s.kasten(0, 0.555, 0.014, 0.09)
        s.kasten(0, 0.64, 0.005, 0.11)
        c.fill(s.pfad, with: .color(Color(hex: "#30366e")))
        var l = Stift(x, y, m)
        l.kasten(0, 0.527, 0.066, 0.006)
        c.fill(l.pfad, with: .color(Color(hex: "#ffd28c").opacity(0.8)))
        var r = Stift(x, y, m)
        r.kreis(0, 0.752, 0.006)
        c.fill(r.pfad, with: .color(Color(hex: "#ff6a5c")))
    }
}

/// Eiffelturm mit funkelnden Lichtern, links Sacré-Cœur auf dem Montmartre.
private enum Eiffelturm {
    private static func ort(_ g: CGSize) -> CGFloat { g.width * 0.66 }
    /// Halbe Breite des Turms in der Höhe `h`, beides in Anteilen von `m`.
    private static func halb(_ h: CGFloat) -> CGFloat { 0.006 + 0.185 * pow(max(0, 1 - h / 0.94), 2.6) }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = mass(g), boden = g.height - m * 0.06, x = ort(g)
        // Montmartre
        let huegel = Stift(g.width * 0.20, g.height, m)
        c.fill(Path { p in
            p.move(to: huegel.p(-0.9, 0))
            p.addCurve(to: huegel.p(0, 0.33), control1: huegel.p(-0.5, 0.12), control2: huegel.p(-0.25, 0.33))
            p.addCurve(to: huegel.p(0.9, 0), control1: huegel.p(0.25, 0.33), control2: huegel.p(0.5, 0.12))
        }, with: .color(Color(hex: "#3a2c64")))
        sacreCoeur(&c, g.width * 0.20, g.height - m * 0.32, m)
        Skyline.haeuser(&c, g, g.height, m, hoch: 0.16...0.23, Color(hex: "#35285e").opacity(0.95), samen: 19, licht: 0.14)

        let s = Stift(x, boden, m)
        c.fill(Path(ellipseIn: CGRect(x: x - m * 0.42, y: boden - m * 0.80, width: m * 0.84, height: m * 0.95)),
               with: .radialGradient(Gradient(colors: [Color(hex: "#ffc070").opacity(0.30), .clear]), center: s.p(0, 0.32), startRadius: 0, endRadius: m * 0.44))
        let gold = GraphicsContext.Shading.linearGradient(Gradient(colors: [Color(hex: "#ffe0a0"), Color(hex: "#d88a48")]), startPoint: s.p(0, 0.94), endPoint: s.p(0, 0))
        let stufen = stride(from: CGFloat(0), through: 0.94, by: 0.01).map { $0 }
        var umriss = Path()
        umriss.addLines(stufen.map { s.p(-halb($0), $0) } + stufen.reversed().map { s.p(halb($0), $0) })
        umriss.closeSubpath()
        // Innen offen: unten der große Bogen, darüber schmale Schlitze zwischen den Pfeilern.
        var offen = Path()
        offen.move(to: s.p(-0.118, -0.01))
        offen.addQuadCurve(to: s.p(0, 0.135), control: s.p(-0.085, 0.130))
        offen.addQuadCurve(to: s.p(0.118, -0.01), control: s.p(0.085, 0.130))
        offen.closeSubpath()
        for (a, b) in [(0.185, 0.315), (0.350, 0.52)] as [(CGFloat, CGFloat)] {
            offen.addLines([s.p(-halb(a) * 0.50, a), s.p(-halb(b) * 0.28, b), s.p(halb(b) * 0.28, b), s.p(halb(a) * 0.50, a)])
            offen.closeSubpath()
        }
        c.drawLayer { l in
            l.fill(umriss, with: gold)
            // Fachwerk
            var streben = Path()
            var h: CGFloat = 0.02
            while h < 0.86 {
                let n = h + max(0.016, halb(h) * 0.42)
                streben.move(to: s.p(-halb(h), h)); streben.addLine(to: s.p(halb(n), n))
                streben.move(to: s.p(halb(h), h)); streben.addLine(to: s.p(-halb(n), n))
                h = n
            }
            l.stroke(streben, with: .color(Color(hex: "#6a3440").opacity(0.55)), lineWidth: max(0.6, m * 0.0035))
            l.blendMode = .destinationOut
            l.fill(offen, with: .color(.black))
        }
        var etagen = Stift(x, boden, m)
        etagen.kasten(0, 0.150, halb(0.16) * 2 + 0.030, 0.022)
        etagen.kasten(0, 0.325, halb(0.33) * 2 + 0.022, 0.018)
        etagen.kasten(0, 0.875, 0.030, 0.016)
        etagen.kasten(0, 0.93, 0.005, 0.07)
        c.fill(etagen.pfad, with: gold)
        Skyline.haeuser(&c, g, g.height, m, hoch: 0.06...0.11, Color(hex: "#15102e"), samen: 64, licht: 0.22)
    }

    private static func sacreCoeur(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m * 0.9)
        func kuppel(_ dx: CGFloat, _ fuss: CGFloat, _ r: CGFloat) {
            s.kasten(dx, 0, r * 1.8, fuss)
            let q = s
            s.pfad.move(to: q.p(dx - r, fuss))
            s.pfad.addCurve(to: q.p(dx, fuss + r * 2.7), control1: q.p(dx - r * 1.1, fuss + r * 1.6), control2: q.p(dx - r * 0.45, fuss + r * 2.3))
            s.pfad.addCurve(to: q.p(dx + r, fuss), control1: q.p(dx + r * 0.45, fuss + r * 2.3), control2: q.p(dx + r * 1.1, fuss + r * 1.6))
            s.pfad.closeSubpath()
            s.kasten(dx, fuss + r * 2.6, r * 0.28, r * 0.55)
        }
        s.kasten(0, 0, 0.24, 0.085)
        kuppel(0, 0.135, 0.046)
        kuppel(-0.088, 0.085, 0.024)
        kuppel(0.088, 0.085, 0.024)
        c.fill(s.pfad, with: .color(Color(hex: "#d8c4dc").opacity(0.80)))
        var tor = Stift(x, y, m * 0.9)
        for i in -1...1 { tor.kasten(CGFloat(i) * 0.036, 0, 0.018, 0.045) }
        c.fill(tor.pfad, with: .color(Color(hex: "#5a3f78").opacity(0.8)))
    }

    /// Jede volle Minute funkelt der Turm zehn Sekunden kräftig, sonst nur leise.
    static func funkelt(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = mass(g), s = Stift(ort(g), g.height - m * 0.06, m)
        let stark = zeit.truncatingRemainder(dividingBy: 60) < 10
        func zufall(_ a: Double) -> Double { let w = sin(a) * 43758.5453; return w - w.rounded(.down) }
        // Der Strahler auf der Spitze dreht sich.
        let spitze = s.p(0, 0.93), winkel = zeit * 0.35
        for seite in [0.0, Double.pi] {
            let weit = CGFloat(cos(winkel + seite)) * m * 1.5
            c.fill(Path { p in
                p.addLines([spitze, CGPoint(x: spitze.x + weit, y: spitze.y - m * 0.10), CGPoint(x: spitze.x + weit, y: spitze.y + m * 0.02)])
                p.closeSubpath()
            }, with: .linearGradient(Gradient(colors: [Color(hex: "#ffe6b8").opacity(0.26), .clear]), startPoint: spitze, endPoint: CGPoint(x: spitze.x + weit, y: spitze.y)))
        }
        for i in 0..<90 {
            let h = CGFloat(pow(zufall(Double(i) * 12.9898), 1.3)) * 0.90
            let takt = (zeit * 1.6 + zufall(Double(i) * 3.17)).rounded(.down)
            guard zufall(Double(i) * 78.233 + takt * 1.713) < (stark ? 0.45 : 0.07) else { continue }
            let seite: CGFloat = i.isMultiple(of: 2) ? 1 : -1
            let p = s.p(seite * halb(h) * CGFloat(0.6 + 0.4 * zufall(Double(i) * 5.3)), h), r = max(1, m * 0.005)
            c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.95)))
        }
    }
}

/// Big Ben und London Eye, davor die Tower Bridge über der Themse.
private enum Themse {
    private static func wasser(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.22 }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = mass(g), y = wasser(g, m)
        Skyline.haeuser(&c, g, y, m, hoch: 0.10...0.26, Color(hex: "#34346a").opacity(0.75), samen: 27, licht: 0.12)
        bigBen(&c, g.width * 0.13, y, m)
        bruecke(&c, g, g.width * 0.62, y, m)
        c.fill(Path(CGRect(x: 0, y: y - 1, width: g.width, height: g.height - y + 1)), with: .color(Color(hex: "#1c2450")))
    }

    private static func bigBen(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var haus = Stift(x, y, m)
        haus.kasten(-0.28, 0, 0.50, 0.17)
        for i in 0..<9 { haus.vieleck([(-0.50 + CGFloat(i) * 0.055 - 0.008, 0.17), (-0.50 + CGFloat(i) * 0.055, 0.205), (-0.50 + CGFloat(i) * 0.055 + 0.008, 0.17)]) }
        c.fill(haus.pfad, with: .color(Color(hex: "#3a3060")))
        var s = Stift(x, y, m)
        s.kasten(0, 0, 0.092, 0.50)
        s.kasten(0, 0.50, 0.108, 0.115)
        s.kasten(0, 0.615, 0.118, 0.012)
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#8a6478"), Color(hex: "#3c2f5c")]), startPoint: s.p(0, 0.62), endPoint: s.p(0, 0.05)))
        var dach = Stift(x, y, m)
        dach.vieleck([(-0.054, 0.627), (-0.036, 0.69), (0.036, 0.69), (0.054, 0.627)])
        dach.kasten(0, 0.69, 0.060, 0.030)
        dach.vieleck([(-0.034, 0.72), (-0.004, 0.83), (0, 0.88), (0.004, 0.83), (0.034, 0.72)])
        c.fill(dach.pfad, with: .color(Color(hex: "#2c2a5c")))
        var rippen = Stift(x, y, m)
        for i in 0..<4 { rippen.kasten(-0.030 + CGFloat(i) * 0.020, 0.06, 0.006, 0.40) }
        c.fill(rippen.pfad, with: .color(Color(hex: "#2a2350").opacity(0.55)))
        var blatt = Stift(x, y, m)
        blatt.kreis(0, 0.558, 0.041)
        c.fill(blatt.pfad, with: .color(Color(hex: "#fff0cc")))
        c.stroke(Path { p in
            p.move(to: blatt.p(0, 0.590)); p.addLine(to: blatt.p(0, 0.558)); p.addLine(to: blatt.p(0.020, 0.546))
        }, with: .color(Color(hex: "#3a2c50")), style: StrokeStyle(lineWidth: max(1, m * 0.006), lineCap: .round))
        var licht = Stift(x, y, m)
        licht.kasten(0, 0.698, 0.048, 0.014)
        c.fill(licht.pfad, with: .color(Color(hex: "#ffd890")))
    }

    private static func bruecke(_ c: inout GraphicsContext, _ g: CGSize, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        let stahl = GraphicsContext.Shading.color(Color(hex: "#8fb0f0")), stein = Color(hex: "#b88a94")
        let s = Stift(x, y, m), t: CGFloat = 0.20
        var bahn = Stift(x, y, m)
        bahn.pfad.addRect(CGRect(x: x - m * 0.62, y: y - m * 0.115, width: m * 1.24, height: m * 0.020))
        bahn.kasten(0, 0.375, t * 2, 0.014)
        bahn.kasten(0, 0.415, t * 2, 0.012)
        c.fill(bahn.pfad, with: stahl)
        // Laufstege und Tragketten
        c.stroke(Path { p in
            for i in 0..<14 {
                let a = -t + CGFloat(i) * t / 7
                p.move(to: s.p(a, 0.38)); p.addLine(to: s.p(a + t / 7, 0.42))
            }
            for v in [-1.0, 1.0] as [CGFloat] {
                p.move(to: s.p(v * 0.235, 0.335))
                p.addQuadCurve(to: s.p(v * 0.60, 0.235), control: s.p(v * 0.43, 0.10))
                for i in 1..<9 {
                    let a = CGFloat(i) / 9, h = (1 - a) * (1 - a) * 0.335 + 2 * a * (1 - a) * 0.10 + a * a * 0.235
                    let w = (1 - a) * (1 - a) * 0.235 + 2 * a * (1 - a) * 0.43 + a * a * 0.60
                    p.move(to: s.p(v * w, h)); p.addLine(to: s.p(v * w, 0.115))
                }
            }
        }, with: stahl, lineWidth: max(0.9, m * 0.006))
        for v in [-1.0, 1.0] as [CGFloat] {
            var turm = Stift(x, y, m)
            turm.kasten(v * t, -0.02, 0.150, 0.085)
            turm.kasten(v * t, 0, 0.100, 0.455)
            for e in [-0.050, 0.050] as [CGFloat] {
                turm.kasten(v * t + e, 0.06, 0.022, 0.415)
                turm.vieleck([(v * t + e - 0.012, 0.475), (v * t + e, 0.545), (v * t + e + 0.012, 0.475)])
            }
            turm.kasten(v * 0.60, 0, 0.050, 0.245)
            turm.vieleck([(v * 0.60 - 0.028, 0.245), (v * 0.60, 0.30), (v * 0.60 + 0.028, 0.245)])
            c.fill(turm.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#f0c8b0"), stein, Color(hex: "#5a4470")]), startPoint: s.p(0, 0.5), endPoint: s.p(0, 0)))
            var dach = Stift(x, y, m)
            dach.vieleck([(v * t - 0.044, 0.455), (v * t - 0.006, 0.585), (v * t, 0.63), (v * t + 0.006, 0.585), (v * t + 0.044, 0.455)])
            c.fill(dach.pfad, with: .color(Color(hex: "#3a3c74")))
            var f = Stift(x, y, m)
            for z in 0..<4 { for i in -1...1 { f.kasten(v * t + CGFloat(i) * 0.022, 0.175 + CGFloat(z) * 0.064, 0.010, 0.030) } }
            f.kasten(v * t, 0.095, 0.040, 0.050)
            c.fill(f.pfad, with: .color(Color(hex: "#ffd898").opacity(0.75)))
        }
    }

    static func fliesst(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = mass(g), y = wasser(g, m)
        bus(&c, g, zeit, y, m)
        Kueste.welle(&c, g, oben: y + m * 0.020, hub: m * 0.005, laenge: m * 0.5, zeit * 0.05, Color(hex: "#323a74"))
        Kueste.welle(&c, g, oben: y + m * 0.075, hub: m * 0.008, laenge: m * 0.8, 1.2 - zeit * 0.06, Color(hex: "#1f2858"))
        Kueste.welle(&c, g, oben: y + m * 0.140, hub: m * 0.011, laenge: m * 1.1, 0.5 + zeit * 0.08, Color(hex: "#0e122c"))
    }

    /// Ein roter Doppeldecker fährt über die Brücke, hinter den Türmen verschwindet er.
    private static func bus(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval, _ y: CGFloat, _ m: CGFloat) {
        let t = (zeit / 46).truncatingRemainder(dividingBy: 1), dx = CGFloat(-0.58 + 1.16 * t)
        let x = g.width * 0.62
        c.drawLayer { l in
            l.clip(to: Path { p in
                for (a, b) in [(-0.575, -0.262), (-0.138, 0.138), (0.262, 0.575)] as [(CGFloat, CGFloat)] {
                    p.addRect(CGRect(x: x + a * m, y: y - m * 0.24, width: (b - a) * m, height: m * 0.13))
                }
            })
            var s = Stift(x, y, m)
            s.pfad.addRoundedRect(in: CGRect(x: x + (dx - 0.038) * m, y: y - m * 0.190, width: m * 0.076, height: m * 0.050), cornerSize: CGSize(width: m * 0.006, height: m * 0.006))
            l.fill(s.pfad, with: .color(Color(hex: "#d8323c")))
            var f = Stift(x, y, m)
            f.kasten(dx, 0.170, 0.066, 0.011)
            f.kasten(dx, 0.149, 0.066, 0.010)
            l.fill(f.pfad, with: .color(Color(hex: "#ffe6b0").opacity(0.9)))
            var r = Stift(x, y, m)
            r.kreis(dx - 0.022, 0.139, 0.006)
            r.kreis(dx + 0.022, 0.139, 0.006)
            l.fill(r.pfad, with: .color(Color(hex: "#14122c")))
        }
    }
}
