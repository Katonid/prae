import SwiftUI

private func quelle(_ name: String) -> URL { URL(string: "https://katonid.github.io/prae/regionen-webcams/\(name).js")! }

extension Ort {
    static let bodensee = Ort(
        id: "bodensee",
        name: "Bodensee",
        liste: quelle("bodensee"),
        akzent: Color(hex: "#ffcf9a"),
        aufAkzent: Color(hex: "#2c1806"),
        grund: Color(hex: "#0c1838"),
        himmel: [Color(hex: "#1c3a80"), Color(hex: "#5a70b4"), Color(hex: "#d09a98")],
        silhouette: Seehafen.male,
        bewegt: Seehafen.faehrt,
        land: "Alpen & Bodensee")

    static let eifel = Ort(
        id: "eifel",
        name: "Eifel & Mosel",
        liste: quelle("eifel"),
        akzent: Color(hex: "#f2b0c4"),
        aufAkzent: Color(hex: "#300c1c"),
        grund: Color(hex: "#180f30"),
        himmel: [Color(hex: "#2a2a6c"), Color(hex: "#704c8c"), Color(hex: "#cc7c88")],
        silhouette: Moselburg.male,
        bewegt: Moselburg.fliesst,
        land: "Mittelgebirge")

    static let dortmund = Ort(
        id: "dortmund",
        name: "Dortmund",
        liste: quelle("dortmund"),
        akzent: Color(hex: "#ffd84a"),
        aufAkzent: Color(hex: "#2a2000"),
        grund: Color(hex: "#12122a"),
        himmel: [Color(hex: "#24285c"), Color(hex: "#5c4a7c"), Color(hex: "#b87868")],
        silhouette: Revier.male,
        bewegt: Revier.leuchtet,
        land: "Städte")
}

