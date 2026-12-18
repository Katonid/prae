import Foundation

// MARK: - Papierformat

/// Papiergrößen, die bei Belegen vorkommen. Die Maße sind in mm,
/// hochkant (kurze × lange Seite).
///
/// Ein Scan verrät nur das SEITENVERHÄLTNIS, nicht die Größe: DIN A4, A5
/// und A6 sind alle 1 : 1,41. Deshalb schätzt `Formatschaetzung` die
/// Größe zusätzlich aus der Schrifthöhe — und die Druckvorschau lässt
/// alles nachstellen.
enum Papierformat: String, CaseIterable, Identifiable, Codable, Sendable {
    case a4, a5, a6, letter, bon80, bon58, foto9x13, foto10x15, foto13x18, eigen

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .a4: return "DIN A4"
        case .a5: return "DIN A5"
        case .a6: return "DIN A6"
        case .letter: return "US Letter"
        case .bon80: return "Kassenbon 80 mm"
        case .bon58: return "Kassenbon 58 mm"
        case .foto9x13: return "Foto 9 × 13"
        case .foto10x15: return "Foto 10 × 15"
        case .foto13x18: return "Foto 13 × 18"
        case .eigen: return "Eigene Größe"
        }
    }

    var hinweis: String {
        switch self {
        case .a4: return "210 × 297 mm · Rechnung, Brief"
        case .a5: return "148 × 210 mm · Quittung, halbe Seite"
        case .a6: return "105 × 148 mm · Rezept, Postkarte"
        case .letter: return "216 × 279 mm · aus den USA"
        case .bon80: return "8 cm breit · Supermarkt, Tankstelle"
        case .bon58: return "5,8 cm breit · Kartenterminal, Parkschein"
        case .foto9x13: return "89 × 127 mm"
        case .foto10x15: return "102 × 152 mm · Standardabzug"
        case .foto13x18: return "127 × 178 mm"
        case .eigen: return "wie geschätzt bzw. eingestellt"
        }
    }

    /// Kurze und lange Seite in mm; `nil`, wenn nur die Breite feststeht
    /// (Bon) oder gar nichts (eigene Größe).
    var masse: (kurz: Double, lang: Double)? {
        switch self {
        case .a4: return (210, 297)
        case .a5: return (148, 210)
        case .a6: return (105, 148)
        case .letter: return (215.9, 279.4)
        case .foto9x13: return (89, 127)
        case .foto10x15: return (102, 152)
        case .foto13x18: return (127, 178)
        case .bon80, .bon58, .eigen: return nil
        }
    }

    /// Fotoabzüge — nur zur Wahl, die Schätzung schlägt sie nie vor
    /// (13 × 18 sähe sonst aus wie A4).
    var istFoto: Bool {
        switch self {
        case .foto9x13, .foto10x15, .foto13x18: return true
        default: return false
        }
    }

    /// Das Format, das eine bekannte Größe (mm) hat — auf 2 mm genau,
    /// hochkant oder quer. Für PDFs, deren Seiten ihre Größe mitbringen.
    static func passend(breite: Double, hoehe: Double) -> Papierformat? {
        let kurz = min(breite, hoehe), lang = max(breite, hoehe)
        for f in allCases {
            if let m = f.masse, abs(m.kurz - kurz) <= 2, abs(m.lang - lang) <= 2 { return f }
            if let b = f.bonBreite, abs(b - breite) <= 1, hoehe > breite * 1.8 { return f }
        }
        return nil
    }

    /// Feste Breite eines Bons in mm.
    var bonBreite: Double? {
        switch self {
        case .bon80: return 80
        case .bon58: return 58
        default: return nil
        }
    }

    /// Die Größe in mm, die ein Scan mit dem Seitenverhältnis `v`
    /// (Höhe : Breite) in diesem Format bekommt. Der Scan wird NIE verzerrt:
    /// Er wird so groß, dass er gerade in das Format passt, hochkant oder
    /// quer, wie er liegt. `nil` bei `.eigen` — dort gibt es nichts zu setzen.
    func groesse(seitenverhaeltnis v: Double) -> (breite: Double, hoehe: Double)? {
        let v = max(v, 0.05)
        if let b = bonBreite { return (b, b * v) }
        guard let m = masse else { return nil }
        let quer = v < 1
        let fb = quer ? m.lang : m.kurz
        let fh = quer ? m.kurz : m.lang
        let breite = min(fb, fh / v)
        return (breite, breite * v)
    }
}

