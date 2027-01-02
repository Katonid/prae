import CoreGraphics
import CoreText
import Foundation

struct Verlaufstitel: Sendable { var titel: String; var mit: String }

/// Mehrere Mails als EIN fortlaufendes Dokument: nummeriert an einer
/// Zeitleiste, Erhaltenes links, Eigenes eingerückt. Ohne Zitate, denn die
/// zitierte Mail steht direkt darüber.
enum Verlaufspdf {
    private static let seite = Mailpdf.seite, rand: CGFloat = 48, innen: CGFloat = 10
    private static let mein = CGColor(srgbRed: 0.05, green: 0.42, blue: 0.52, alpha: 1), fremd = CGColor(gray: 0.35, alpha: 1), strich = CGColor(gray: 0.75, alpha: 1)

    private struct Blatt {
        var seiten: [[(CGContext) -> Void]] = [[]]
        var y = seite.height - rand
        var oben: Bool { y >= seite.height - rand - 0.5 }
        mutating func neueSeite() { seiten.append([]); y = seite.height - rand }
        mutating func male(_ f: @escaping (CGContext) -> Void) { seiten[seiten.count - 1].append(f) }
    }

    static func daten(_ mails: [Mailzeile], _ t: Verlaufstitel, zone: TimeZone = .current) -> Data {
        guard !mails.isEmpty else { return Data() }
        let mails = mails.sorted { $0.datum < $1.datum }
        var b = Blatt()
        var kalender = Calendar(identifier: .gregorian); kalender.timeZone = zone
        func datum(_ d: Date, _ stil: Date.FormatStyle.DateStyle, _ zeit: Date.FormatStyle.TimeStyle = .omitted) -> String {
            d.formatted(Date.FormatStyle(date: stil, time: zeit, locale: Locale(identifier: "de_DE"), timeZone: zone))
        }

        let kopf = NSMutableAttributedString(string: t.titel + "\n", attributes: Mailpdf.stil(17, fett: true, danach: 4))
        let von = datum(mails[0].datum, .long), bis = datum(mails.last!.datum, .long)
        kopf.append(NSAttributedString(string: "Schriftwechsel mit \(t.mit)\n\(mails.count == 1 ? "1 Nachricht" : "\(mails.count) Nachrichten"), \(von == bis ? von : "\(von) bis \(bis)")", attributes: Mailpdf.stil(10, grau: true)))
        setzen(kopf, in: &b, x: rand, breite: seite.width - 2 * rand) { _, _, _ in }
        b.y -= 18

        for (i, m) in mails.enumerated() {
            let letzte = i == mails.count - 1
            if i > 0 {
                let tage = kalender.dateComponents([.day], from: kalender.startOfDay(for: mails[i - 1].datum), to: kalender.startOfDay(for: m.datum)).day ?? 0
                let hoch: CGFloat = tage > 0 ? 22 : 12
                if b.y - hoch < rand + 60 { b.neueSeite() } else {
                    let y = b.y
                    linie(&b, von: y, bis: y - hoch)
                    if tage > 0 {
                        b.male { c in zeile(tage == 1 ? "am nächsten Tag" : "\(tage) Tage später", Mailpdf.stil(8, grau: true), c, x: rand + 34, y: y - 14) }
                    }
                    b.y -= hoch
                }
            }
            let breite = seite.width - 2 * rand - 34 - 34, x = rand + 34 + (m.vonMir ? 34 : 0)
            let farbe = m.vonMir ? mein : fremd, flaeche = m.vonMir ? CGColor(srgbRed: 0.88, green: 0.95, blue: 0.97, alpha: 1) : CGColor(gray: 0.95, alpha: 1)
            setzen(satz(m, datum(m.datum, .complete, .shortened)), in: &b, x: x, breite: breite, polster: innen) { b, r, erster in
                let mitte = r.maxY - 16
                if erster {
                    if i > 0 { linie(&b, von: r.maxY, bis: mitte) }
                    if !letzte { linie(&b, von: mitte, bis: r.minY) }
                } else if !letzte { linie(&b, von: r.maxY, bis: r.minY) }
                b.male { c in
                    c.setFillColor(flaeche); c.addPath(CGPath(roundedRect: r, cornerWidth: 7, cornerHeight: 7, transform: nil)); c.fillPath()
                    guard erster else { return }
                    c.setFillColor(farbe); c.fillEllipse(in: CGRect(x: rand, y: mitte - 11, width: 22, height: 22))
                    var s = Mailpdf.stil(i < 99 ? 9.5 : 7.5, fett: true); s[.init(kCTForegroundColorAttributeName as String)] = CGColor(gray: 1, alpha: 1)
                    zeile("\(i + 1)", s, c, x: rand + 11, y: mitte - (i < 99 ? 3.4 : 2.7), mittig: true)
                }
            }
        }

        let daten = NSMutableData()
        var flaeche = seite
        guard let ziel = CGDataConsumer(data: daten),
              let c = CGContext(consumer: ziel, mediaBox: &flaeche, [kCGPDFContextCreator: "Schriftwechsel", kCGPDFContextTitle: t.titel] as CFDictionary) else { return Data() }
        for (i, s) in b.seiten.enumerated() {
            c.beginPDFPage(nil); c.textMatrix = .identity
            for f in s { f(c) }
            zeile(t.titel.count > 70 ? t.titel.prefix(70) + " …" : t.titel, Mailpdf.stil(8, grau: true), c, x: rand, y: rand / 2)
            let text = "Seite \(i + 1) von \(b.seiten.count)"
            zeile(text, Mailpdf.stil(8, grau: true), c, x: seite.width - rand - 60, y: rand / 2)
            c.endPDFPage()
        }
        c.closePDF()
        return daten as Data
    }