/// Hafeneinfahrt von Lindau mit Löwe und Leuchtturm vor den Alpen; Segler und ein Zeppelin ziehen vorbei.
private enum Seehafen {
    private static func wasser(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.30 }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), y = wasser(g, m)
        Fels.grat(&c, g, m, hoch: 0.40...0.80, samen: 5, Color(hex: "#7480b4").opacity(0.75), schnee: Color(hex: "#eef2ff").opacity(0.75))
        Fels.grat(&c, g, m, hoch: 0.34...0.54, samen: 17, Color(hex: "#4c5a96"))
        c.fill(Path(CGRect(x: 0, y: y, width: g.width, height: g.height - y)),
               with: .linearGradient(Gradient(colors: [Color(hex: "#6078b4"), Color(hex: "#1c2e66")]), startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: g.height)))
        turm(&c, g.width * 0.84, y + m * 0.06, m)
        loewe(&c, g.width * 0.84 - m * 0.46, y + m * 0.06, m)
    }

    private static func turm(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var mole = Stift(x, y, m)
        mole.vieleck([(-0.11, 0), (-0.10, 0.045), (1.2, 0.045), (1.2, 0)])
        c.fill(mole.pfad, with: .color(Color(hex: "#3a3a68")))
        var s = Stift(x, y, m)
        s.vieleck([(-0.052, 0.045), (-0.040, 0.42), (0.040, 0.42), (0.052, 0.045)])
        s.kasten(0, 0.42, 0.104, 0.016)
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#f0dcd0"), Color(hex: "#8a7c9c")]), startPoint: s.p(-0.05, 0), endPoint: s.p(0.06, 0)))
        var dach = Stift(x, y, m)
        dach.vieleck([(-0.044, 0.476), (0, 0.60), (0.044, 0.476)])
        dach.kasten(0, 0.59, 0.005, 0.04)
        c.fill(dach.pfad, with: .color(Color(hex: "#8c4a5c")))
        var licht = Stift(x, y, m)
        licht.kasten(0, 0.436, 0.066, 0.040)
        c.fill(licht.pfad, with: .color(Color(hex: "#ffe6a4")))
        var uhr = Stift(x, y, m)
        uhr.kreis(0, 0.355, 0.024)
        c.fill(uhr.pfad, with: .color(Color(hex: "#3c3c70")))
        var fenster = Stift(x, y, m)
        for h in [0.11, 0.19, 0.27] as [CGFloat] { fenster.kasten(0, h, 0.012, 0.026) }
        c.fill(fenster.pfad, with: .color(Color(hex: "#4c4878")))
    }

    private static func loewe(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var sockel = Stift(x, y, m)
        sockel.vieleck([(-1.0, 0), (-1.0, 0.045), (0.11, 0.045), (0.12, 0)])
        c.fill(sockel.pfad, with: .color(Color(hex: "#3a3a68")))
        var s = Stift(x, y, m)
        s.kasten(0, 0.045, 0.13, 0.085)
        s.kasten(0, 0.13, 0.112, 0.045)
        s.kasten(0, 0.175, 0.13, 0.012)
        // Sitzender Löwe, Blick zum See.
        s.vieleck([(-0.050, 0.187), (-0.058, 0.215), (-0.046, 0.25), (-0.020, 0.275), (-0.012, 0.31), (0.002, 0.335), (0.026, 0.342), (0.046, 0.325),
                   (0.058, 0.305), (0.056, 0.292), (0.038, 0.286), (0.036, 0.262), (0.040, 0.20), (0.056, 0.194), (0.056, 0.187)])
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#ecd4cc"), Color(hex: "#8c7a9a")]), startPoint: s.p(0, 0.34), endPoint: s.p(0, 0.05)))
    }

    static func faehrt(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), y = wasser(g, m)
        func weg(_ dauer: Double, _ start: Double) -> CGFloat { -m * 0.4 + (g.width + m * 0.8) * ((zeit + start) / dauer).truncatingRemainder(dividingBy: 1) }
        zeppelin(&c, weg(260, 70), g.height - m * (0.98 + 0.01 * sin(zeit * 0.3)), m)
        segler(&c, g.width - weg(330, 120), y + m * 0.075, m * 0.55, sin(zeit * 0.9) * 0.02)
        Kueste.welle(&c, g, oben: y + m * 0.105, hub: m * 0.006, laenge: m * 0.6, zeit * 0.05, Color(hex: "#30488c"))
        segler(&c, weg(240, 60), y + m * 0.165, m, sin(zeit * 0.8) * 0.03)
        Kueste.welle(&c, g, oben: y + m * 0.16, hub: m * 0.010, laenge: m * 0.9, 1.2 - zeit * 0.06, Color(hex: "#1e3270"))
        Kueste.welle(&c, g, oben: y + m * 0.235, hub: m * 0.012, laenge: m * 1.1, 0.4 + zeit * 0.07, Color(hex: "#0c1838"))
    }

    private static func segler(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat, _ neigung: Double) {
        var k = c
        k.translateBy(x: x, y: y)
        k.rotate(by: .radians(neigung))
        var segel = Stift(0, 0, m)
        segel.vieleck([(0.004, 0.03), (0.004, 0.21), (0.082, 0.03)])
        segel.vieleck([(-0.006, 0.03), (-0.006, 0.18), (-0.058, 0.03)])
        k.fill(segel.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#fff6ee"), Color(hex: "#d8b8c4")]), startPoint: segel.p(-0.05, 0.1), endPoint: segel.p(0.08, 0.1)))
        var rumpf = Stift(0, 0, m)
        rumpf.vieleck([(-0.075, 0.022), (0.085, 0.022), (0.060, -0.012), (-0.058, -0.012)])
        k.fill(rumpf.pfad, with: .color(Color(hex: "#3a3468")))
    }

    private static func zeppelin(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var flosse = Stift(x, y, m)
        flosse.vieleck([(-0.155, 0), (-0.20, 0.052), (-0.165, 0.050), (-0.10, 0.02)])
        flosse.vieleck([(-0.155, 0), (-0.20, -0.052), (-0.165, -0.050), (-0.10, -0.02)])
        flosse.kasten(0.035, -0.066, 0.062, 0.020)
        c.fill(flosse.pfad, with: .color(Color(hex: "#5a6aa4")))
        let huelle = CGRect(x: x - m * 0.17, y: y - m * 0.048, width: m * 0.34, height: m * 0.096)
        c.fill(Path(ellipseIn: huelle), with: .linearGradient(Gradient(colors: [Color(hex: "#fbf4f4"), Color(hex: "#9aa4cc")]),
                                                             startPoint: CGPoint(x: x, y: huelle.minY), endPoint: CGPoint(x: x, y: huelle.maxY)))
    }
}