// MARK: - Schätzung

/// Was die App über die echte Größe eines Scans vermutet.
struct Schaetzung: Equatable, Sendable {
    var format: Papierformat
    var breite: Double
    var hoehe: Double
    /// Ein Satz für die Vorschau: warum diese Größe.
    var grund: String
    /// Passten Seitenverhältnis UND Schriftgröße zusammen?
    var sicher: Bool
}

/// Schätzt die Originalgröße eines entzerrten Scans.
///
/// 1. Lang und schmal (Höhe > 1,8 × Breite): Kassenbon — 80 mm breit, oder
///    58 mm, wenn die Schrift dafür spricht.
/// 2. Sonst die Formate, deren Seitenverhältnis bis auf 6 % passt (A4, A5,
///    A6, Letter, jeweils hochkant oder quer).
/// 3. Unter diesen entscheidet die SCHRIFTHÖHE: Gedruckter Fließtext ist
///    fast immer 9–11 Punkt, eine erkannte Zeile also rund 4 mm hoch. Aus
///    der mittleren Zeilenhöhe im Bild folgt so die Blatthöhe in mm. Die
///    drei DIN-Größen liegen jeweils um den Faktor 1,41 auseinander — das
///    verträgt eine Schätzung, die um ein Sechstel danebenliegt.
/// 4. Ohne genug Text (unter vier Zeilen) gilt die häufigste Größe:
///    hochkant A4, quer A6 (Rezept, Überweisungsträger).
/// 5. Passt kein Seitenverhältnis: eigene Größe aus der Schrift, nie größer
///    als A4.
enum Formatschaetzung {

    /// Höhe einer erkannten Zeile Fließtext in mm (9–11 pt, mit Ober- und
    /// Unterlängen).
    static let zeilenhoeheMM = 4.0
    /// Auf Kassenbons ist die Schrift kleiner.
    static let bonZeilenhoeheMM = 3.0
    /// So weit darf das Seitenverhältnis von einem Format abweichen.
    static let toleranz = 1.06
    /// Ab so vielen Zeilen zählt die Schrift.
    static let mindestZeilen = 4

