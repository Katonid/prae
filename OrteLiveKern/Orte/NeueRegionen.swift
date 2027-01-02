import SwiftUI

private func quelle(_ name: String) -> URL { URL(string: "https://katonid.github.io/prae/regionen-webcams/\(name).js")! }

extension Ort {
    static let schwarzwald = Ort(
        id: "schwarzwald",
        name: "Schwarzwald",
        liste: quelle("schwarzwald"),
        akzent: Color(hex: "#ffb69a"),
        aufAkzent: Color(hex: "#321208"),
        grund: Color(hex: "#0f1434"),
        himmel: [Color(hex: "#20307a"), Color(hex: "#5a5098"), Color(hex: "#d08c94")],
        silhouette: Tannenhof.male,
        bewegt: Tannenhof.schneit,
        land: "Mittelgebirge")

    static let ostfriesland = Ort(
        id: "ostfriesland",
        name: "Ostfriesland",
        liste: quelle("ostfriesland"),
        akzent: Color(hex: "#ffd25e"),
        aufAkzent: Color(hex: "#2c2002"),
        grund: Color(hex: "#0a1832"),
        himmel: [Color(hex: "#1c3c7c"), Color(hex: "#5a6ca4"), Color(hex: "#dc9c84")],
        silhouette: Wattenmeer.male,
        bewegt: Wattenmeer.faehrt,
        land: "Küste")

    static let newyork = Ort(
        id: "newyork",
        name: "New York",
        liste: quelle("newyork"),
        akzent: Color(hex: "#ffc052"),
        aufAkzent: Color(hex: "#2e1c02"),
        grund: Color(hex: "#0c1030"),
        himmel: [Color(hex: "#1e2468"), Color(hex: "#5c3c84"), Color(hex: "#d47468")],
        silhouette: BigApple.male,
        bewegt: BigApple.faehrt,
        zeitzone: TimeZone(identifier: "America/New_York"),
        land: "Städte")
}

/// Verschneiter Schwarzwaldhof zwischen Tannen, dahinter die runden Höhen; es schneit.
private enum Tannenhof {
    private static func hoehe(_ c: inout GraphicsContext, _ g: CGSize, _ m: CGFloat, _ h: CGFloat, _ hub: CGFloat, _ start: Double, _ oben: String, _ unten: String) {
        let p = Path { p in
            p.move(to: CGPoint(x: 0, y: g.height))
            for i in 0...90 {
                let x = CGFloat(i) / 90 * g.width, w = Double(x / m)
                p.addLine(to: CGPoint(x: x, y: g.height - m * (h + hub * CGFloat(sin(w * 2.1 + start) + 0.45 * sin(w * 4.7 + start * 2)))))
            }
            p.addLine(to: CGPoint(x: g.width, y: g.height))
        }
        c.fill(p, with: .linearGradient(Gradient(colors: [Color(hex: oben), Color(hex: unten)]),
                                        startPoint: CGPoint(x: 0, y: g.height - m * (h + hub)), endPoint: CGPoint(x: 0, y: g.height)))
    }

