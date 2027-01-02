import SwiftUI

extension Ort {
    static let koeln = Ort(
        id: "koeln",
        name: "Köln & Umgebung",
        liste: URL(string: "https://katonid.github.io/prae/regionen-webcams/koeln.js")!,
        akzent: Color(hex: "#ffb4a0"),
        aufAkzent: Color(hex: "#380f0a"),
        grund: Color(hex: "#15112e"),
        himmel: [Color(hex: "#262a68"), Color(hex: "#74508c"), Color(hex: "#f09a84")],
        silhouette: DomAmRhein.male,
        bewegt: DomAmRhein.faehrt,
        land: "Städte")

    static let zugspitze = Ort(
        id: "zugspitze",
        name: "Zugspitzregion",
        liste: URL(string: "https://katonid.github.io/prae/alpen-webcams/zugspitze.js")!,
        akzent: Color(hex: "#9fd0ff"),
        aufAkzent: Color(hex: "#06203c"),
        grund: Color(hex: "#0b1534"),
        himmel: [Color(hex: "#1c3276"), Color(hex: "#5a6cb4"), Color(hex: "#e0a8b4")],
        silhouette: Eibsee.male,
        bewegt: Eibsee.schwebt,
        land: "Alpen & Bodensee")
}

/// Der Dom über dem Rhein, davor die drei Bögen der Hohenzollernbrücke.
private enum DomAmRhein {
    private static func wasser(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.16 }
    private static func deck(_ g: CGSize, _ m: CGFloat) -> CGFloat { wasser(g, m) - m * 0.085 }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), y = wasser(g, m)
        stadt(&c, g, y, m)
        dom(&c, min(g.width * 0.36, m * 0.75), y, m)
        c.fill(Path(CGRect(x: 0, y: y, width: g.width, height: g.height - y)),
               with: .linearGradient(Gradient(colors: [Color(hex: "#b8788c"), Color(hex: "#221c50")]), startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: g.height)))
        bruecke(&c, g, y, m)
    }

    private static func stadt(_ c: inout GraphicsContext, _ g: CGSize, _ y: CGFloat, _ m: CGFloat) {
        let farben = ["#8c6494", "#7c5a8c", "#9c6c94"]
        var x = -m * 0.02, n = 0
        while x < g.width + m * 0.1 {
            let b = 0.055 + 0.012 * CGFloat((n * 5) % 3), h = 0.13 + 0.022 * CGFloat((n * 7) % 4)
            var s = Stift(x, y, m)
            s.vieleck([(0, 0), (0, h), (b / 2, h + 0.038), (b, h), (b, 0)])
            c.fill(s.pfad, with: .color(Color(hex: farben[n % 3])))
            var licht = Stift(x, y, m)
            licht.kasten(b * 0.3, h - 0.022, 0.009, 0.013); licht.kasten(b * 0.7, h - 0.022, 0.009, 0.013)
            c.fill(licht.pfad, with: .color(Color(hex: "#ffd9a0").opacity(0.8)))
            x += b * m; n += 1
        }
    }

    private static func dom(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var schiff = Stift(x, y, m), dach = Stift(x, y, m), licht = Stift(x, y, m)
        // Langhaus und Chor mit Strebepfeilern, darüber der Dachreiter.
        schiff.kasten(0.20, 0.08, 0.40, 0.25)
        dach.vieleck([(0.02, 0.33), (0.04, 0.405), (0.345, 0.405), (0.40, 0.33)])
        dach.vieleck([(0.205, 0.40), (0.218, 0.50), (0.222, 0.575), (0.226, 0.50), (0.239, 0.40)])
        for dx in stride(from: 0.055, through: 0.40, by: 0.049) as StrideThrough<CGFloat> {
            schiff.kasten(dx, 0.08, 0.013, 0.265)
            schiff.vieleck([(dx - 0.010, 0.343), (dx, 0.388), (dx + 0.010, 0.343)])
            if dx < 0.38 { fenster(&licht, dx + 0.0245, 0.155, 0.017, 0.135) }
        }
        c.fill(dach.pfad, with: .color(Color(hex: "#6a5484")))
        c.fill(schiff.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#604672"), Color(hex: "#3c2c5a")]), startPoint: schiff.p(0, 0.38), endPoint: schiff.p(0, 0.08)))
        turm(&c, -0.02, x, y, m, "#54406c")
        turm(&c, -0.165, x, y, m, "#4a3664")
        var giebel = Stift(x, y, m)
        giebel.kasten(-0.0925, 0.08, 0.05, 0.28)
        giebel.vieleck([(-0.122, 0.355), (-0.0925, 0.435), (-0.063, 0.355)])
        c.fill(giebel.pfad, with: .color(Color(hex: "#5c4676")))
        fenster(&licht, -0.0925, 0.22, 0.026, 0.110)
        c.fill(licht.pfad, with: .color(Color(hex: "#ffc890").opacity(0.9)))
    }

    private static func fenster(_ s: inout Stift, _ dx: CGFloat, _ h: CGFloat, _ b: CGFloat, _ hoch: CGFloat) {
        s.vieleck([(dx - b / 2, h), (dx - b / 2, h + hoch * 0.84), (dx, h + hoch), (dx + b / 2, h + hoch * 0.84), (dx + b / 2, h)])
    }

    private static func turm(_ c: inout GraphicsContext, _ dx: CGFloat, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat, _ farbe: String) {
        var s = Stift(x, y, m), licht = Stift(x, y, m), krabben = Stift(x, y, m)
        s.kasten(dx, 0.08, 0.108, 0.36)
        s.kasten(dx, 0.43, 0.084, 0.125)
        for d in [-0.048, 0.048] as [CGFloat] { s.vieleck([(dx + d - 0.011, 0.43), (dx + d, 0.525), (dx + d + 0.011, 0.43)]) }
        for d in [-0.036, 0, 0.036] as [CGFloat] { s.vieleck([(dx + d - 0.011, 0.55), (dx + d, 0.615), (dx + d + 0.011, 0.55)]) }
        // Durchbrochener Helm mit Kreuzblume.
        s.vieleck([(dx - 0.038, 0.55), (dx - 0.020, 0.68), (dx - 0.005, 0.815), (dx + 0.005, 0.815), (dx + 0.020, 0.68), (dx + 0.038, 0.55)])
        s.kasten(dx, 0.80, 0.004, 0.042)
        s.kasten(dx, 0.818, 0.018, 0.006)
        for (h, b) in [(0.61, 0.031), (0.66, 0.024), (0.71, 0.018), (0.755, 0.013)] as [(CGFloat, CGFloat)] { krabben.kasten(dx, h, b * 2 + 0.010, 0.006) }
        for d in [-0.024, 0.024] as [CGFloat] { fenster(&licht, dx + d, 0.285, 0.019, 0.120); fenster(&licht, dx + d * 0.75, 0.452, 0.014, 0.085) }
        fenster(&licht, dx, 0.13, 0.030, 0.095)
        for h in [0.575, 0.625, 0.675] as [CGFloat] { licht.kasten(dx, h, 0.007, 0.022) }
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#4c3868"), Color(hex: farbe), Color(hex: "#33264e")]), startPoint: s.p(0, 0.82), endPoint: s.p(0, 0.08)))
        c.fill(krabben.pfad, with: .color(Color(hex: farbe)))
        c.fill(licht.pfad, with: .color(Color(hex: "#ffc890").opacity(0.75)))
    }

    private static func bruecke(_ c: inout GraphicsContext, _ g: CGSize, _ y: CGFloat, _ m: CGFloat) {
        let d = deck(g, m), weite = m * 0.62, stahl = Color(hex: "#2f2650")
        var x = min(g.width * 0.36, m * 0.75) + m * 0.10
        c.fill(Path(CGRect(x: -10, y: d, width: g.width + 20, height: m * 0.022)), with: .color(stahl))
        while x > 0 { x -= weite }
        while x < g.width {
            let hoch = m * 0.165, l = x, r = x + weite
            func bogen(_ t: CGFloat, _ h: CGFloat) -> CGPoint { CGPoint(x: l + (r - l) * t, y: d - h * 4 * t * (1 - t)) }
            var rohr = Path(), stab = Path()
            for h in [hoch, hoch * 0.80] {
                rohr.move(to: bogen(0, h))
                for i in 1...24 { rohr.addLine(to: bogen(CGFloat(i) / 24, h)) }
            }
            for i in 1..<14 {
                let t = CGFloat(i) / 14
                stab.move(to: bogen(t, hoch)); stab.addLine(to: CGPoint(x: bogen(t, 0).x, y: d))
                stab.move(to: bogen(t, hoch)); stab.addLine(to: bogen(t + 1 / 14, hoch * 0.80))
            }
            c.stroke(rohr, with: .color(stahl), lineWidth: max(1.5, m * 0.010))
            c.stroke(stab, with: .color(stahl), lineWidth: max(0.8, m * 0.0034))
            var pfeiler = Stift(l, y, m)
            pfeiler.vieleck([(-0.030, -0.030), (-0.022, 0.085), (0.022, 0.085), (0.030, -0.030)])
            c.fill(pfeiler.pfad, with: .color(Color(hex: "#3c2e5c")))
            x += weite
        }
    }

    /// Ein roter Zug über die Brücke, unten ein Schiff auf dem Rhein.
    static func faehrt(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), lang = m * 0.62
        func lauf(_ dauer: Double, _ versatz: Double) -> CGFloat { CGFloat(((zeit + versatz) / dauer).truncatingRemainder(dividingBy: 1)) }
        let zug = -lang + (g.width + lang * 2) * lauf(46, 14), d = deck(g, m)
        for i in 0..<5 {
            let w = CGRect(x: zug + CGFloat(i) * m * 0.122, y: d - m * 0.040, width: m * 0.118, height: m * 0.038)
            c.fill(Path(roundedRect: w, cornerRadius: m * 0.006), with: .color(Color(hex: "#d8485a")))
            var licht = Path()
            for f in 0..<5 { licht.addRect(CGRect(x: w.minX + m * (0.010 + 0.021 * CGFloat(f)), y: w.minY + m * 0.009, width: m * 0.014, height: m * 0.012)) }
            c.fill(licht, with: .color(Color(hex: "#ffe6b4")))
        }
        let schiff = g.width + m * 0.3 - (g.width + m * 0.6) * lauf(120, 50)
        var rumpf = Stift(schiff, g.height - m * 0.055, m), haus = Stift(schiff, g.height - m * 0.055, m)
        rumpf.vieleck([(-0.155, 0.030), (-0.130, 0), (0.135, 0), (0.145, 0.026)])
        haus.kasten(0.010, 0.026, 0.215, 0.024)
        haus.kasten(-0.060, 0.050, 0.040, 0.018)
        c.fill(haus.pfad, with: .color(Color(hex: "#ffe8dc")))
        c.fill(rumpf.pfad, with: .color(Color(hex: "#e8d4dc")))
        var fenster = Stift(schiff, g.height - m * 0.055, m)
        for i in 0..<8 { fenster.kasten(-0.080 + 0.025 * CGFloat(i), 0.034, 0.013, 0.009) }
        c.fill(fenster.pfad, with: .color(Color(hex: "#5a4878")))
    }
}