/// Burg mit Bergfried auf dem Felsen, Weinberge und die Moselschleife; ein Ausflugsschiff fährt vorbei.
private enum Moselburg {
    private static func wasser(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.20 }

    /// Weicher Höhenzug; `f` liefert die Höhe in Anteilen von `m` zu x in Anteilen der Breite.
    private static func hang(_ g: CGSize, _ m: CGFloat, _ f: (CGFloat) -> CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 0, y: g.height))
            for i in 0...80 { let t = CGFloat(i) / 80; p.addLine(to: CGPoint(x: t * g.width, y: g.height - m * f(t))) }
            p.addLine(to: CGPoint(x: g.width, y: g.height))
            p.closeSubpath()
        }
    }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), y = wasser(g, m), b = g.width * 0.70
        c.fill(hang(g, m) { 0.50 + 0.06 * sin($0 * 7 + 1) + 0.03 * sin($0 * 17) }, with: .color(Color(hex: "#6c5c98").opacity(0.7)))
        c.fill(hang(g, m) { 0.38 + 0.07 * sin($0 * 6 + 3.4) + 0.02 * sin($0 * 19) }, with: .color(Color(hex: "#524684")))
        // Burgberg
        func kuppe(_ t: CGFloat) -> CGFloat { let d = (t * g.width - b) / m; return 0.10 + 0.40 * exp(-d * d / 0.16) }
        let berg = hang(g, m, kuppe)
        c.fill(berg, with: .linearGradient(Gradient(colors: [Color(hex: "#54407c"), Color(hex: "#2c2454")]), startPoint: CGPoint(x: b, y: g.height - m * 0.5), endPoint: CGPoint(x: b, y: g.height)))
        // Rebzeilen laufen den Hang hinab.
        var k = c
        k.clip(to: berg)
        var reben = Path()
        for i in -16...16 where abs(i) > 2 {
            let o = CGFloat(i)
            reben.move(to: CGPoint(x: b + o * m * 0.022, y: g.height - m * 0.50))
            reben.addQuadCurve(to: CGPoint(x: b + o * m * 0.072, y: g.height - m * 0.18), control: CGPoint(x: b + o * m * 0.036, y: g.height - m * 0.30))
        }
        k.stroke(reben, with: .color(Color(hex: "#a8789c").opacity(0.45)), lineWidth: max(1, m * 0.006))
        burg(&c, b, g.height - m * 0.475, m)
        c.fill(Path(CGRect(x: 0, y: y, width: g.width, height: g.height - y)),
               with: .linearGradient(Gradient(colors: [Color(hex: "#a06c94"), Color(hex: "#2c2458")]), startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: g.height)))
        dorf(&c, g, y, m)
    }

    private static func burg(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var mauer = Stift(x, y, m), dach = Stift(x, y, m), licht = Stift(x, y, m)
        mauer.vieleck([(-0.20, -0.06), (-0.19, 0.05), (0.19, 0.05), (0.20, -0.06)])
        for i in 0..<16 where !i.isMultiple(of: 2) { mauer.kasten(-0.18 + CGFloat(i) * 0.024, 0.05, 0.014, 0.014) }
        // Bergfried mit Ecktürmchen
        mauer.kasten(0, 0.04, 0.096, 0.235)
        dach.vieleck([(-0.050, 0.275), (0, 0.40), (0.050, 0.275)])
        for v in [-0.046, 0.046] as [CGFloat] {
            mauer.kasten(v, 0.225, 0.026, 0.062)
            dach.vieleck([(v - 0.017, 0.287), (v, 0.352), (v + 0.017, 0.287)])
        }
        // Palas und Rundtürme
        mauer.kasten(-0.095, 0.04, 0.095, 0.105)
        dach.vieleck([(-0.148, 0.145), (-0.122, 0.205), (-0.068, 0.205), (-0.044, 0.145)])
        mauer.kasten(0.098, 0.04, 0.085, 0.085)
        dach.vieleck([(0.050, 0.125), (0.076, 0.175), (0.122, 0.175), (0.146, 0.125)])
        for (v, h) in [(-0.168, 0.15), (0.166, 0.13)] as [(CGFloat, CGFloat)] {
            mauer.kasten(v, 0, 0.044, h)
            dach.vieleck([(v - 0.029, h), (v, h + 0.088), (v + 0.029, h)])
        }
        for (v, h) in [(-0.02, 0.20), (0.02, 0.20), (0, 0.14), (-0.12, 0.09), (-0.095, 0.09), (-0.07, 0.09), (0.085, 0.08), (0.112, 0.08), (-0.168, 0.10), (0.166, 0.085)] as [(CGFloat, CGFloat)] {
            licht.kasten(v, h, 0.010, 0.020)
        }
        c.fill(mauer.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#d8a8a8"), Color(hex: "#6c5080")]), startPoint: mauer.p(0, 0.28), endPoint: mauer.p(0, -0.04)))
        c.fill(dach.pfad, with: .color(Color(hex: "#3c2c5c")))
        c.fill(licht.pfad, with: .color(Color(hex: "#ffe09c")))
    }

    /// Häuserzeile mit Kirche am anderen Ufer.
    private static func dorf(_ c: inout GraphicsContext, _ g: CGSize, _ y: CGFloat, _ m: CGFloat) {
        var wand = Stift(g.width * 0.20, y, m), dach = wand, licht = wand
        for i in 0..<9 {
            let x = -0.34 + CGFloat(i) * 0.085, h = 0.045 + 0.018 * CGFloat((i * 5) % 3)
            if i == 4 { continue }
            wand.kasten(x, 0, 0.066, h)
            dach.vieleck([(x - 0.038, h), (x, h + 0.044), (x + 0.038, h)])
            licht.kasten(x - 0.012, h * 0.4, 0.010, 0.014)
            if i.isMultiple(of: 2) { licht.kasten(x + 0.014, h * 0.4, 0.010, 0.014) }
        }
        wand.kasten(0, 0, 0.046, 0.15)
        dach.vieleck([(-0.027, 0.15), (0, 0.275), (0.027, 0.15)])
        licht.kasten(0, 0.11, 0.012, 0.020)
        c.fill(wand.pfad, with: .color(Color(hex: "#8a6890")))
        c.fill(dach.pfad, with: .color(Color(hex: "#3a2a58")))
        c.fill(licht.pfad, with: .color(Color(hex: "#ffdc94")))
    }

    static func fliesst(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), y = wasser(g, m)
        let x = -m * 0.5 + (g.width + m) * ((zeit + 70) / 200).truncatingRemainder(dividingBy: 1)
        var rumpf = Stift(x, y + m * 0.085, m), deck = rumpf, licht = rumpf
        rumpf.vieleck([(-0.19, 0.032), (0.20, 0.032), (0.165, -0.014), (-0.18, -0.014)])
        deck.kasten(-0.01, 0.032, 0.31, 0.034)
        deck.kasten(-0.03, 0.066, 0.22, 0.026)
        deck.kasten(0.105, 0.066, 0.036, 0.040)
        for i in 0..<11 { licht.kasten(-0.145 + CGFloat(i) * 0.027, 0.042, 0.015, 0.014) }
        c.fill(deck.pfad, with: .color(Color(hex: "#f4e4ec")))
        c.fill(rumpf.pfad, with: .color(Color(hex: "#40306c")))
        c.fill(licht.pfad, with: .color(Color(hex: "#ffc878")))
        Kueste.welle(&c, g, oben: y + m * 0.090, hub: m * 0.006, laenge: m * 0.6, zeit * 0.05, Color(hex: "#443470"))
        Kueste.welle(&c, g, oben: y + m * 0.145, hub: m * 0.009, laenge: m * 0.9, 0.8 - zeit * 0.06, Color(hex: "#180f30"))
    }
}