    private static func tanne(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat, _ farbe: String, schnee: Double) {
        var s = Stift(x, y, m), weiss = Stift(x, y, m)
        s.kasten(0, -0.02, 0.05, 0.14)
        for i in 0..<5 {
            let u = CGFloat(i), b = 0.25 - u * 0.042, h = 0.10 + u * 0.165
            s.vieleck([(-b, h), (-b * 0.45, h + 0.09), (0, h + 0.27), (b * 0.45, h + 0.09), (b, h), (b * 0.4, h + 0.025), (0, h - 0.01), (-b * 0.4, h + 0.025)])
            weiss.vieleck([(-b, h), (-b * 0.45, h + 0.09), (0, h + 0.27), (-b * 0.12, h + 0.12), (-b * 0.42, h + 0.045)])
        }
        c.fill(s.pfad, with: .color(Color(hex: farbe)))
        c.fill(weiss.pfad, with: .color(Color(hex: "#dfe4fa").opacity(schnee)))
    }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g)
        hoehe(&c, g, m, 0.50, 0.045, 0.4, "#8878ac", "#50508c")
        hoehe(&c, g, m, 0.39, 0.040, 2.3, "#6266a4", "#383f7c")
        for i in 0..<Int(g.width / (m * 0.075)) + 2 {
            let z = CGFloat((i * 37) % 11) / 11
            tanne(&c, (CGFloat(i) + 0.3 * z) * m * 0.075, g.height - m * (0.25 + 0.03 * CGFloat(sin(Double(i) * 0.5))), m * (0.13 + 0.05 * z), "#343c78", schnee: 0.25)
        }
        hoehe(&c, g, m, 0.22, 0.018, 4.0, "#c4cbee", "#5864a4")
        hof(&c, g.width * 0.80, g.height - m * 0.15, m)
        let vorn: [(CGFloat, CGFloat, CGFloat)] = [(0.02, 0.07, 0.48), (0.10, 0.11, 0.34), (0.985, 0.08, 0.52), (0.30, 0.10, 0.22), (0.36, 0.12, 0.16)]
        for (x, y, h) in vorn { tanne(&c, g.width * x, g.height - m * y, m * h, "#1c2456", schnee: 0.6) }
    }

    /// Das tief gezogene Walmdach ist das Kennzeichen des Schwarzwaldhauses.
    private static func hof(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var wand = Stift(x, y, m)
        wand.vieleck([(-0.19, -0.03), (-0.19, 0.16), (-0.08, 0.27), (0.08, 0.27), (0.19, 0.16), (0.19, -0.03)])
        c.fill(wand.pfad, with: .color(Color(hex: "#4c3450")))
        var sockel = Stift(x, y, m)
        sockel.kasten(0, -0.03, 0.38, 0.07)
        c.fill(sockel.pfad, with: .color(Color(hex: "#a08cac")))
        var balkon = Stift(x, y, m)
        balkon.kasten(0, 0.095, 0.39, 0.022)
        balkon.kasten(0, 0.175, 0.28, 0.018)
        c.fill(balkon.pfad, with: .color(Color(hex: "#8a5860")))
        var licht = Stift(x, y, m)
        for dx in stride(from: -0.15, through: 0.151, by: 0.06) as StrideThrough<CGFloat> { licht.kasten(dx, 0.055, 0.032, 0.030) }
        for dx in [-0.09, -0.03, 0.03, 0.09] as [CGFloat] { licht.kasten(dx, 0.128, 0.030, 0.030) }
        for dx in [-0.03, 0.03] as [CGFloat] { licht.kasten(dx, 0.205, 0.026, 0.026) }
        c.fill(licht.pfad, with: .color(Color(hex: "#ffd084")))
        var dach = Stift(x, y, m)
        dach.vieleck([(-0.27, 0.085), (-0.07, 0.345), (0.07, 0.345), (0.27, 0.085), (0.235, 0.085), (0.085, 0.265), (-0.085, 0.265), (-0.235, 0.085)])
        dach.vieleck([(-0.07, 0.345), (0.07, 0.345), (0.10, 0.245), (-0.10, 0.245)])
        dach.kasten(0.045, 0.33, 0.034, 0.06)
        c.fill(dach.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#f6f4ff"), Color(hex: "#a4aede")]), startPoint: dach.p(0, 0.36), endPoint: dach.p(0, 0.08)))
    }

    static func schneit(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g)
        func zufall(_ i: Int) -> Double { let w = sin(Double(i) * 12.9898) * 43758.5453; return w - w.rounded(.down) }
        for i in 0..<70 {
            let a = zufall(i), b = zufall(i + 500)
            let fall = (b + zeit * (0.018 + 0.016 * a)).truncatingRemainder(dividingBy: 1)
            let r = m * (0.003 + 0.004 * b), x = g.width * a + m * 0.03 * sin(zeit * 0.5 + Double(i))
            c.fill(Path(ellipseIn: CGRect(x: x, y: g.height * fall, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.55 * min(1, fall * 4))))
        }
    }
}

