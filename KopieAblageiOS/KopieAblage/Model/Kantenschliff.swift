import Foundation

/// Ein Graubild (8 Bit, Zeile 0 = oben) — Arbeitsgrundlage für den
/// Kantenschliff. Reine Foundation, mit Tests.
struct Graubild {
    let breite: Int
    let hoehe: Int
    let pixel: [UInt8]

    /// Helligkeit an einer Stelle (bilinear) — `nil` außerhalb des Bildes.
    func wert(_ x: Double, _ y: Double) -> Double? {
        guard x >= 0, y >= 0, x <= Double(breite - 1), y <= Double(hoehe - 1) else { return nil }
        let x0 = Int(x), y0 = Int(y)
        let x1 = min(x0 + 1, breite - 1), y1 = min(y0 + 1, hoehe - 1)
        let fx = x - Double(x0), fy = y - Double(y0)
        func p(_ a: Int, _ b: Int) -> Double { Double(pixel[b * breite + a]) }
        let oben = p(x0, y0) * (1 - fx) + p(x1, y0) * fx
        let unten = p(x0, y1) * (1 - fx) + p(x1, y1) * fx
        return oben * (1 - fy) + unten * fy
    }
}

/// Rückt die erkannten Ecken an den ECHTEN Blattrand.
///
/// Rückmeldung des Nutzers (1.0.6): „Ganz häufig schießt die App über das
/// Ziel hinaus, lässt einen etwas zu großen Rahmen, sodass auch der
/// Hintergrund erfasst wird." Apples Dokumenterkennung rechnet auf einer
/// groben Maske — die Ecken liegen oft ein paar Millimeter draußen.
///
/// Vorgehen je Kante: an 48 Stellen quer zur Kante messen (6 % des Blattes
/// nach innen, 2,5 % nach außen), wo es von hell (Papier) nach dunkel
/// (Hintergrund) geht. Zählt nur, wenn es draußen auch dunkel BLEIBT —
/// eine Textzeile nahe am Rand ist nach zwei, drei Bildpunkten wieder
/// Papier. Von mehreren Kandidaten gilt der äußerste. Durch die Funde eine
/// Gerade (mit Ausreißer-Abwurf), aus vier Geraden vier Ecken. Findet sich
/// eine Kante nicht sicher (heller Tisch, Bildrand), bleibt sie, wie sie
/// war. Lieber nichts ändern als falsch ändern.
enum Kantenschliff {
    static let stellen = 48
    /// Mindestsprung der Helligkeit (0…255).
    static let schwelle = 14.0

    struct Punkt { var x: Double, y: Double }

    static func verfeinert(_ v: Viereck, in bild: Graubild) -> Viereck {
        let w = Double(bild.breite), h = Double(bild.hoehe)
        guard w > 20, h > 20, v.istKonvex else { return v }
        let ecken = v.punkte.map { Punkt(x: $0.x * w, y: $0.y * h) }
        let mitte = Punkt(x: ecken.map(\.x).reduce(0, +) / 4, y: ecken.map(\.y).reduce(0, +) / 4)
        let groesse = sqrt(v.flaeche * w * h)
        let innen = max(8, 0.06 * groesse)
        let aussen = max(4, 0.025 * groesse)

        // Je Kante: Punkt und Richtung der (neuen) Geraden.
        var geraden: [(p: Punkt, r: Punkt)] = []
        for i in 0..<4 {
            let a = ecken[i], b = ecken[(i + 1) % 4]
            let lang = hypot(b.x - a.x, b.y - a.y)
            guard lang > 10 else { return v }
            let t = Punkt(x: (b.x - a.x) / lang, y: (b.y - a.y) / lang)
            var n = Punkt(x: -t.y, y: t.x)
            let m = Punkt(x: (a.x + b.x) / 2 - mitte.x, y: (a.y + b.y) / 2 - mitte.y)
            if n.x * m.x + n.y * m.y < 0 { n = Punkt(x: -n.x, y: -n.y) }

            var funde: [(u: Double, d: Double)] = []
            for k in 0..<stellen {
                let u = 0.08 + 0.84 * Double(k) / Double(stellen - 1)
                let basis = Punkt(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u)
                if let d = sprung(bild, basis: basis, n: n, t: t, innen: innen, aussen: aussen) {
                    funde.append((u, d))
                }
            }
            if let (d0, d1) = gerade(funde) {
                geraden.append((Punkt(x: a.x + n.x * d0, y: a.y + n.y * d0),
                                Punkt(x: (b.x + n.x * d1) - (a.x + n.x * d0), y: (b.y + n.y * d1) - (a.y + n.y * d0))))
            } else {
                geraden.append((a, Punkt(x: b.x - a.x, y: b.y - a.y)))
            }
        }

        // Ecke i liegt zwischen Kante i-1 und Kante i.
        var neu: [Eckpunkt] = []
        let weiteste = (innen + aussen) * 1.5
        for i in 0..<4 {
            let g1 = geraden[(i + 3) % 4], g2 = geraden[i]
            guard let s = schnitt(g1.p, g1.r, g2.p, g2.r),
                  hypot(s.x - ecken[i].x, s.y - ecken[i].y) <= weiteste else { return v }
            neu.append(Eckpunkt(x: min(max(s.x / w, 0), 1), y: min(max(s.y / h, 0), 1)))
        }
        let ergebnis = Viereck(obenLinks: neu[0], obenRechts: neu[1], untenRechts: neu[2], untenLinks: neu[3])
        guard ergebnis.istKonvex, ergebnis.flaeche >= v.flaeche * 0.6 else { return v }
        return ergebnis
    }

