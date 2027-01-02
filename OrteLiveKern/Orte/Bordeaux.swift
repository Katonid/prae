import SwiftUI

extension Ort {
    static let bordeaux = Ort(
        id: "bordeaux",
        name: "Bordeaux & Royan",
        liste: URL(string: "https://katonid.github.io/prae/regionen-webcams/bordeaux.js")!,
        akzent: Color(hex: "#ff9db0"),
        aufAkzent: Color(hex: "#350a18"),
        grund: Color(hex: "#150f30"),
        himmel: [Color(hex: "#262a70"), Color(hex: "#704478"), Color(hex: "#e08a70")],
        silhouette: Gironde.male,
        bewegt: Gironde.faehrt,
        land: "Küste")
}

/// Place de la Bourse am Ufer, ein Fischerhaus mit Senknetz und draußen der Leuchtturm von Cordouan.
private enum Gironde {
    private static func wasser(_ g: CGSize, _ m: CGFloat) -> CGFloat { g.height - m * 0.20 }
    private static func netzhaus(_ g: CGSize, _ m: CGFloat) -> CGFloat { min(g.width * 0.48, g.width * 0.86 - m * 0.42) }

    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let m = Fels.mass(g), y = wasser(g, m)
        c.fill(Path(CGRect(x: 0, y: y, width: g.width, height: g.height - y)),
               with: .linearGradient(Gradient(colors: [Color(hex: "#9c6c8c"), Color(hex: "#241c50")]), startPoint: CGPoint(x: 0, y: y), endPoint: CGPoint(x: 0, y: g.height)))
        bourse(&c, min(g.width * 0.14, m * 0.34), y + m * 0.01, m)
        cordouan(&c, g.width * 0.86, y + m * 0.05, m)
        pfahlhaus(&c, netzhaus(g, m), y + m * 0.05, m)
    }

    private static func bourse(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var turm = Stift(x, y, m)
        turm.kasten(-0.22, 0.05, 0.060, 0.20)
        turm.vieleck([(-0.25, 0.25), (-0.22, 0.46), (-0.19, 0.25)])
        c.fill(turm.pfad, with: .color(Color(hex: "#5c4078")))
        var wand = Stift(x, y, m), dach = Stift(x, y, m), licht = Stift(x, y, m)
        for (mitte, breit, hoch) in [(-0.40, 0.44, 0.145), (0.0, 0.26, 0.165), (0.36, 0.36, 0.145)] as [(CGFloat, CGFloat, CGFloat)] {
            wand.kasten(mitte, 0.02, breit, hoch)
            let o = hoch + 0.02, b = breit / 2
            dach.vieleck([(mitte - b - 0.006, o), (mitte - b + 0.022, o + 0.052), (mitte + b - 0.022, o + 0.052), (mitte + b + 0.006, o)])
            for dx in stride(from: -b + 0.024, through: b - 0.023, by: 0.0325) as StrideThrough<CGFloat> {
                licht.kasten(mitte + dx, 0.030, 0.014, 0.032)
                licht.kasten(mitte + dx, 0.082, 0.014, 0.034)
                licht.kasten(mitte + dx, 0.130, 0.012, 0.018)
            }
        }
        // Mittelbau mit Giebel und Uhr.
        dach.vieleck([(-0.075, 0.185), (0, 0.235), (0.075, 0.185)])
        dach.kasten(0, 0.225, 0.036, 0.045)
        dach.vieleck([(-0.022, 0.27), (0, 0.305), (0.022, 0.27)])
        c.fill(wand.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#f4c8a0"), Color(hex: "#8c5c80")]), startPoint: wand.p(0, 0.18), endPoint: wand.p(0, 0)))
        c.fill(dach.pfad, with: .color(Color(hex: "#40386c")))
        c.fill(licht.pfad, with: .color(Color(hex: "#fff0b8")))
        var kai = Stift(x, y, m)
        kai.vieleck([(-1.0, -0.02), (-1.0, 0.022), (0.58, 0.022), (0.64, -0.02)])
        c.fill(kai.pfad, with: .color(Color(hex: "#3a2c5c")))
    }

    /// Prächtiger Leuchtturm aus der Renaissance, mitten in der Mündung.
    private static func cordouan(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var fels = Stift(x, y, m)
        fels.vieleck([(-0.22, -0.03), (-0.17, 0.012), (-0.06, 0.026), (0.10, 0.022), (0.19, 0.006), (0.24, -0.03)])
        c.fill(fels.pfad, with: .color(Color(hex: "#3c2c5c")))
        var s = Stift(x, y, m)
        s.vieleck([(-0.135, 0.01), (-0.128, 0.072), (0.128, 0.072), (0.135, 0.01)])
        s.kasten(0, 0.072, 0.136, 0.082)
        s.kasten(0, 0.154, 0.150, 0.010)
        s.kasten(0, 0.164, 0.108, 0.060)
        s.kasten(0, 0.224, 0.120, 0.008)
        s.vieleck([(-0.042, 0.232), (-0.028, 0.455), (0.028, 0.455), (0.042, 0.232)])
        s.kasten(0, 0.455, 0.078, 0.011)
        c.fill(s.pfad, with: .linearGradient(Gradient(colors: [Color(hex: "#fff0e4"), Color(hex: "#98789c")]), startPoint: s.p(-0.07, 0), endPoint: s.p(0.10, 0)))
        var licht = Stift(x, y, m)
        licht.kasten(0, 0.466, 0.040, 0.046)
        c.fill(licht.pfad, with: .color(Color(hex: "#ffe9a0")))
        var dunkel = Stift(x, y, m)
        dunkel.vieleck([(-0.028, 0.512), (0, 0.556), (0.028, 0.512)])
        dunkel.kasten(0, 0.55, 0.005, 0.028)
        dunkel.kasten(0, 0.010, 0.026, 0.044)
        for h in [0.27, 0.32, 0.37, 0.42] as [CGFloat] { dunkel.kasten(0, h, 0.009, 0.016) }
        for dx in [-0.040, 0, 0.040] as [CGFloat] { dunkel.kasten(dx, 0.098, 0.014, 0.030) }
        for dx in [-0.028, 0.028] as [CGFloat] { dunkel.kasten(dx, 0.182, 0.012, 0.024) }
        for dx in [-0.095, -0.06, 0.06, 0.095] as [CGFloat] { dunkel.kasten(dx, 0.032, 0.012, 0.018) }
        c.fill(dunkel.pfad, with: .color(Color(hex: "#54386c")))
    }

    private static func pfahlhaus(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat) {
        var s = Stift(x, y, m)
        for dx in [-0.060, -0.022, 0.022, 0.060] as [CGFloat] { s.kasten(dx, -0.05, 0.007, 0.16) }
        s.vieleck([(-0.060, 0.0), (0.018, 0.10), (0.026, 0.10), (-0.052, 0.0)])
        s.kasten(0, 0.10, 0.17, 0.010)
        s.kasten(-0.01, 0.11, 0.10, 0.068)
        s.vieleck([(-0.074, 0.172), (-0.01, 0.216), (0.054, 0.172)])
        c.fill(s.pfad, with: .color(Color(hex: "#3c2858")))
        var licht = Stift(x, y, m)
        licht.kasten(-0.032, 0.132, 0.020, 0.024)
        licht.kasten(0.012, 0.132, 0.020, 0.024)
        c.fill(licht.pfad, with: .color(Color(hex: "#ffd084")))
    }

    static func faehrt(_ c: inout GraphicsContext, _ g: CGSize, _ zeit: TimeInterval) {
        let m = Fels.mass(g), y = wasser(g, m)
        // Das Senknetz hebt und senkt sich langsam.
        let n = Stift(netzhaus(g, m), y + m * 0.05, m), tief = CGFloat(0.045 + 0.035 * sin(zeit * 0.22))
        var netz = Path(), seil = Path()
        netz.addLines([n.p(0.075, tief), n.p(0.195, tief), n.p(0.135, tief - 0.040)])
        netz.closeSubpath()
        seil.addLines([n.p(0.050, 0.12), n.p(0.135, 0.20)])
        for dx in [0.075, 0.135, 0.195] as [CGFloat] { seil.move(to: n.p(0.135, tief + 0.055)); seil.addLine(to: n.p(dx, tief)) }
        seil.move(to: n.p(0.135, 0.20)); seil.addLine(to: n.p(0.135, tief + 0.055))
        c.fill(netz, with: .color(Color(hex: "#f0d0c8").opacity(0.45)))
        c.stroke(seil, with: .color(Color(hex: "#3c2858")), lineWidth: max(1, m * 0.004))
        Kueste.welle(&c, g, oben: y + m * 0.075, hub: m * 0.007, laenge: m * 0.6, zeit * 0.05, Color(hex: "#5c4480"))
        segler(&c, -m * 0.4 + (g.width + m * 0.8) * ((zeit + 130) / 240).truncatingRemainder(dividingBy: 1), y + m * 0.13, m, sin(zeit * 0.8) * 0.03)
        Kueste.welle(&c, g, oben: y + m * 0.125, hub: m * 0.010, laenge: m * 0.9, 1.2 - zeit * 0.06, Color(hex: "#3a2c68"))
        Kueste.welle(&c, g, oben: y + m * 0.20, hub: m * 0.012, laenge: m * 1.1, 0.4 + zeit * 0.07, Color(hex: "#1a1240"))
    }

    private static func segler(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ m: CGFloat, _ neigung: Double) {
        var k = c
        k.translateBy(x: x, y: y)
        k.rotate(by: .radians(neigung))
        var segel = Stift(0, 0, m)
        segel.vieleck([(0.004, 0.03), (0.004, 0.19), (0.075, 0.03)])
        k.fill(segel.pfad, with: .color(Color(hex: "#fff2ea")))
        var vorn = Stift(0, 0, m)
        vorn.vieleck([(-0.006, 0.03), (-0.006, 0.17), (-0.056, 0.03)])
        k.fill(vorn.pfad, with: .color(Color(hex: "#ff9c94")))
        var rumpf = Stift(0, 0, m)
        rumpf.vieleck([(-0.070, 0.022), (0.080, 0.022), (0.058, -0.012), (-0.055, -0.012)])
        k.fill(rumpf.pfad, with: .color(Color(hex: "#2c2050")))
    }
}
