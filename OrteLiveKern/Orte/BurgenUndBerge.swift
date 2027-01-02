import SwiftUI

private func quelle(_ name: String) -> URL { URL(string: "https://katonid.github.io/prae/regionen-webcams/\(name).js")! }

extension Ort {
    static let nuernberg = Ort(
        id: "nuernberg",
        name: "Nürnberg & Franken",
        liste: quelle("nuernberg"),
        akzent: Color(hex: "#ffb27a"),
        aufAkzent: Color(hex: "#331406"),
        grund: Color(hex: "#1a0f2c"),
        himmel: [Color(hex: "#2c2468"), Color(hex: "#7a3f74"), Color(hex: "#e88a62")],
        silhouette: Kaiserburg.male,
        bewegt: Kaiserburg.leuchtet,
        land: "Städte")

    static let prag = Ort(
        id: "prag",
        name: "Prag",
        liste: quelle("prag"),
        akzent: Color(hex: "#ffc76e"),
        aufAkzent: Color(hex: "#301c02"),
        grund: Color(hex: "#120f30"),
        himmel: [Color(hex: "#20245e"), Color(hex: "#5e4684"), Color(hex: "#e0a078")],
        silhouette: Moldau.male,
        bewegt: Moldau.fliesst,
        land: "Städte")

    static let suedtirol = Ort(
        id: "suedtirol",
        name: "Südtirol",
        liste: quelle("suedtirol"),
        akzent: Color(hex: "#ffa58c"),
        aufAkzent: Color(hex: "#36100a"),
        grund: Color(hex: "#131333"),
        himmel: [Color(hex: "#28337c"), Color(hex: "#6c5aa0"), Color(hex: "#f0a08c")],
        silhouette: DreiZinnen.male,
        bewegt: DreiZinnen.schwebt,
        land: "Alpen & Bodensee")
}