    /// Wo entlang der Normalen der Rand liegt (Abstand in Bildpunkten,
    /// positiv = nach außen) — oder `nil`.
    static func sprung(_ bild: Graubild, basis: Punkt, n: Punkt, t: Punkt,
                       innen: Double, aussen: Double) -> Double? {
        // Zum Prüfen „bleibt es draußen dunkel?" zehn Bildpunkte weiter
        // messen; der Rand selbst darf nur bis `aussen` liegen.
        let von = -Int(innen.rounded()), grenzeAussen = Int(aussen.rounded()), bis = grenzeAussen + 10
        var profil: [Double?] = []
        for d in von...bis {
            // Drei Bildpunkte längs der Kante gemittelt — glättet Rauschen.
            var summe = 0.0, zahl = 0.0
            for o in [-2.0, 0, 2] {
                if let x = bild.wert(basis.x + n.x * Double(d) + t.x * o, basis.y + n.y * Double(d) + t.y * o) {
                    summe += x
                    zahl += 1
                }
            }
            profil.append(zahl > 0 ? summe / zahl : nil)
        }
        func mittel(_ r: ClosedRange<Int>) -> Double? {
            let werte = r.compactMap { $0 >= 0 && $0 < profil.count ? profil[$0] : nil }
            return werte.count >= max(2, r.count / 2) ? werte.reduce(0, +) / Double(werte.count) : nil
        }
        // Sprung je Stelle: innen (davor) minus außen (dahinter).
        var spruenge: [(j: Int, g: Double)] = []
        for j in 3..<(profil.count - 3) {
            guard let vorn = mittel((j - 3)...(j - 1)), let hinten = mittel((j + 1)...(j + 3)) else { continue }
            spruenge.append((j, vorn - hinten))
        }
        guard let groesster = spruenge.filter({ von + $0.j <= grenzeAussen }).map(\.g).max(),
              groesster >= schwelle else { return nil }
        let grenze = max(schwelle, groesster * 0.55)
        // Örtliche Höchstwerte über der Grenze, deren Außenseite dunkel bleibt.
        var bester: Int?
        for (i, s) in spruenge.enumerated() where s.g >= grenze && von + s.j <= grenzeAussen {
            if i > 0, spruenge[i - 1].g > s.g { continue }
            if i + 1 < spruenge.count, spruenge[i + 1].g > s.g { continue }
            guard let papier = mittel((s.j - 10)...(s.j - 2)),
                  let draussen = mittel((s.j + 2)...(s.j + 10)),
                  papier - draussen >= schwelle * 0.7 else { continue }
            bester = s.j   // der äußerste gewinnt (Liste läuft nach außen)
        }
        guard let j = bester else { return nil }
        return Double(von + j)
    }

    /// Gerade d(u) = d0 + (d1 - d0)·u durch die Funde; Ausreißer fliegen
    /// raus. `nil`, wenn zu wenig übrig bleibt.
    static func gerade(_ funde: [(u: Double, d: Double)]) -> (Double, Double)? {
        var rest = funde
        for _ in 0..<3 {
            guard rest.count >= stellen * 2 / 5 else { return nil }
            let (d0, d1) = ausgleich(rest)
            let abweichung = rest.map { abs($0.d - (d0 + (d1 - d0) * $0.u)) }
            let mad = abweichung.sorted()[abweichung.count / 2]
            let erlaubt = max(2, 2.5 * mad)
            let behalten = zip(rest, abweichung).filter { $0.1 <= erlaubt }.map(\.0)
            if behalten.count == rest.count { return (d0, d1) }
            rest = behalten
        }
        return rest.count >= stellen * 2 / 5 ? ausgleich(rest) : nil
    }

    /// Kleinste Quadrate: d an den Stellen u = 0 und u = 1.
    static func ausgleich(_ f: [(u: Double, d: Double)]) -> (Double, Double) {
        let n = Double(f.count)
        let su = f.reduce(0) { $0 + $1.u }, sd = f.reduce(0) { $0 + $1.d }
        let suu = f.reduce(0) { $0 + $1.u * $1.u }, sud = f.reduce(0) { $0 + $1.u * $1.d }
        let nenner = n * suu - su * su
        guard abs(nenner) > 1e-9 else { return (sd / n, sd / n) }
        let steigung = (n * sud - su * sd) / nenner
        let achse = (sd - steigung * su) / n
        return (achse, achse + steigung)
    }

    static func schnitt(_ p: Punkt, _ r: Punkt, _ q: Punkt, _ s: Punkt) -> Punkt? {
        let kreuz = r.x * s.y - r.y * s.x
        guard abs(kreuz) > 1e-9 else { return nil }
        let t = ((q.x - p.x) * s.y - (q.y - p.y) * s.x) / kreuz
        return Punkt(x: p.x + r.x * t, y: p.y + r.y * t)
    }
}