/// Pilsumer Leuchtturm auf dem Deich, Windmühle mit drehenden Flügeln und ein Krabbenkutter.
private enum Wattenmeer {
    private static func wasser(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.19 }
    private static func muehle(_ g: CGSize, _ m: CGFloat) -> (x: CGFloat, y: CGFloat) { (g.width * 0.82 - m * 0.44, wasser(g, m) - m * 0.055) }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), y = wasser(g, m)
        c.fill(Path(CGRect(x: 0, y: y - m * 0.02, width: g.width, height: g.height)),
               with: .linearGradient(Gradient(colors: [Color(hex: "#8c84b0"), Color(hex: "#1c3064")]), startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: g.height)))
        // Deich
        c.fill(Path { p in
            p.move(to: CGPoint(x: g.width * 0.82 - m * 1.05, y: y + m * 0.03))
            p.addQuadCurve(to: CGPoint(x: g.width * 0.82 - m * 0.55, y: y - m * 0.06), control: CGPoint(x: g.width * 0.82 - m * 0.75, y: y - m * 0.055))
            p.addLine(to: CGPoint(x: g.width, y: y - m * 0.07))
            p.addLine(to: CGPoint(x: g.width, y: y + m * 0.05))
            p.closeSubpath()
        }, with: .linearGradient(Gradient(colors: [Color(hex: "#5c5690"), Color(hex: "#2a2e62")]), startPoint: CGPoint(x: 0, y: y - m * 0.07), endPoint: CGPoint(x: 0, y: y + m * 0.05)))
        turm(&c, g.width * 0.82, y - m * 0.055, m)
        let w = muehle(g, m)
        rumpf(&c, w.x, w.y, m)
    }

    private static func turm(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        let hoch: CGFloat = 0.30, teil = hoch / 5
        for i in 0..<5 {
            var s = Stift(x, y, m)
            let a = CGFloat(i) * teil, u = 0.076 - 0.05 * a, o = 0.076 - 0.05 * (a + teil)
            s.vieleck([(-u, a), (-o, a + teil), (o, a + teil), (u, a)])
            let farben = i.isMultiple(of: 2) ? ["#ff7a68", "#8c2c44"] : ["#ffe07a", "#b8843c"]
            c.fill(s.pfad, with: .linearGradient(Gradient(colors: farben.map { Color(hex: $0) }), startPoint: s.p(-0.07, 0), endPoint: s.p(0.08, 0)))
        }
        var eisen = Stift(x, y, m)
        eisen.kasten(0, hoch, 0.15, 0.012)
        eisen.kasten(0, hoch + 0.035, 0.15, 0.005)
        for dx in stride(from: -0.072, through: 0.073, by: 0.018) as StrideThrough<CGFloat> { eisen.kasten(dx, hoch, 0.004, 0.038) }
        eisen.vieleck([(-0.052, hoch + 0.078), (0, hoch + 0.135), (0.052, hoch + 0.078)])
        eisen.kasten(0, hoch + 0.13, 0.006, 0.035)
        eisen.kasten(0, 0, 0.030, 0.050)
        eisen.kasten(0, 0.155, 0.018, 0.024)
        var licht = Stift(x, y, m)
        licht.kasten(0, hoch + 0.012, 0.082, 0.066)
        c.fill(licht.pfad, with: .color(Color(hex: "#ffeeb4")))
        c.fill(eisen.pfad, with: .color(Color(hex: "#402448")))
    }

    private static func rumpf(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var haus = Stift(x, y, m)
        haus.vieleck([(-0.085, -0.01), (-0.075, 0.10), (0.075, 0.10), (0.085, -0.01)])
        c.fill(haus.pfad, with: .color(Color(hex: "#6c3c54")))
        var s = Stift(x, y, m)
        s.vieleck([(-0.068, 0.10), (-0.038, 0.27), (0.038, 0.27), (0.068, 0.10)])
        s.vieleck([(-0.044, 0.27), (-0.030, 0.315), (0.018, 0.325), (0.048, 0.27)])
        s.kasten(0, 0.095, 0.20, 0.012)
        c.fill(s.pfad, with: .color(Color(hex: "#34305c")))
        var licht = Stift(x, y, m)
        for dx in [-0.04, 0.04] as [CGFloat] { licht.kasten(dx, 0.04, 0.020, 0.026) }
        licht.kasten(0, 0.17, 0.016, 0.022)
        c.fill(licht.pfad, with: .color(Color(hex: "#ffd084")))
    }

    static func faehrt(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), y = wasser(g, m), w = muehle(g, m)
        var k = c
        k.translateBy(x: w.x, y: w.y - m * 0.285)
        k.rotate(by: .radians(zeit * 0.35))
        for _ in 0..<4 {
            k.rotate(by: .degrees(90))
            var f = Stift(0, 0, m)
            f.kasten(0, 0, 0.007, 0.215)
            f.kasten(0.020, 0.045, 0.004, 0.165)
            f.kasten(0.036, 0.045, 0.004, 0.165)
            for h in stride(from: 0.045, through: 0.211, by: 0.0275) as StrideThrough<CGFloat> { f.kasten(0.018, h, 0.040, 0.004) }
            k.fill(f.pfad, with: .color(Color(hex: "#f4dcd0")))
        }
        Kueste.welle(&c, g, oben: y + m * 0.055, hub: m * 0.006, laenge: m * 0.6, zeit * 0.05, Color(hex: "#3c4c88"))
        kutter(&c, -m * 0.4 + (g.width + m * 0.8) * ((zeit + 70) / 230).truncatingRemainder(dividingBy: 1), y + m * 0.115 + m * 0.004 * sin(zeit), m, sin(zeit * 0.8) * 0.025)
        Kueste.welle(&c, g, oben: y + m * 0.11, hub: m * 0.010, laenge: m * 0.9, 1.2 - zeit * 0.06, Color(hex: "#22366c"))
        Kueste.welle(&c, g, oben: y + m * 0.19, hub: m * 0.012, laenge: m * 1.1, 0.4 + zeit * 0.07, Color(hex: "#0c1c3c"))
    }

    private static func kutter(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat, _ neigung: Double) {
        var k = c
        k.translateBy(x: x, y: y)
        k.rotate(by: .radians(neigung))
        var netz = Stift(0, 0, m)
        netz.vieleck([(-0.02, 0.18), (-0.115, 0.145), (-0.085, 0.05)])
        netz.vieleck([(-0.02, 0.18), (0.075, 0.145), (0.050, 0.05)])
        k.fill(netz.pfad, with: .color(Color(hex: "#e8c4b4").opacity(0.45)))
        var mast = Stift(0, 0, m)
        mast.kasten(-0.02, 0.03, 0.007, 0.20)
        mast.vieleck([(-0.02, 0.055), (-0.118, 0.148), (-0.114, 0.152), (-0.02, 0.066)])
        mast.vieleck([(-0.02, 0.055), (0.078, 0.148), (0.074, 0.152), (-0.02, 0.066)])
        k.fill(mast.pfad, with: .color(Color(hex: "#2c2850")))
        var haus = Stift(0, 0, m)
        haus.kasten(0.065, 0.03, 0.060, 0.062)
        k.fill(haus.pfad, with: .color(Color(hex: "#fff0e8")))
        var rumpf = Stift(0, 0, m)
        rumpf.vieleck([(-0.13, 0.045), (0.06, 0.035), (0.155, 0.068), (0.120, -0.025), (-0.11, -0.025)])
        k.fill(rumpf.pfad, with: .color(Color(hex: "#a83c50")))
        var licht = Stift(0, 0, m)
        licht.kasten(0.065, 0.062, 0.046, 0.016)
        k.fill(licht.pfad, with: .color(Color(hex: "#3c4888")))
    }
}