/// Die Burg auf ihrem Felsen, davor Fachwerkhäuser mit hohen Dächern.
private enum Kaiserburg {
    private static func boden(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.10 }
    private static func haeuser(_ g: CGSize, _ m: CGFloat) -> [(x: CGFloat, breit: CGFloat, hoch: CGFloat, nr: Int)] {
        let schritt = m * 0.185
        return (0...Int(g.width / schritt) + 1).map { i in
            (CGFloat(i) * schritt + m * 0.03, 0.155 + CGFloat((i * 7) % 4) * 0.008, 0.105 + CGFloat((i * 5) % 3) * 0.022, i)
        }
    }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), y = boden(g, m)
        burg(&c, max(g.width * 0.60, min(g.width * 0.5, m * 0.55)), y + m * 0.02, m)
        for h in haeuser(g, m) { haus(&c, h.x, y + m * 0.02, m, h.breit, h.hoch, h.nr) }
        c.fill(Path(CGRect(x: 0, y: y, width: g.width, height: g.height - y)),
               with: .linearGradient(Gradient(colors: [Color(hex: "#3a2448"), Color(hex: "#1a0f2c")]), startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: g.height)))
    }

    private static func burg(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var fels = Stift(x, y, m)
        fels.vieleck([(-0.95, 0), (-0.72, 0.10), (-0.58, 0.155), (-0.50, 0.225), (-0.20, 0.255), (0.16, 0.245), (0.42, 0.225), (0.54, 0.15), (0.74, 0.09), (1.0, 0)])
        c.fill(fels.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#8a5470"), Color(hex: "#4a2c58")]), startPoint: fels.p(0, 0.25), endPoint: fels.p(0, 0)))
        var wand = Stift(x, y, m), dach = Stift(x, y, m), licht = Stift(x, y, m)
        // Mauer, Palas, Kapelle, Kaiserstallung.
        wand.kasten(-0.02, 0.20, 0.90, 0.075)
        wand.kasten(-0.27, 0.25, 0.24, 0.105)
        wand.kasten(0.00, 0.25, 0.17, 0.085)
        wand.kasten(0.29, 0.22, 0.22, 0.130)
        dach.vieleck([(-0.40, 0.353), (-0.36, 0.425), (-0.18, 0.425), (-0.14, 0.353)])
        dach.vieleck([(-0.095, 0.333), (-0.06, 0.385), (0.06, 0.385), (0.095, 0.333)])
        dach.vieleck([(0.17, 0.348), (0.205, 0.445), (0.375, 0.445), (0.41, 0.348)])
        // Sinwellturm, rund mit auskragendem Kranz.
        wand.kasten(0.115, 0.25, 0.070, 0.255)
        wand.kasten(0.115, 0.49, 0.092, 0.035)
        dach.vieleck([(0.062, 0.524), (0.115, 0.625), (0.168, 0.524)])
        dach.kasten(0.115, 0.60, 0.005, 0.055)
        // Heidenturm und Fünfeckturm.
        wand.kasten(-0.125, 0.25, 0.058, 0.195)
        dach.vieleck([(-0.160, 0.443), (-0.125, 0.525), (-0.090, 0.443)])
        wand.kasten(0.435, 0.20, 0.072, 0.215)
        dach.vieleck([(0.393, 0.413), (0.435, 0.482), (0.477, 0.413)])
        for dx in stride(from: -0.36, through: -0.18, by: 0.045) as StrideThrough<CGFloat> { licht.kasten(dx, 0.295, 0.014, 0.030) }
        for dx in stride(from: 0.21, through: 0.37, by: 0.04) as StrideThrough<CGFloat> { licht.kasten(dx, 0.262, 0.013, 0.024); licht.kasten(dx, 0.308, 0.013, 0.020) }
        for h in [0.30, 0.37, 0.44] as [CGFloat] { licht.kasten(0.115, h, 0.010, 0.022) }
        for dx in [0.088, 0.115, 0.142] as [CGFloat] { licht.kasten(dx, 0.503, 0.010, 0.014) }
        licht.kasten(-0.125, 0.395, 0.012, 0.024)
        licht.kasten(0.435, 0.365, 0.012, 0.022)
        for dx in [-0.04, 0.0, 0.04] as [CGFloat] { licht.kasten(dx, 0.285, 0.012, 0.030) }
        c.fill(wand.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#f0a888"), Color(hex: "#7c4868")]), startPoint: wand.p(-0.3, 0.5), endPoint: wand.p(0.3, 0.2)))
        c.fill(dach.pfad, with: .color(Color(hex: "#5a2c50")))
        c.fill(licht.pfad, with: .color(Color(hex: "#ffe0a0")))
    }

    private static func haus(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat, _ b: CGFloat, _ h: CGFloat, _ nr: Int) {
        var wand = Stift(x, y, m), dach = Stift(x, y, m)
        let o = h + b * 0.95
        wand.vieleck([(-b / 2, 0), (-b / 2, h), (0, o), (b / 2, h), (b / 2, 0)])
        c.fill(wand.pfad, with: .color(Color(hex: ["#c8907c", "#b07a80", "#d4a088"][nr % 3])))
        // Balken: Querhölzer, Ständer und Streben.
        var holz = Path()
        for t in [h * 0.5, h, h + (o - h) * 0.36, h + (o - h) * 0.68] {
            let w = t <= h ? b / 2 : b / 2 * (o - t) / (o - h)
            holz.move(to: wand.p(-w, t)); holz.addLine(to: wand.p(w, t))
        }
        for dx in [-b * 0.48, -b * 0.16, b * 0.16, b * 0.48] { holz.move(to: wand.p(dx, 0)); holz.addLine(to: wand.p(dx, h)) }
        for s in [-1, 1] as [CGFloat] {
            holz.move(to: wand.p(s * b * 0.16, h)); holz.addLine(to: wand.p(s * b * 0.16, h + (o - h) * 0.36))
            holz.move(to: wand.p(s * b * 0.48, h * 0.5)); holz.addLine(to: wand.p(s * b * 0.18, h))
        }
        c.stroke(holz, with: .color(Color(hex: "#4c2444")), lineWidth: max(1, m * 0.005))
        dach.vieleck([(-b / 2 - 0.012, h - 0.010), (0, o + 0.014), (b / 2 + 0.012, h - 0.010), (b / 2 - 0.004, h - 0.010), (0, o - 0.010), (-b / 2 + 0.004, h - 0.010)])
        c.fill(dach.pfad, with: .color(Color(hex: "#5a2848")))
    }

    /// Hinter den Fenstern gehen nach und nach Lichter an und aus.
    static func leuchtet(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), y = boden(g, m)
        for h in haeuser(g, m) {
            for f in 0..<5 {
                let takt = zeit * 0.10 + Double((h.nr * 13 + f * 29) % 17) * 0.9
                let an = min(1, max(0.12, 0.5 + 1.4 * sin(takt)))
                var s = Stift(h.x, y + m * 0.02, m)
                let dx = f == 4 ? 0 : (f % 2 == 0 ? -h.breit * 0.32 : h.breit * 0.32)
                s.kasten(dx, f == 4 ? h.hoch + 0.012 : (f < 2 ? h.hoch * 0.14 : h.hoch * 0.60), 0.022, 0.026)
                c.fill(s.pfad, with: .color(Color(hex: "#5a3454")))
                c.fill(s.pfad, with: .color(Color(hex: "#ffd488").opacity(an)))
            }
        }
    }
}