/// Dortmunder U, Florianturm, Förderturm und das Stadion; das U leuchtet, am Förderturm drehen sich die Räder.
private enum Revier {
    private static func boden(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.10 }
    private static func platz(_ g: CGSize, _ m: CGFloat) -> (u: CGFloat, turm: CGFloat, zeche: CGFloat, stadion: CGFloat) {
        (g.width * 0.20, g.width * 0.20 + m * 0.34, g.width * 0.20 - m * 0.40, g.width * 0.72)
    }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), y = boden(g, m), o = platz(g, m)
        Skyline.haeuser(&c, g, y, m, hoch: 0.10...0.24, Color(hex: "#3a3464").opacity(0.8), samen: 41, licht: 0.14)
        florianturm(&c, o.turm, y, m)
        stadion(&c, o.stadion, y, m)
        foerderturm(&c, o.zeche, y, m)
        uTurm(&c, o.u, y, m)
        c.fill(Path(CGRect(x: 0, y: y - 1, width: g.width, height: g.height - y + 1)), with: .color(Color(hex: "#16142e")))
    }

    private static func uTurm(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        s.kasten(0, 0, 0.30, 0.20)
        s.kasten(0, 0.20, 0.25, 0.16)
        s.kasten(0, 0.36, 0.19, 0.055)
        s.kasten(0, 0.415, 0.145, 0.040)
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#b07878"), Color(hex: "#483460")]), startPoint: s.p(0, 0.45), endPoint: s.p(0, 0)))
        var fenster = Stift(x, y, m)
        for z in 0..<4 { for i in 0..<9 { fenster.kasten(-0.116 + CGFloat(i) * 0.029, 0.03 + CGFloat(z) * 0.042, 0.014, 0.024) } }
        for z in 0..<3 { for i in 0..<7 { fenster.kasten(-0.093 + CGFloat(i) * 0.031, 0.215 + CGFloat(z) * 0.044, 0.014, 0.026) } }
        c.fill(fenster.pfad, with: .color(Color(hex: "#2c2450").opacity(0.7)))
    }

    private static func buchstabe(_ x: CGFloat, _ y: CGFloat, _ m: CGFloat) -> Path {
        let s = Stift(x, y, m)
        return Path { p in
            p.move(to: s.p(-0.042, 0.585)); p.addLine(to: s.p(-0.042, 0.510))
            p.addCurve(to: s.p(0.042, 0.510), control1: s.p(-0.042, 0.455), control2: s.p(0.042, 0.455))
            p.addLine(to: s.p(0.042, 0.585))
        }
    }

    private static func florianturm(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        s.vieleck([(-0.020, 0), (-0.011, 0.56), (0.011, 0.56), (0.020, 0)])
        s.vieleck([(-0.016, 0.54), (-0.050, 0.575), (-0.050, 0.60), (0.050, 0.60), (0.050, 0.575), (0.016, 0.54)])
        s.kasten(0, 0.60, 0.072, 0.022)
        s.kasten(0, 0.622, 0.020, 0.07)
        s.kasten(0, 0.69, 0.008, 0.17)
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#a48cb0"), Color(hex: "#4c4274")]), startPoint: s.p(0, 0.8), endPoint: s.p(0, 0)))
        var licht = Stift(x, y, m)
        for i in 0..<7 { licht.kasten(-0.039 + CGFloat(i) * 0.013, 0.583, 0.007, 0.009) }
        c.fill(licht.pfad, with: .color(Color(hex: "#ffe090")))
    }

    /// Gelbe Pylone mit Abspannungen über den Tribünen.
    private static func stadion(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var bau = Stift(x, y, m)
        bau.vieleck([(-0.42, 0), (-0.45, 0.17), (0.45, 0.17), (0.42, 0)])
        c.fill(bau.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#5c5080"), Color(hex: "#2c2650")]), startPoint: bau.p(0, 0.17), endPoint: bau.p(0, 0)))
        var band = Stift(x, y, m)
        for i in 0..<20 { band.kasten(-0.38 + CGFloat(i) * 0.04, 0.06, 0.022, 0.05) }
        c.fill(band.pfad, with: .color(Color(hex: "#ffd84a").opacity(0.55)))
        var dach = Stift(x, y, m)
        dach.vieleck([(-0.48, 0.17), (-0.47, 0.20), (0.47, 0.20), (0.48, 0.17)])
        c.fill(dach.pfad, with: .color(Color(hex: "#8c80ac")))
        let gelb = GraphicsContext.Shading.color(Color(hex: "#ffd23c"))
        var mast = Stift(x, y, m), seile = Path()
        for v in [-0.33, -0.12, 0.12, 0.33] as [CGFloat] {
            mast.vieleck([(v - 0.016, 0.14), (v - 0.005, 0.39), (v + 0.005, 0.39), (v + 0.016, 0.14)])
            for d in [-0.10, -0.055, 0.055, 0.10] as [CGFloat] { seile.move(to: mast.p(v, 0.385)); seile.addLine(to: mast.p(v + d, 0.20)) }
        }
        c.stroke(seile, with: .color(Color(hex: "#ffd23c").opacity(0.75)), lineWidth: max(0.8, m * 0.004))
        c.fill(mast.pfad, with: gelb)
    }

    private static let raeder: [CGFloat] = [-0.032, 0.032]

    private static func foerderturm(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        let s = Stift(x, y, m)
        c.stroke(Path { p in
            for v in [-1.0, 1.0] as [CGFloat] { p.move(to: s.p(v * 0.075, 0)); p.addLine(to: s.p(v * 0.045, 0.40)) }
            p.move(to: s.p(0.045, 0.38)); p.addLine(to: s.p(0.22, 0))
            for i in 0..<5 {
                let h = CGFloat(i) * 0.08, a = 0.075 - h * 0.075, b = 0.075 - (h + 0.08) * 0.075
                p.move(to: s.p(-a, h)); p.addLine(to: s.p(b, h + 0.08))
                p.move(to: s.p(a, h)); p.addLine(to: s.p(-b, h + 0.08))
            }
            p.move(to: s.p(-0.085, 0.40)); p.addLine(to: s.p(0.085, 0.40))
        }, with: .color(Color(hex: "#7c5c84")), lineWidth: max(1.2, m * 0.010))
    }

    static func leuchtet(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), y = boden(g, m), o = platz(g, m)
        for v in raeder {
            let mitte = Stift(o.zeche, y, m).p(v * 1.35, 0.445), r = m * 0.040
            c.stroke(Path { p in
                p.addEllipse(in: CGRect(x: mitte.x - r, y: mitte.y - r, width: 2 * r, height: 2 * r))
                for i in 0..<3 {
                    let a = zeit * 0.7 * (v < 0 ? 1 : -1) + Double(i) * .pi / 3
                    p.move(to: CGPoint(x: mitte.x - r * cos(a), y: mitte.y - r * sin(a)))
                    p.addLine(to: CGPoint(x: mitte.x + r * cos(a), y: mitte.y + r * sin(a)))
                }
            }, with: .color(Color(hex: "#a8809c")), lineWidth: max(1, m * 0.006))
        }
        let u = buchstabe(o.u, y, m), puls = 0.5 + 0.5 * sin(zeit * 0.8)
        var schein = c
        schein.addFilter(.blur(radius: m * 0.03))
        schein.stroke(u, with: .color(Color(hex: "#ffc83c").opacity(0.45 + 0.4 * puls)), style: StrokeStyle(lineWidth: m * 0.05, lineCap: .butt))
        c.stroke(u, with: .color(Color(hex: "#ffdc64")), style: StrokeStyle(lineWidth: m * 0.027, lineCap: .butt))
    }
}
