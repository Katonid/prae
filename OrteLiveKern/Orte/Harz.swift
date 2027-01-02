import SwiftUI

extension Ort {
    static let harz = Ort(
        id: "harz",
        name: "Harz",
        liste: URL(string: "https://katonid.github.io/prae/harz-webcams/kameras.js")!,
        akzent: Color(hex: "#ffb07c"),
        aufAkzent: Color(hex: "#2b1508"),
        grund: Color(hex: "#0f1428"),
        himmel: [Color(hex: "#2b3566"), Color(hex: "#4b3b66")],
        silhouette: Berge.male,
        land: "Mittelgebirge")
}

/// Weiche Bergrücken hintereinander.
enum Berge {
    static func male(_ c: inout GraphicsContext, _ g: CGSize) {
        let h = g.height * 0.45
        kette(&c, g, h, [0.5, 0.67, 0.83, 0.86, 0.76, 0.59, 0.52], Color(hex: "#11162e").opacity(0.45))
        kette(&c, g, h, [0.36, 0.46, 0.41, 0.51, 0.40, 0.51, 0.43], Color(hex: "#0e1227").opacity(0.7))
        kette(&c, g, h, [0.18, 0.24, 0.20, 0.27, 0.21, 0.19, 0.26], Color(hex: "#0a0d1e"))
    }

    /// `hoehen` als Anteil von `h`, gleichmäßig über die Breite verteilt.
    static func kette(_ c: inout GraphicsContext, _ g: CGSize, _ h: CGFloat, _ hoehen: [CGFloat], _ farbe: Color) {
        let p = hoehen.enumerated().map {
            CGPoint(x: CGFloat($0.offset) * g.width / CGFloat(hoehen.count - 1), y: g.height - $0.element * h)
        }
        c.fill(Path { w in
            w.move(to: CGPoint(x: 0, y: g.height))
            w.addLine(to: p[0])
            for i in 1..<p.count {
                let mitte = (p[i - 1].x + p[i].x) / 2
                w.addCurve(to: p[i], control1: CGPoint(x: mitte, y: p[i - 1].y), control2: CGPoint(x: mitte, y: p[i].y))
            }
            w.addLine(to: CGPoint(x: g.width, y: g.height))
            w.closeSubpath()
        }, with: .color(farbe))
    }
}