/// Karlsbrücke mit Altstädter Turm, darüber die Burg mit dem Veitsdom.
private enum Moldau {
    private static func wasser(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.17 }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), y = wasser(g, m)
        huegel(&c, g, y, m)
        burg(&c, g.width * 0.42, y + m * 0.0, m)
        c.fill(Path(CGRect(x: 0, y: y, width: g.width, height: g.height - y)),
               with: .linearGradient(Gradient(colors: [Color(hex: "#a8788c"), Color(hex: "#1c1a4c")]), startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: g.height)))
        bruecke(&c, g, y, m)
    }

    private static func huegel(_ c: inout GraphicsContext, _ g: CGSize, _ y: CGFloat, _ m: CGFloat) {
        var h = Path()
        h.move(to: CGPoint(x: 0, y: y))
        h.addLine(to: CGPoint(x: 0, y: y - m * 0.17))
        h.addCurve(to: CGPoint(x: g.width * 0.42, y: y - m * 0.27), control1: CGPoint(x: g.width * 0.14, y: y - m * 0.20), control2: CGPoint(x: g.width * 0.24, y: y - m * 0.27))
        h.addCurve(to: CGPoint(x: g.width, y: y - m * 0.10), control1: CGPoint(x: g.width * 0.66, y: y - m * 0.27), control2: CGPoint(x: g.width * 0.78, y: y - m * 0.11))
        h.addLine(to: CGPoint(x: g.width, y: y))
        c.fill(h, with: .linearGradient(Gradient(colors: [Color(hex: "#7c5484"), Color(hex: "#54406e")]), startPoint: CGPoint(x: 0, y: y - m * 0.27), endPoint: CGPoint(x: 0, y: y)))
    }

    private static func burg(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var wand = Stift(x, y, m), dach = Stift(x, y, m), licht = Stift(x, y, m), dom = Stift(x, y, m)
        // Veitsdom: zwei Westtürme, hoher Südturm, langes Dach.
        dom.kasten(0.06, 0.28, 0.24, 0.145)
        dom.vieleck([(-0.06, 0.42), (-0.045, 0.465), (0.155, 0.465), (0.18, 0.42)])
        for dx in [-0.085, -0.035] as [CGFloat] {
            dom.kasten(dx, 0.28, 0.036, 0.205)
            dom.vieleck([(dx - 0.021, 0.485), (dx, 0.600), (dx + 0.021, 0.485)])
        }
        dom.kasten(0.045, 0.28, 0.050, 0.255)
        dom.vieleck([(0.018, 0.535), (0.028, 0.572), (0.039, 0.585), (0.045, 0.665), (0.051, 0.585), (0.062, 0.572), (0.072, 0.535)])
        for dx in stride(from: 0.085, through: 0.18, by: 0.024) as StrideThrough<CGFloat> { dom.vieleck([(dx - 0.006, 0.42), (dx, 0.452), (dx + 0.006, 0.42)]) }
        c.fill(dom.pfad, with: .color(Color(hex: "#4a3468")))
        for (mitte, breit, hoch) in [(-0.30, 0.34, 0.095), (0.06, 0.38, 0.080), (0.40, 0.30, 0.090)] as [(CGFloat, CGFloat, CGFloat)] {
            wand.kasten(mitte, 0.225, breit, hoch)
            let o = 0.225 + hoch, b = breit / 2
            dach.vieleck([(mitte - b - 0.005, o), (mitte - b + 0.02, o + 0.030), (mitte + b - 0.02, o + 0.030), (mitte + b + 0.005, o)])
            for dx in stride(from: -b + 0.02, through: b - 0.019, by: 0.025) as StrideThrough<CGFloat> {
                licht.kasten(mitte + dx, 0.245, 0.010, 0.016)
                licht.kasten(mitte + dx, 0.278, 0.010, 0.016)
            }
        }
        c.fill(wand.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#f8d4a8"), Color(hex: "#b0808c")]), startPoint: wand.p(0, 0.32), endPoint: wand.p(0, 0.22)))
        c.fill(dach.pfad, with: .color(Color(hex: "#a8545c")))
        c.fill(licht.pfad, with: .color(Color(hex: "#7c5070")))
    }

    private static func bruecke(_ c: inout GraphicsContext, _ g: CGSize, _ y: CGFloat, _ m: CGFloat) {
        let oben = y - m * 0.078, unten = y + m * 0.030, weite = m * 0.215
        var koerper = Path(CGRect(x: -10, y: oben, width: g.width + 20, height: unten - oben))
        var i = CGFloat(0.10)
        var pfeiler: [CGFloat] = []
        while i * weite < g.width + weite {
            let x = i * weite
            koerper.addPath(Path { p in
                p.move(to: CGPoint(x: x - weite * 0.38, y: unten + 1))
                p.addLine(to: CGPoint(x: x - weite * 0.38, y: y + m * 0.004))
                p.addQuadCurve(to: CGPoint(x: x + weite * 0.38, y: y + m * 0.004), control: CGPoint(x: x, y: oben - m * 0.022))
                p.addLine(to: CGPoint(x: x + weite * 0.38, y: unten + 1))
                p.closeSubpath()
            })
            pfeiler.append(x + weite / 2)
            i += 1
        }
        c.fill(koerper, with: .linearGradient(Gradient(colors: [Color(hex: "#d49a8c"), Color(hex: "#6c4868")]), startPoint: CGPoint(x: 0, y: oben), endPoint: CGPoint(x: 0, y: unten)), style: FillStyle(eoFill: true))
        for x in pfeiler {
            // Eisbrecher am Pfeiler und darüber eine Heiligenfigur.
            var s = Stift(x, y, m)
            s.vieleck([(-0.034, -0.040), (-0.026, 0.030), (0, 0.052), (0.026, 0.030), (0.034, -0.040)])
            s.kasten(0, 0.070, 0.020, 0.020)
            s.vieleck([(-0.011, 0.090), (-0.008, 0.124), (0.008, 0.124), (0.011, 0.090)])
            s.pfad.addEllipse(in: CGRect(x: x - m * 0.007, y: y - m * 0.140, width: m * 0.014, height: m * 0.016))
            c.fill(s.pfad, with: .color(Color(hex: "#3c2a54")))
        }
        turm(&c, g.width * 0.86, oben + m * 0.006, m)
    }

    private static func turm(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        s.kasten(0, 0, 0.150, 0.235)
        s.kasten(0, 0.232, 0.166, 0.018)
        s.vieleck([(-0.062, 0.25), (-0.030, 0.395), (0.030, 0.395), (0.062, 0.25)])
        for dx in [-0.070, 0.070] as [CGFloat] { s.vieleck([(dx - 0.015, 0.25), (dx - 0.012, 0.285), (dx, 0.350), (dx + 0.012, 0.285), (dx + 0.015, 0.25)]) }
        for dx in [-0.024, 0.024] as [CGFloat] { s.kasten(dx, 0.39, 0.004, 0.040) }
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#584070"), Color(hex: "#2e2148")]), startPoint: s.p(-0.08, 0.3), endPoint: s.p(0.08, 0)))
        var tor = Path()
        tor.move(to: s.p(-0.036, 0)); tor.addLine(to: s.p(-0.036, 0.055))
        tor.addQuadCurve(to: s.p(0, 0.110), control: s.p(-0.034, 0.088))
        tor.addQuadCurve(to: s.p(0.036, 0.055), control: s.p(0.034, 0.088))
        tor.addLine(to: s.p(0.036, 0)); tor.closeSubpath()
        c.fill(tor, with: .color(Color(hex: "#ffc880")))
        var licht = Stift(x, y, m)
        for dx in [-0.040, 0, 0.040] as [CGFloat] { licht.kasten(dx, 0.140, 0.014, 0.030); licht.kasten(dx, 0.190, 0.012, 0.024) }
        c.fill(licht.pfad, with: .color(Color(hex: "#ffdc98")))
    }

    static func fliesst(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), y = wasser(g, m)
        // Laternen auf der Brücke, ihr Licht zittert leicht.
        var n = 0, x = m * 0.0215
        while x < g.width {
            let hell = 0.75 + 0.25 * sin(zeit * 1.3 + Double(n) * 2.1)
            let p = CGPoint(x: x, y: y - m * 0.118), r = m * 0.030
            var mast = Stift(x, y, m)
            mast.kasten(0, 0.066, 0.004, 0.050)
            c.fill(mast.pfad, with: .color(Color(hex: "#2e2148")))
            c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                   with: .radialGradient(Gradient(colors: [Color(hex: "#ffe0a0").opacity(hell * 0.9), .clear]), center: p, startRadius: 0, endRadius: r))
            x += m * 0.215; n += 1
        }
        Kueste.welle(&c, g, oben: y + m * 0.045, hub: m * 0.005, laenge: m * 0.5, zeit * 0.05, Color(hex: "#5a4880"))
        schiff(&c, g.width + m * 0.4 - (g.width + m * 0.8) * ((zeit + 90) / 260).truncatingRemainder(dividingBy: 1), y + m * 0.088 + m * 0.002 * sin(zeit), m)
        Kueste.welle(&c, g, oben: y + m * 0.090, hub: m * 0.006, laenge: m * 0.8, 1.1 - zeit * 0.05, Color(hex: "#38306c"))
        Kueste.welle(&c, g, oben: y + m * 0.140, hub: m * 0.008, laenge: m * 1.0, 0.5 + zeit * 0.06, Color(hex: "#1c1a48"))
    }

    private static func schiff(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        s.vieleck([(-0.165, 0.026), (0.150, 0.026), (0.135, -0.010), (-0.140, -0.010)])
        c.fill(s.pfad, with: .color(Color(hex: "#f4e4e0")))
        var d = Stift(x, y, m)
        d.kasten(0.01, 0.026, 0.230, 0.030)
        d.kasten(0.01, 0.056, 0.250, 0.006)
        c.fill(d.pfad, with: .color(Color(hex: "#7c3c54")))
        var l = Stift(x, y, m)
        for dx in stride(from: -0.090, through: 0.111, by: 0.025) as StrideThrough<CGFloat> { l.kasten(dx, 0.032, 0.016, 0.017) }
        c.fill(l.pfad, with: .color(Color(hex: "#ffe2a0")))
    }
}