/// Das Zugspitzmassiv über dem Eibsee.
private enum Eibsee {
    private static func ufer(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.20 }
    private static func gipfel(_ g: CGSize, _ m: CGFloat) -> CGPoint { CGPoint(x: g.width * 0.60, y: ufer(g, m) - m * 0.60) }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), y = ufer(g, m)
        Fels.grat(&c, g, m, hoch: 0.36...0.54, samen: 7.7, Color(hex: "#7c84bc").opacity(0.55), schnee: Color(hex: "#e8ecff").opacity(0.35))
        massiv(&c, gipfel(g, m).x, y, m)
        wald(&c, g, y, m, hoch: 0.085, dichte: 0.030, "#2c3a70")
        see(&c, g, y, m)
    }

    private static func massiv(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var fels = Stift(x, y, m)
        fels.vieleck([(-1.05, 0), (-0.86, 0.13), (-0.74, 0.18), (-0.62, 0.30), (-0.55, 0.29), (-0.44, 0.40), (-0.37, 0.39), (-0.28, 0.50), (-0.22, 0.49), (-0.12, 0.575),
                      (-0.07, 0.565), (0, 0.60), (0.045, 0.575), (0.09, 0.58), (0.17, 0.50), (0.24, 0.505), (0.33, 0.43), (0.40, 0.44), (0.52, 0.33), (0.60, 0.335), (0.74, 0.20), (0.90, 0.13), (1.10, 0)])
        c.fill(fels.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#d4c0dc"), Color(hex: "#7c80b8"), Color(hex: "#3c4884")]), startPoint: fels.p(0, 0.60), endPoint: fels.p(0, 0)))
        var k = c
        k.clip(to: fels.pfad)
        // Schneefelder auf den Simsen, Schattenflanken rechts der Grate.
        var schnee = Stift(x, y, m), schatten = Stift(x, y, m)
        for (dx, h, b) in [(-0.62, 0.30, 0.12), (-0.44, 0.40, 0.13), (-0.28, 0.50, 0.14), (-0.12, 0.575, 0.13), (0, 0.60, 0.15), (0.09, 0.58, 0.10), (0.24, 0.505, 0.13), (0.40, 0.44, 0.13), (0.60, 0.335, 0.12)] as [(CGFloat, CGFloat, CGFloat)] {
            schatten.vieleck([(dx, h + 0.02), (dx + b * 0.30, h - 0.10), (dx + b * 0.12, h - 0.19), (dx + b * 0.55, h - 0.33), (dx + b * 1.05, h - 0.33), (dx + b * 0.95, h - 0.08)])
            schnee.vieleck([(dx, h + 0.01), (dx - b * 0.75, h - 0.115), (dx - b * 0.42, h - 0.075), (dx - b * 0.30, h - 0.150), (dx - b * 0.06, h - 0.070), (dx + b * 0.16, h - 0.130), (dx + b * 0.34, h - 0.060), (dx + b * 0.62, h - 0.085)])
        }
        k.fill(schatten.pfad, with: .color(Color(hex: "#3c3f7c").opacity(0.38)))
        k.fill(schnee.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#fff4f4"), Color(hex: "#d8e0fa")]), startPoint: schnee.p(0, 0.60), endPoint: schnee.p(0, 0.2)))
        var rinnen = Path()
        for (dx, h) in [(-0.50, 0.22), (-0.34, 0.27), (-0.18, 0.33), (-0.05, 0.36), (0.08, 0.34), (0.20, 0.30), (0.34, 0.24), (0.48, 0.18)] as [(CGFloat, CGFloat)] {
            rinnen.move(to: fels.p(dx, h)); rinnen.addLine(to: fels.p(dx - 0.018, h - 0.06)); rinnen.addLine(to: fels.p(dx + 0.010, h - 0.11)); rinnen.addLine(to: fels.p(dx - 0.012, h - 0.17))
        }
        k.stroke(rinnen, with: .color(Color(hex: "#eef2ff").opacity(0.55)), lineWidth: max(1, m * 0.007))
        // Gipfelstation und goldenes Kreuz.
        var haus = Stift(x, y, m), gold = Stift(x, y, m)
        haus.vieleck([(-0.135, 0.565), (-0.135, 0.605), (-0.060, 0.618), (-0.030, 0.600), (-0.030, 0.575)])
        gold.kasten(0.012, 0.592, 0.005, 0.060)
        gold.kasten(0.012, 0.630, 0.026, 0.005)
        c.fill(haus.pfad, with: .color(Color(hex: "#3a4078")))
        c.fill(gold.pfad, with: .color(Color(hex: "#ffd27a")))
        var licht = Stift(x, y, m)
        for dx in stride(from: -0.122, through: -0.045, by: 0.019) as StrideThrough<CGFloat> { licht.kasten(dx, 0.582, 0.011, 0.011) }
        c.fill(licht.pfad, with: .color(Color(hex: "#ffe0a8")))
    }

    private static func wald(_ c: inout GraphicsContext, _ g: CGSize, _ y: CGFloat, _ m: CGFloat, hoch: CGFloat, dichte: CGFloat, _ farbe: String) {
        var p = Path(), x = -m * 0.02, n = 0
        p.addRect(CGRect(x: 0, y: y - m * hoch * 0.45, width: g.width, height: m * hoch * 0.45))
        while x < g.width + m * 0.05 {
            let h = m * hoch * (0.75 + 0.22 * CGFloat((n * 7) % 4)), u = y - m * hoch * 0.25
            p.move(to: CGPoint(x: x - h * 0.24, y: u)); p.addLine(to: CGPoint(x: x, y: u - h)); p.addLine(to: CGPoint(x: x + h * 0.24, y: u)); p.closeSubpath()
            x += m * dichte; n += 1
        }
        c.fill(p, with: .color(Color(hex: farbe)))
    }

    private static func see(_ c: inout GraphicsContext, _ g: CGSize, _ y: CGFloat, _ m: CGFloat) {
        let flaeche = CGRect(x: 0, y: y, width: g.width, height: g.height - y)
        c.fill(Path(flaeche), with: .linearGradient(Gradient(colors: [Color(hex: "#7c9cd4"), Color(hex: "#3a5ca4"), Color(hex: "#12204e")]), startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: g.height)))
        // Das Massiv spiegelt sich blass im Wasser.
        var k = c
        k.clip(to: Path(flaeche))
        k.opacity = 0.28
        k.translateBy(x: 0, y: y)
        k.scaleBy(x: 1, y: -0.34)
        k.translateBy(x: 0, y: -y)
        massiv(&k, gipfel(g, m).x, y, m)
        var insel = Path()
        insel.addEllipse(in: CGRect(x: g.width * 0.22 - m * 0.10, y: y + m * 0.055, width: m * 0.20, height: m * 0.022))
        c.fill(insel, with: .color(Color(hex: "#24305f")))
        for i in 0..<6 {
            let x = g.width * 0.22 + m * (-0.070 + 0.027 * CGFloat(i)), h = m * (0.048 + 0.014 * CGFloat((i * 5) % 3)), u = y + m * 0.066
            c.fill(Path { p in p.addLines([CGPoint(x: x - h * 0.25, y: u), CGPoint(x: x, y: u - h), CGPoint(x: x + h * 0.25, y: u)]) }, with: .color(Color(hex: "#24305f")))
        }
    }

    /// Eine Kabine fährt zum Gipfel, die andere kommt ihr entgegen.
    static func schwebt(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), o = gipfel(g, m)
        let tal = CGPoint(x: max(-m * 0.05, o.x - m * 1.05), y: ufer(g, m) - m * 0.06), berg = CGPoint(x: o.x - m * 0.128, y: o.y + m * 0.008)
        func seil(_ t: CGFloat) -> CGPoint { CGPoint(x: tal.x + (berg.x - tal.x) * t, y: tal.y + (berg.y - tal.y) * t + m * 0.22 * t * (1 - t)) }
        var linie = Path()
        linie.move(to: tal)
        for i in 1...24 { linie.addLine(to: seil(CGFloat(i) / 24)) }
        c.stroke(linie, with: .color(Color(hex: "#1e2858").opacity(0.7)), lineWidth: max(1, m * 0.0028))
        let hin = CGFloat(0.5 - 0.5 * cos(zeit * 2 * .pi / 70)) * 0.92 + 0.04
        for (t, farbe) in [(hin, "#e8505c"), (1 - hin, "#f4f6ff")] {
            let p = seil(t)
            c.fill(Path(CGRect(x: p.x - m * 0.002, y: p.y, width: m * 0.004, height: m * 0.020)), with: .color(Color(hex: "#1e2858")))
            c.fill(Path(roundedRect: CGRect(x: p.x - m * 0.030, y: p.y + m * 0.018, width: m * 0.060, height: m * 0.036), cornerRadius: m * 0.007), with: .color(Color(hex: farbe)))
            c.fill(Path(roundedRect: CGRect(x: p.x - m * 0.025, y: p.y + m * 0.023, width: m * 0.050, height: m * 0.015), cornerRadius: m * 0.003), with: .color(Color(hex: "#2c3c78")))
        }
    }
}