    /// - Parameters:
    ///   - breite, hoehe: Bildgröße in Pixeln (oder einer anderen Einheit).
    ///   - zeilenhoehen: Höhe jeder erkannten Textzeile, RELATIV zur
    ///     Bildhöhe (0…1), wie Vision sie liefert.
    static func schaetzen(breite: Double, hoehe: Double, zeilenhoehen: [Double]) -> Schaetzung {
        let v = max(hoehe, 1) / max(breite, 1)
        let brauchbar = zeilenhoehen.filter { $0 > 0.001 && $0 < 0.2 }
        let mitte = brauchbar.count >= mindestZeilen ? median(brauchbar) : nil

        // 1. Kassenbon
        if v > 1.8 {
            let geschaetzt = mitte.map { (bonZeilenhoeheMM / $0) / v }
            let format: Papierformat = (geschaetzt.map { $0 < 68 } ?? false) ? .bon58 : .bon80
            let g = format.groesse(seitenverhaeltnis: v)!
            let grund = geschaetzt == nil
                ? "Lang und schmal – wie ein Kassenbon."
                : "Lang und schmal – die Schrift passt zu einem \(format == .bon58 ? "schmalen " : "")Bon."
            return Schaetzung(format: format, breite: g.breite, hoehe: g.hoehe, grund: grund, sicher: geschaetzt != nil)
        }

        let geschaetzteBreite = mitte.map { (zeilenhoeheMM / $0) / v }

        // 2. Formate mit passendem Seitenverhältnis
        let reihenfolge: [Papierformat] = v >= 1
            ? [.a4, .letter, .a5, .a6]
            : [.a6, .a5, .a4, .letter]
        let passende = reihenfolge.filter { f in
            guard let m = f.masse else { return false }
            let soll = v >= 1 ? m.lang / m.kurz : m.kurz / m.lang
            return abs(log(v / soll)) < log(toleranz)
        }

        if !passende.isEmpty {
            // 3. Schrift entscheidet
            if let gb = geschaetzteBreite {
                let bester = passende.min { a, b in
                    abs(log(a.groesse(seitenverhaeltnis: v)!.breite / gb))
                        < abs(log(b.groesse(seitenverhaeltnis: v)!.breite / gb))
                }!
                let g = bester.groesse(seitenverhaeltnis: v)!
                // Die DIN-Größen liegen um √2 auseinander; die Mitte dazwischen ist
                // log(√2)/2 ≈ log(1,19). Erst unter 12 % Abstand gilt es als sicher.
                let sicher = abs(log(g.breite / gb)) < log(1.12)
                let lage = v >= 1 ? "" : " quer"
                let grund = sicher
                    ? "Form und Schriftgröße passen zu \(bester.titel)\(lage)."
                    : "Die Form passt zu \(bester.titel)\(lage), die Schrift ist ungewöhnlich – bitte prüfen."
                return Schaetzung(format: bester, breite: g.breite, hoehe: g.hoehe, grund: grund, sicher: sicher)
            }
            // 4. Zu wenig Text
            let f = passende[0]
            let g = f.groesse(seitenverhaeltnis: v)!
            return Schaetzung(format: f, breite: g.breite, hoehe: g.hoehe,
                              grund: "Form wie \(f.titel)\(v >= 1 ? "" : " quer") – zu wenig Text, um die Größe sicher zu schätzen.",
                              sicher: false)
        }

        // 5. Eigene Größe
        let a4 = Papierformat.a4.groesse(seitenverhaeltnis: v)!
        if let gb = geschaetzteBreite {
            let breite = min(max(gb, 40), a4.breite)
            return Schaetzung(format: .eigen, breite: breite, hoehe: breite * v,
                              grund: "Kein Normformat – Größe aus der Schrift geschätzt.", sicher: false)
        }
        return Schaetzung(format: .eigen, breite: a4.breite, hoehe: a4.hoehe,
                          grund: "Kein Normformat und kaum Text – auf A4 gesetzt.", sicher: false)
    }

    static func median(_ werte: [Double]) -> Double? {
        guard !werte.isEmpty else { return nil }
        let s = werte.sorted()
        let m = s.count / 2
        return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
    }
}

// MARK: - Gemessene Größe

extension Formatschaetzung {
    /// So weit darf eine Messung von einem Format abweichen, um darauf
    /// einzurasten: 3 % oder 5 mm, je nachdem, was größer ist.
    static let messToleranzAnteil = 0.03
    static let messToleranzMM = 5.0

    /// Eine mit der Kamera GEMESSENE Größe (mm). Liegt sie nahe an einem
    /// Format, gilt dessen genaue Größe (eine Messung auf ein paar mm wird
    /// so zu exakt A5); ein Bon behält seine gemessene Länge, nur die
    /// Breite rastet auf 80 oder 58 mm. Sonst bleibt es die gemessene
    /// eigene Größe.
    static func gemessen(breite: Double, hoehe: Double) -> Schaetzung {
        func nahe(_ gemessen: Double, _ soll: Double) -> Bool {
            abs(gemessen - soll) <= max(messToleranzMM, soll * messToleranzAnteil)
        }
        let quer = breite > hoehe
        let kurz = min(breite, hoehe), lang = max(breite, hoehe)
        let text = "Gemessen: \(Int(breite.rounded())) × \(Int(hoehe.rounded())) mm"
        for f in Papierformat.allCases {
            if let m = f.masse, nahe(kurz, m.kurz), nahe(lang, m.lang) {
                return Schaetzung(format: f, breite: quer ? m.lang : m.kurz, hoehe: quer ? m.kurz : m.lang,
                                  grund: "\(text) → \(f.titel).", sicher: true)
            }
        }
        for f in [Papierformat.bon80, .bon58] {
            if let b = f.bonBreite, nahe(breite, b), hoehe > breite * 1.8 {
                return Schaetzung(format: f, breite: b, hoehe: hoehe,
                                  grund: "\(text) → \(f.titel).", sicher: true)
            }
        }
        return Schaetzung(format: .eigen, breite: breite, hoehe: hoehe, grund: "\(text).", sicher: true)
    }
}
