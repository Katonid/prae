import CoreGraphics
import CoreText
import Foundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Eine Mail als PDF im Format A4: Kopf, dann der ganze Text samt Zitat.
/// Text bleibt Text, ist also durchsuchbar und kopierbar.
enum Mailpdf {
    static let seite = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
    private static let rand: CGFloat = 56

    static func daten(_ m: Mailzeile) -> Data { daten([m]) }

    /// Mehrere Mails hintereinander, jede beginnt auf einer neuen Seite und
    /// zählt ihre Seiten selbst (fürs Drucken).
    static func daten(_ mails: [Mailzeile]) -> Data {
        guard let erste = mails.first else { return Data() }
        let daten = NSMutableData()
        var flaeche = seite
        var angaben: [CFString: Any] = [kCGPDFContextCreator: "Schriftwechsel"]
        if mails.count == 1 { angaben[kCGPDFContextTitle] = erste.titel; angaben[kCGPDFContextAuthor] = erste.von.voll }
        guard let ziel = CGDataConsumer(data: daten), let c = CGContext(consumer: ziel, mediaBox: &flaeche, angaben as CFDictionary) else { return Data() }
        for m in mails { zeichnen(m, c) }
        c.closePDF()
        return daten as Data
    }

    private static func zeichnen(_ m: Mailzeile, _ c: CGContext) {
        let inhalt = satz(m)
        let setzer = CTFramesetterCreateWithAttributedString(inhalt)
        let feld = CGPath(rect: seite.insetBy(dx: rand, dy: rand), transform: nil)
        // Erst umbrechen, dann zeichnen: Die Fußzeile nennt die Seitenzahl.
        var seiten: [CTFrame] = [], stelle = 0
        repeat {
            let r = CTFramesetterCreateFrame(setzer, CFRange(location: stelle, length: 0), feld, nil)
            let n = CTFrameGetVisibleStringRange(r).length
            seiten.append(r)
            if n == 0 { break }
            stelle += n
        } while stelle < inhalt.length

        for (i, r) in seiten.enumerated() {
            c.beginPDFPage(nil)
            c.textMatrix = .identity
            CTFrameDraw(r, c)
            let fuss = CTLineCreateWithAttributedString(NSAttributedString(string: "Seite \(i + 1) von \(seiten.count)", attributes: stil(8, grau: true)))
            c.textPosition = CGPoint(x: seite.width - rand - CTLineGetTypographicBounds(fuss, nil, nil, nil), y: rand / 2)
            CTLineDraw(fuss, c)
            c.endPDFPage()
        }
    }

    static func stil(_ groesse: CGFloat, fett: Bool = false, grau: Bool = false, einzug: CGFloat = 0, danach: CGFloat = 0) -> [NSAttributedString.Key: Any] {
        let schrift = CTFontCreateWithName((fett ? "HelveticaNeue-Bold" : "HelveticaNeue") as CFString, groesse, nil)
        let absatz = NSMutableParagraphStyle()
        absatz.headIndent = einzug; absatz.paragraphSpacing = danach; absatz.lineSpacing = 2
        if einzug > 0 { absatz.tabStops = [NSTextTab(textAlignment: .left, location: einzug)] }
        return [.init(kCTFontAttributeName as String): schrift, .paragraphStyle: absatz,
                .init(kCTForegroundColorAttributeName as String): CGColor(gray: grau ? 0.4 : 0, alpha: 1)]
    }

    private static func satz(_ m: Mailzeile) -> NSAttributedString {
        let aus = NSMutableAttributedString(string: m.titel + "\n", attributes: stil(15, fett: true, danach: 8))
        let datum = Date.FormatStyle(date: .complete, time: .shortened, locale: Locale(identifier: "de_DE"))
        func liste(_ l: [Adresse]) -> String { l.map(\.voll).joined(separator: ", ") }
        for (name, wert) in [("Von", m.von.voll), ("An", liste(m.an)), ("Kopie", liste(m.kopie)), ("Datum", m.datum.formatted(datum)),
                             ("Anhänge", m.aufbau.anhaenge.map(\.titel).joined(separator: ", "))] where !wert.isEmpty {
            aus.append(NSAttributedString(string: name, attributes: stil(9.5, grau: true, einzug: 58, danach: 2)))
            aus.append(NSAttributedString(string: "\t" + wert + "\n", attributes: stil(9.5, einzug: 58, danach: 2)))
        }
        aus.append(NSAttributedString(string: "\n", attributes: stil(9.5)))
        let text = m.text.flatMap { $0.isEmpty ? nil : $0 } ?? "(kein Text)"
        aus.append(NSAttributedString(string: text, attributes: stil(10.5)))
        return aus
    }