/// Drei Zinnen im Abendrot, davor eine Alm mit Kirchlein; eine Gondel schwebt zu Tal.
private enum DreiZinnen {
    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), y = g.height - m * 0.10
        kette(&c, g, y, m)
        zinnen(&c, g.width * 0.52, y, m)
        alm(&c, g, y, m)
        kirche(&c, min(g.width * 0.20, m * 0.42), y + m * 0.005, m)
    }

    private static func kette(_ c: inout GraphicsContext, _ g: CGSize, _ y: CGFloat, _ m: CGFloat) {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: y))
        var x = CGFloat(0), n = 0
        let hoch: [CGFloat] = [0.24, 0.33, 0.27, 0.38, 0.30, 0.22, 0.31, 0.25, 0.36, 0.28]
        while x < g.width + m * 0.1 {
            p.addLine(to: CGPoint(x: x, y: y - m * hoch[n % hoch.count]))
            x += m * (0.07 + 0.03 * CGFloat(n % 3)); n += 1
        }
        p.addLine(to: CGPoint(x: g.width + m * 0.1, y: y))
        c.fill(p, with: .linearGradient(Gradient(colors: [Color(hex: "#a8789c"), Color(hex: "#7c6498")]), startPoint: CGPoint(x: 0, y: y - m * 0.38), endPoint: CGPoint(x: 0, y: y)))
    }

    private static let tuerme: [[(CGFloat, CGFloat)]] = [
        [(-0.335, 0.20), (-0.320, 0.345), (-0.300, 0.365), (-0.290, 0.440), (-0.262, 0.478), (-0.240, 0.462), (-0.215, 0.492), (-0.190, 0.440), (-0.172, 0.405), (-0.160, 0.20)],
        [(-0.135, 0.20), (-0.128, 0.420), (-0.108, 0.470), (-0.098, 0.565), (-0.060, 0.612), (-0.020, 0.622), (0.012, 0.590), (0.040, 0.575), (0.062, 0.490), (0.080, 0.455), (0.094, 0.20)],
        [(0.118, 0.20), (0.128, 0.400), (0.146, 0.430), (0.158, 0.505), (0.190, 0.535), (0.222, 0.518), (0.244, 0.455), (0.268, 0.430), (0.282, 0.345), (0.305, 0.20)],
    ]

    private static func zinnen(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        for t in tuerme {
            var s = Stift(x, y, m)
            s.vieleck(t)
            c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#ffc8a0"), Color(hex: "#e88878"), Color(hex: "#94587c")]), startPoint: s.p(0, 0.60), endPoint: s.p(0, 0.20)))
            // Rechte Flanke im Schatten, dazu ein paar Risse im Fels.
            var k = c
            k.clip(to: s.pfad)
            let l = t.first!.0, r = t.last!.0, b = r - l
            var schatten = Stift(x, y, m)
            schatten.vieleck([(l + b * 0.62, 0.66), (l + b * 0.56, 0.50), (l + b * 0.68, 0.40), (l + b * 0.60, 0.30), (l + b * 0.72, 0.18), (r + 0.02, 0.18), (r + 0.02, 0.66)])
            k.fill(schatten.pfad, with: .color(Color(hex: "#6c4478").opacity(0.55)))
            var risse = Path()
            for (f, h, lang) in [(0.16, 0.24, 0.07), (0.30, 0.30, 0.09), (0.44, 0.25, 0.06), (0.36, 0.43, 0.08), (0.52, 0.36, 0.07), (0.84, 0.27, 0.08)] as [(CGFloat, CGFloat, CGFloat)] {
                risse.move(to: s.p(l + b * f, h)); risse.addLine(to: s.p(l + b * (f + 0.05), h + lang * 0.55)); risse.addLine(to: s.p(l + b * (f + 0.03), h + lang))
            }
            k.stroke(risse, with: .color(Color(hex: "#8c5078").opacity(0.45)), lineWidth: max(1, m * 0.003))
        }
        var schutt = Stift(x, y, m)
        schutt.vieleck([(-0.75, 0), (-0.48, 0.13), (-0.345, 0.225), (-0.24, 0.255), (-0.145, 0.222), (-0.02, 0.265), (0.10, 0.222), (0.20, 0.250), (0.315, 0.215), (0.47, 0.12), (0.78, 0)])
        c.fill(schutt.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#c89098"), Color(hex: "#6c5088")]), startPoint: schutt.p(0, 0.26), endPoint: schutt.p(0, 0)))
    }

    private static func alm(_ c: inout GraphicsContext, _ g: CGSize, _ y: CGFloat, _ m: CGFloat) {
        func hang(_ h: [CGFloat], _ farbe: String) {
            var p = Path()
            p.move(to: CGPoint(x: 0, y: g.height)); p.addLine(to: CGPoint(x: 0, y: y - m * h[0]))
            p.addCurve(to: CGPoint(x: g.width, y: y - m * h[3]), control1: CGPoint(x: g.width * 0.35, y: y - m * h[1]), control2: CGPoint(x: g.width * 0.65, y: y - m * h[2]))
            p.addLine(to: CGPoint(x: g.width, y: g.height))
            c.fill(p, with: .color(Color(hex: farbe)))
        }
        hang([0.10, 0.05, 0.03, 0.12], "#4c3c74")
        // Lärchen in kleinen Gruppen.
        var baum = Path(), x = CGFloat(0), n = 0
        while x < g.width {
            if n % 5 < 3 {
                let h = m * (0.065 + 0.018 * CGFloat((n * 7) % 3)), u = y - m * 0.035
                baum.move(to: CGPoint(x: x - h * 0.24, y: u)); baum.addLine(to: CGPoint(x: x, y: u - h)); baum.addLine(to: CGPoint(x: x + h * 0.24, y: u)); baum.closeSubpath()
            }
            x += m * 0.036; n += 1
        }
        c.fill(baum, with: .color(Color(hex: "#3a2c60")))
        hang([0.01, 0.06, 0.02, 0.03], "#2c2454")
    }

    private static func kirche(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var wand = Stift(x, y, m), dach = Stift(x, y, m), licht = Stift(x, y, m)
        wand.kasten(0.045, 0, 0.110, 0.070)
        wand.kasten(-0.030, 0, 0.040, 0.130)
        dach.vieleck([(-0.016, 0.068), (0.004, 0.116), (0.088, 0.116), (0.108, 0.068)])
        // Zwiebelturm.
        var haube = Path()
        haube.move(to: dach.p(-0.053, 0.130))
        haube.addCurve(to: dach.p(-0.030, 0.205), control1: dach.p(-0.078, 0.170), control2: dach.p(-0.034, 0.165))
        haube.addCurve(to: dach.p(-0.007, 0.130), control1: dach.p(-0.026, 0.165), control2: dach.p(0.018, 0.170))
        haube.closeSubpath()
        dach.kasten(-0.030, 0.20, 0.003, 0.028)
        dach.kasten(-0.030, 0.214, 0.014, 0.003)
        licht.kasten(-0.030, 0.092, 0.011, 0.020)
        for dx in [0.022, 0.050, 0.078] as [CGFloat] { licht.kasten(dx, 0.026, 0.011, 0.024) }
        c.fill(wand.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#fff0e6"), Color(hex: "#c09cb0")]), startPoint: wand.p(-0.05, 0.1), endPoint: wand.p(0.1, 0)))
        c.fill(dach.pfad, with: .color(Color(hex: "#8c3c50")))
        c.fill(haube, with: .color(Color(hex: "#8c3c50")))
        c.fill(licht.pfad, with: .color(Color(hex: "#ffc878")))
    }

    static func schwebt(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), y = g.height - m * 0.10
        let a = CGPoint(x: -m * 0.05, y: y - m * 0.20), b = CGPoint(x: g.width + m * 0.05, y: y - m * 0.44)
        func seil(_ t: CGFloat) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t + m * 0.16 * t * (1 - t))
        }
        var linie = Path()
        linie.move(to: a)
        for i in 1...24 { linie.addLine(to: seil(CGFloat(i) / 24)) }
        c.stroke(linie, with: .color(Color(hex: "#3a2c60").opacity(0.75)), lineWidth: max(1, m * 0.0028))
        for n in 0..<3 {
            let t = CGFloat(((zeit + 20) / 150 + Double(n) / 3).truncatingRemainder(dividingBy: 1)), p = seil(1 - t)
            var k = c
            k.translateBy(x: p.x, y: p.y)
            k.rotate(by: .radians(sin(zeit * 0.9 + Double(n) * 2) * 0.035))
            var arm = Stift(0, 0, m)
            arm.kasten(0, -0.030, 0.004, 0.032)
            k.fill(arm.pfad, with: .color(Color(hex: "#3a2c60")))
            k.fill(Path(roundedRect: CGRect(x: -m * 0.024, y: m * 0.028, width: m * 0.048, height: m * 0.044), cornerRadius: m * 0.010), with: .color(Color(hex: "#c84858")))
            k.fill(Path(roundedRect: CGRect(x: -m * 0.019, y: m * 0.034, width: m * 0.038, height: m * 0.018), cornerRadius: m * 0.004), with: .color(Color(hex: "#ffe4b8")))
        }
    }
}