/// Manhattan mit Empire State, Chrysler Building und One World Trade Center, links die Brooklyn Bridge, davor die Freiheitsstatue.
private enum BigApple {
    private static func wasser(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.19 }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), y = wasser(g, m)
        Skyline.haeuser(&c, g, y, m, hoch: 0.16...0.40, Color(hex: "#6c5490").opacity(0.75), samen: 31, licht: 0.10)
        empire(&c, g.width * 0.66, y, m)
        chrysler(&c, g.width * 0.66 - m * 0.34, y, m)
        handel(&c, g.width * 0.66 + m * 0.36, y, m)
        Skyline.haeuser(&c, g, y, m, hoch: 0.07...0.21, Color(hex: "#30305f"), samen: 77, licht: 0.30)
        c.fill(Path(CGRect(x: 0, y: y, width: g.width, height: g.height - y)),
               with: .linearGradient(Gradient(colors: [Color(hex: "#7c5c8c"), Color(hex: "#1a2050")]), startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: g.height)))
        bruecke(&c, g, y + m * 0.02, m)
    }

    private static func fuelle(_ c: inout GraphicsContext, _ s: Stift, _ breit: CGFloat) {
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#a078a0"), Color(hex: "#40386e")]), startPoint: s.p(-breit, 0), endPoint: s.p(breit, 0)))
    }
    private static func fenster(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat, _ breit: CGFloat, _ von: CGFloat, _ bis: CGFloat) {
        var s = Stift(x, y, m)
        for h in stride(from: von, to: bis, by: 0.026) as StrideTo<CGFloat> {
            for dx in stride(from: -breit, through: breit + 0.001, by: 0.016) as StrideThrough<CGFloat> where Int(h * 1000 + dx * 7000) % 3 != 0 { s.kasten(dx, h, 0.005, 0.012) }
        }
        c.fill(s.pfad, with: .color(Color(hex: "#ffd084").opacity(0.75)))
    }

    private static func empire(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        for (b, h) in [(0.17, 0.20), (0.13, 0.32), (0.10, 0.52), (0.076, 0.555), (0.050, 0.585), (0.030, 0.625), (0.018, 0.645), (0.006, 0.74)] as [(CGFloat, CGFloat)] { s.kasten(0, 0, b, h) }
        fuelle(&c, s, 0.07)
        fenster(&c, x, y, m, 0.032, 0.22, 0.51)
        var spitze = Stift(x, y, m)
        spitze.kasten(0, 0.555, 0.052, 0.030)
        spitze.kasten(0, 0.588, 0.026, 0.037)
        c.fill(spitze.pfad, with: .color(Color(hex: "#ffd890").opacity(0.85)))
    }

    private static func chrysler(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        s.kasten(0, 0, 0.12, 0.24)
        s.kasten(0, 0, 0.084, 0.42)
        s.vieleck([(-0.042, 0.42), (-0.036, 0.465), (-0.024, 0.505), (-0.010, 0.54), (0, 0.655), (0.010, 0.54), (0.024, 0.505), (0.036, 0.465), (0.042, 0.42)])
        fuelle(&c, s, 0.05)
        fenster(&c, x, y, m, 0.024, 0.22, 0.41)
        var bogen = Path()
        for (r, h) in [(0.032, 0.425), (0.024, 0.458), (0.015, 0.492)] as [(CGFloat, CGFloat)] {
            bogen.move(to: s.p(-r, h))
            bogen.addQuadCurve(to: s.p(r, h), control: s.p(0, h + r * 2))
        }
        c.stroke(bogen, with: .color(Color(hex: "#fff0c8")), lineWidth: max(1, m * 0.005))
    }

    private static func handel(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        s.vieleck([(-0.062, 0), (-0.062, 0.08), (-0.038, 0.60), (0.038, 0.60), (0.062, 0.08), (0.062, 0)])
        s.kasten(0, 0.60, 0.030, 0.014)
        s.kasten(0, 0.61, 0.006, 0.14)
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#c094b0"), Color(hex: "#4c4484")]), startPoint: s.p(-0.06, 0.6), endPoint: s.p(0.07, 0)))
        var kante = Stift(x, y, m)
        kante.vieleck([(-0.030, 0.08), (0, 0.60), (0.030, 0.08)])
        c.fill(kante.pfad, with: .color(Color(hex: "#f4c0b4").opacity(0.35)))
    }

    private static func bruecke(_ c: inout GraphicsContext, _ g: CGSize, _ y: CGFloat, _ m: CGFloat) {
        let x = min(g.width * 0.20, m * 0.55), dunkel = GraphicsContext.Shading.color(Color(hex: "#221c48"))
        var s = Stift(x, y, m)
        s.vieleck([(-0.075, -0.02), (-0.064, 0.34), (-0.072, 0.34), (-0.072, 0.36), (0.072, 0.36), (0.072, 0.34), (0.064, 0.34), (0.075, -0.02)])
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#b88490"), Color(hex: "#4c3a68")]), startPoint: s.p(-0.07, 0), endPoint: s.p(0.08, 0)))
        // Die beiden Spitzbögen.
        var bogen = Path()
        for dx in [-0.029, 0.029] as [CGFloat] {
            bogen.move(to: s.p(dx - 0.018, 0.135))
            bogen.addLine(to: s.p(dx - 0.018, 0.26))
            bogen.addQuadCurve(to: s.p(dx, 0.31), control: s.p(dx - 0.016, 0.295))
            bogen.addQuadCurve(to: s.p(dx + 0.018, 0.26), control: s.p(dx + 0.016, 0.295))
            bogen.addLine(to: s.p(dx + 0.018, 0.135))
            bogen.closeSubpath()
        }
        c.fill(bogen, with: .color(Color(hex: "#6c4c80")))
        let rechts: CGFloat = 0.62, links = -x / m - 0.02
        func seil(_ t: CGFloat, _ weit: CGFloat) -> CGFloat { 0.35 - 0.215 * (1 - pow(1 - min(1, t / weit), 2)) }
        var seile = Path()
        for (ende, r) in [(rechts, 1.0), (-links, -1.0)] as [(CGFloat, CGFloat)] {
            seile.move(to: s.p(0, 0.35))
            for i in 1...30 { let t = CGFloat(i) / 30 * ende; seile.addLine(to: s.p(r * t, seil(t, 0.62))) }
            for i in 1...Int(ende / 0.035) { let t = CGFloat(i) * 0.035; seile.move(to: s.p(r * t, seil(t, 0.62))); seile.addLine(to: s.p(r * t, 0.12)) }
        }
        c.stroke(seile, with: .color(Color(hex: "#f0c8b8").opacity(0.7)), lineWidth: max(0.7, m * 0.003))
        var bahn = Stift(x, y, m)
        bahn.vieleck([(links, 0.112), (links, 0.132), (rechts, 0.132), (1.05, 0.02), (1.0, 0.0), (rechts - 0.02, 0.112)])
        c.fill(bahn.pfad, with: dunkel)
    }

    static func faehrt(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), y = wasser(g, m)
        Kueste.welle(&c, g, oben: y + m * 0.055, hub: m * 0.005, laenge: m * 0.6, zeit * 0.05, Color(hex: "#443c78"))
        faehre(&c, -m * 0.4 + (g.width + m * 0.8) * ((zeit + 105) / 220).truncatingRemainder(dividingBy: 1), y + m * 0.10, m)
        Kueste.welle(&c, g, oben: y + m * 0.10, hub: m * 0.009, laenge: m * 0.9, 1.2 - zeit * 0.06, Color(hex: "#282c62"))
        freiheit(&c, g.width * 0.90, y + m * 0.15, m)
        Kueste.welle(&c, g, oben: y + m * 0.16, hub: m * 0.010, laenge: m * 1.1, 0.4 + zeit * 0.07, Color(hex: "#0e1236"))
    }

    /// Die Fähre nach Staten Island ist orange.
    private static func faehre(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        s.vieleck([(-0.17, 0.045), (0.17, 0.045), (0.145, -0.02), (-0.145, -0.02)])
        s.kasten(0, 0.045, 0.29, 0.036)
        s.kasten(0, 0.081, 0.24, 0.026)
        s.kasten(-0.075, 0.107, 0.030, 0.022)
        s.kasten(0.075, 0.107, 0.030, 0.022)
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#ffa858"), Color(hex: "#c4543c")]), startPoint: s.p(0, 0.12), endPoint: s.p(0, -0.02)))
        var licht = Stift(x, y, m)
        for i in -7...7 { licht.kasten(CGFloat(i) * 0.018, 0.056, 0.010, 0.014); if abs(i) < 6 { licht.kasten(CGFloat(i) * 0.018, 0.088, 0.010, 0.011) } }
        c.fill(licht.pfad, with: .color(Color(hex: "#fff0c0")))
    }

    private static func freiheit(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var sockel = Stift(x, y, m)
        sockel.vieleck([(-0.17, -0.02), (-0.15, 0.03), (0.15, 0.03), (0.17, -0.02)])
        sockel.vieleck([(-0.075, 0.03), (-0.068, 0.06), (-0.046, 0.065), (-0.038, 0.165), (-0.046, 0.175), (0.046, 0.175), (0.038, 0.165), (0.046, 0.065), (0.068, 0.06), (0.075, 0.03)])
        c.fill(sockel.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#d0a4a4"), Color(hex: "#54406c")]), startPoint: sockel.p(-0.06, 0), endPoint: sockel.p(0.07, 0)))
        var s = Stift(x, y, m)
        // Gewand, Tafel, Kopf und erhobener Arm.
        s.vieleck([(-0.034, 0.175), (-0.030, 0.27), (-0.026, 0.335), (-0.012, 0.352), (0.012, 0.352), (0.026, 0.335), (0.030, 0.27), (0.036, 0.175)])
        s.vieleck([(0.020, 0.325), (0.046, 0.318), (0.052, 0.268), (0.034, 0.262)])
        s.kreis(0, 0.370, 0.0145)
        s.vieleck([(-0.026, 0.330), (-0.048, 0.405), (-0.046, 0.435), (-0.036, 0.435), (-0.034, 0.405), (-0.008, 0.350)])
        s.kasten(-0.041, 0.432, 0.020, 0.008)
        for w in stride(from: 20.0, through: 160.0, by: 23.3) {
            let a = w * .pi / 180, cx = CGFloat(cos(a)), cy = CGFloat(sin(a))
            s.vieleck([(cx * 0.013 - cy * 0.003, 0.374 + cy * 0.013 + cx * 0.003), (cx * 0.033, 0.374 + cy * 0.033), (cx * 0.013 + cy * 0.003, 0.374 + cy * 0.013 - cx * 0.003)])
        }
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#a8d4e4"), Color(hex: "#4c6ca4")]), startPoint: s.p(-0.04, 0.4), endPoint: s.p(0.05, 0.2)))
        var flamme = Stift(x, y, m)
        flamme.vieleck([(-0.050, 0.440), (-0.052, 0.455), (-0.040, 0.485), (-0.030, 0.455), (-0.032, 0.440)])
        c.fill(flamme.pfad, with: .color(Color(hex: "#ffd470")))
    }
}