    private static func satz(_ m: Mailzeile, _ datum: String) -> NSAttributedString {
        let an = (m.an + m.kopie).map(\.anzeige).joined(separator: ", ")
        let aus = NSMutableAttributedString(string: m.von.anzeige + (an.isEmpty ? "" : "  →  \(an)") + "\n", attributes: Mailpdf.stil(9.5, fett: true, danach: 1))
        aus.append(NSAttributedString(string: datum + "\n", attributes: Mailpdf.stil(8.5, grau: true, danach: 5)))
        aus.append(NSAttributedString(string: m.titel + "\n", attributes: Mailpdf.stil(11, fett: true, danach: 4)))
        let ganz = m.text ?? "", neu = Zitat.trennen(ganz, betreff: m.betreff).neu
        let text = (neu.isEmpty ? ganz : neu).trimmingCharacters(in: .whitespacesAndNewlines)
        aus.append(NSAttributedString(string: text.isEmpty ? "(kein Text)" : text, attributes: Mailpdf.stil(10)))
        if !m.aufbau.anhaenge.isEmpty {
            aus.append(NSAttributedString(string: "\nAnhänge: " + m.aufbau.anhaenge.map(\.titel).joined(separator: ", "), attributes: Mailpdf.stil(8.5, grau: true)))
        }
        return aus
    }

    /// Setzt Text ab der aktuellen Höhe, über so viele Seiten wie nötig.
    /// `davor` bekommt je Stück die Fläche und malt den Hintergrund.
    private static func setzen(_ inhalt: NSAttributedString, in b: inout Blatt, x: CGFloat, breite: CGFloat, polster: CGFloat = 0, davor: (inout Blatt, CGRect, Bool) -> Void) {
        let setzer = CTFramesetterCreateWithAttributedString(inhalt)
        let voll = CTFramesetterSuggestFrameSizeWithConstraints(setzer, CFRange(), nil, CGSize(width: breite - 2 * polster, height: .greatestFiniteMagnitude), nil).height + 2 * polster
        // Kurzes bleibt zusammen; Langes beginnt nicht mit zwei Zeilen am Fuß.
        let da = b.y - rand
        if voll > da, !b.oben, voll < 260 || da < 120 { b.neueSeite() }
        var stelle = 0
        while stelle < inhalt.length {
            let hoch = b.y - rand - 2 * polster
            let feld = CGRect(x: x + polster, y: rand + polster, width: breite - 2 * polster, height: hoch)
            let r = CTFramesetterCreateFrame(setzer, CFRange(location: stelle, length: 0), CGPath(rect: feld, transform: nil), nil)
            let zeilen = CTFrameGetLines(r) as! [CTLine], n = CTFrameGetVisibleStringRange(r).length
            guard n > 0, let letzte = zeilen.last else { if b.oben { return }; b.neueSeite(); continue }
            var ort = CGPoint.zero, tief: CGFloat = 0
            CTFrameGetLineOrigins(r, CFRange(location: zeilen.count - 1, length: 1), &ort)
            _ = CTLineGetTypographicBounds(letzte, nil, &tief, nil)
            let flaeche = CGRect(x: x, y: feld.minY + ort.y - tief - polster, width: breite, height: b.y - (feld.minY + ort.y - tief - polster))
            davor(&b, flaeche, stelle == 0)
            b.male { CTFrameDraw(r, $0) }
            b.y = flaeche.minY
            stelle += n
            if stelle < inhalt.length { b.neueSeite() }
        }
    }

    private static func linie(_ b: inout Blatt, von: CGFloat, bis: CGFloat) {
        b.male { c in c.setStrokeColor(strich); c.setLineWidth(1.5); c.move(to: CGPoint(x: rand + 11, y: von)); c.addLine(to: CGPoint(x: rand + 11, y: bis)); c.strokePath() }
    }

    private static func zeile(_ s: String, _ stil: [NSAttributedString.Key: Any], _ c: CGContext, x: CGFloat, y: CGFloat, mittig: Bool = false) {
        let z = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: stil))
        c.textPosition = CGPoint(x: mittig ? x - CTLineGetTypographicBounds(z, nil, nil, nil) / 2 : x, y: y)
        CTLineDraw(z, c)
    }

    /// „2026-09-01 bis 2026-11-13 Sommerfest“
    static func name(_ mails: [Mailzeile], _ t: Verlaufstitel, zone: TimeZone = .current) -> String {
        let d = mails.map(\.datum), von = Mailpdf.tag(d.min() ?? Date(), zone), bis = Mailpdf.tag(d.max() ?? Date(), zone)
        return Mailpdf.gekuerzt((von == bis ? von : "\(von) bis \(bis)") + " " + Mailpdf.sauber(t.titel), 150)
    }

    @discardableResult
    static func ablegen(_ mails: [Mailzeile], _ t: Verlaufstitel, in ordner: URL) throws -> URL {
        let d = daten(mails, t)
        guard !d.isEmpty else { throw Mailfehler.abgelehnt("Das PDF ließ sich nicht erzeugen.") }
        return try Mailpdf.schreiben(d, name(mails, t), "pdf", in: ordner)
    }
}
