import CoreText
import PDFKit
import UIKit

/// Eine Seite fürs Archiv: das verbesserte Bild, die echte Größe in mm
/// und der erkannte Text.
struct Ablageseite {
    var bild: UIImage
    var breiteMM: Double
    var hoeheMM: Double
    var zeilen: [Textzeile]
}

/// Baut ein DURCHSUCHBARES PDF: unten das Bild der Seite, darüber der
/// erkannte Text als unsichtbare Schicht — genau an der Stelle, wo er im
/// Bild steht. So lässt sich Text markieren, kopieren und suchen (Dateien,
/// Spotlight, Vorschau, Acrobat), und der Ausdruck sieht aus wie der Scan.
///
/// Das ist dasselbe Verfahren wie bei OCR-Programmen auf dem Rechner
/// (Textdarstellung „unsichtbar", PDF-Textmodus 3).
///
/// Jede Seite bekommt ihre ECHTE Größe: Ein Kassenbon ist im PDF 80 mm
/// breit, ein A5-Beleg 148 mm — beim späteren Drucken kommt er wieder in
/// Originalgröße heraus.
enum PDFBau {

    static func punkte(_ mm: Double) -> CGFloat { CGFloat(mm * 72 / 25.4) }

    /// - Parameter kennung: verbindet das PDF mit seinen Originalfotos
    ///   (`Originale`) — als Stichwort im PDF, übersteht Umbenennen.
    static func durchsuchbar(_ seiten: [Ablageseite], titel: String, kennung: String? = nil) -> Data {
        let format = UIGraphicsPDFRendererFormat()
        var info: [String: Any] = [
            kCGPDFContextTitle as String: titel,
            kCGPDFContextCreator as String: "Kopie & Ablage",
        ]
        if let kennung { info[kCGPDFContextKeywords as String] = Originale.stichwort(kennung) }
        format.documentInfo = info
        let erste = seiten.first.map { CGRect(x: 0, y: 0, width: punkte($0.breiteMM), height: punkte($0.hoeheMM)) }
            ?? CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: erste, format: format)
        return renderer.pdfData { k in
            for s in seiten {
                let rahmen = CGRect(x: 0, y: 0, width: punkte(s.breiteMM).rounded(), height: punkte(s.hoeheMM).rounded())
                k.beginPage(withBounds: rahmen, pageInfo: [:])
                // Als JPEG eingebettet statt als rohe Pixel — ein Bruchteil
                // der Größe, ohne sichtbaren Unterschied.
                let jpeg = s.bild.jpegData(compressionQuality: 0.86).flatMap(UIImage.init(data:)) ?? s.bild
                jpeg.draw(in: rahmen)
                textebene(s.zeilen, seite: rahmen, in: k.cgContext)
            }
        }
    }

    /// Schreibt jedes Wort unsichtbar über seine Stelle im Bild. Die
    /// Schrift wird waagerecht gestaucht oder gedehnt, bis sie genau die
    /// Breite des Wortes im Bild hat — sonst träfe das Markieren daneben.
    private static func textebene(_ zeilen: [Textzeile], seite: CGRect, in c: CGContext) {
        c.saveGState()
        c.setTextDrawingMode(.invisible)
        c.setFillColor(UIColor.clear.cgColor)
        for zeile in zeilen {
            let woerter: [Textzeile.Wort] = zeile.woerter.isEmpty
                ? [Textzeile.Wort(text: zeile.text, x: zeile.x, y: zeile.y, breite: zeile.breite, hoehe: zeile.hoehe)]
                : zeile.woerter
            for (i, wort) in woerter.enumerated() {
                // Vision misst von UNTEN links, die Seite von OBEN links.
                let r = CGRect(x: seite.width * wort.x,
                               y: seite.height * (1 - wort.y - wort.hoehe),
                               width: seite.width * wort.breite,
                               height: seite.height * wort.hoehe)
                guard r.width > 0.5, r.height > 0.5, !wort.text.isEmpty else { continue }
                let schrift = CTFontCreateWithName("Helvetica" as CFString, r.height * 0.86, nil)
                let merkmale: [NSAttributedString.Key: Any] = [
                    NSAttributedString.Key(kCTFontAttributeName as String): schrift,
                    NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
                ]
                // Ein Leerzeichen hinter jedem Wort (außer dem letzten der
                // Zeile): Beim Kopieren stehen die Wörter dann nicht
                // aneinandergeklebt.
                let mitLeer = i < woerter.count - 1 ? wort.text + " " : wort.text
                let zeichen = CTLineCreateWithAttributedString(NSAttributedString(string: mitLeer, attributes: merkmale))
                let nurWort = CTLineCreateWithAttributedString(NSAttributedString(string: wort.text, attributes: merkmale))
                let breite = CGFloat(CTLineGetTypographicBounds(nurWort, nil, nil, nil))
                guard breite > 0 else { continue }
                c.saveGState()
                c.textMatrix = .identity
                // Grundlinie: etwas über der Unterkante (Unterlängen).
                c.translateBy(x: r.minX, y: r.maxY - CTFontGetDescent(schrift) * 0.8)
                c.scaleBy(x: r.width / breite, y: -1)
                c.textPosition = .zero
                CTLineDraw(zeichen, c)
                c.restoreGState()
            }
        }
        c.restoreGState()
    }

    /// Vorschaubild der ersten Seite.
    static func vorschau(_ url: URL, breite: CGFloat) -> UIImage? {
        guard let d = PDFDocument(url: url), let s = d.page(at: 0) else { return nil }
        let r = s.bounds(for: .mediaBox)
        guard r.width > 0 else { return nil }
        return s.thumbnail(of: CGSize(width: breite, height: breite * r.height / r.width), for: .mediaBox)
    }
}