    // MARK: Dateiname

    /// „2026-11-13 Erika Müller - Betreff“, ohne Zeichen, die Mac, Windows
    /// oder ein NAS im Dateinamen nicht annehmen.
    static func name(_ m: Mailzeile, zone: TimeZone = .current) -> String {
        gekuerzt("\(tag(m.datum, zone)) \(sauber(m.von.anzeige)) - \(sauber(m.titel))", 150)
    }

    static func tag(_ d: Date, _ zone: TimeZone) -> String {
        let t = Calendar.gregorianisch(zone).dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", t.year ?? 0, t.month ?? 0, t.day ?? 0)
    }

    static func sauber(_ s: String) -> String {
        let verboten = CharacterSet(charactersIn: "/\u{5C}:*?\"<>|").union(.controlCharacters).union(.newlines)
        return s.components(separatedBy: verboten).joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
    /// Dateisysteme zählen Bytes und nehmen 255; Platz für „ (12)“ bleibt.
    static func gekuerzt(_ s: String, _ bytes: Int) -> String {
        var n = s
        while n.utf8.count > bytes { n.removeLast() }
        while let z = n.last, z == "." || z == " " { n.removeLast() }
        return n
    }

    /// Stamm und Endung für einen Anhang: beginnt wie das PDF seiner Mail.
    static func name(_ m: Mailzeile, anhang: String, zone: TimeZone = .current) -> (stamm: String, endung: String) {
        let sauberer = sauber(anhang) as NSString
        let endung = gekuerzt(sauberer.pathExtension, 20), rest = gekuerzt(sauberer.deletingPathExtension, 60)
        return ("\(name(m, zone: zone)) - \(rest.isEmpty ? "Anhang" : rest)", endung)
    }

    @discardableResult
    static func ablegen(_ m: Mailzeile, in ordner: URL) throws -> URL {
        let d = daten(m)
        guard !d.isEmpty else { throw Mailfehler.abgelehnt("Das PDF ließ sich nicht erzeugen.") }
        return try schreiben(d, name(m), "pdf", in: ordner)
    }
    @discardableResult
    static func ablegen(_ d: Data, anhang: String, zu m: Mailzeile, in ordner: URL) throws -> URL {
        let n = name(m, anhang: anhang)
        return try schreiben(d, n.stamm, n.endung, in: ordner)
    }

    /// Überschreibt nie eine vorhandene Datei.
    static func schreiben(_ d: Data, _ name: String, _ endung: String, in ordner: URL) throws -> URL {
        let punkt = endung.isEmpty ? "" : "." + endung
        for i in 1...9999 {
            let ziel = ordner.appendingPathComponent((i == 1 ? name : "\(name) (\(i))") + punkt)
            do { try d.write(to: ziel, options: .withoutOverwriting); return ziel }
            catch CocoaError.fileWriteFileExists { continue }
        }
        throw Mailfehler.abgelehnt("Im Ordner liegen schon zu viele Dateien mit diesem Namen.")
    }
}

private extension Calendar {
    static func gregorianisch(_ zone: TimeZone) -> Calendar { var k = Calendar(identifier: .gregorian); k.timeZone = zone; return k }
}

extension Mailzeile {
    /// Betreff ohne „Re:“, „AW:“, „WG:“ … Gleich heißt: dasselbe Gespräch.
    var gespraech: String { betreffKern.lowercased() }
    var betreffKern: String { Self.kern(betreff) }
    static func kern(_ betreff: String) -> String {
        var s = betreff.trimmingCharacters(in: .whitespaces)
        while let r = s.range(of: #"^(re|aw|antw|antwort|fwd?|wg)\s*(\[\d+\])?\s*:\s*"#, options: [.regularExpression, .caseInsensitive]) { s.removeSubrange(r) }
        return s
    }
}
