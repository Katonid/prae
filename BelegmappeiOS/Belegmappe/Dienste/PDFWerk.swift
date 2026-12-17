import PDFKit
import UIKit

/// PDFs bauen und Vorschaubilder ziehen.
enum PDFWerk {

    /// Ein PDF aus Seitenbildern. Eine Arztrechnung ist A4 breit (595 pt)
    /// und so hoch, wie das Bild es verlangt — ein entzerrter Scan ist selten
    /// genau A4, und ein erzwungenes Format zöge ihn in die Länge.
    ///
    /// Ein Apothekenbeleg bekommt seine ECHTE Größe (`breite(fuer:art:)`),
    /// damit er beim Drucken nicht auf A4 aufgeblasen wird.
    static func pdf(aus bilder: [UIImage], art: Belegart = .arztrechnung) -> Data {
        let seiten: [(UIImage, CGRect)] = bilder.map { bild in
            let seitenbreite = PDFWerk.breite(fuer: bild, art: art)
            // Als JPEG neu eingelesen: CoreGraphics bettet so die JPEG-Daten
            // ein statt unkomprimierter Pixel — ein Fünftel der Größe.
            let jpeg = bild.jpegData(compressionQuality: 0.72).flatMap(UIImage.init(data:)) ?? bild
            let verhaeltnis = jpeg.size.height / max(jpeg.size.width, 1)
            return (jpeg, CGRect(x: 0, y: 0, width: seitenbreite, height: (seitenbreite * verhaeltnis).rounded()))
        }
        let renderer = UIGraphicsPDFRenderer(bounds: seiten.first?.1 ?? CGRect(x: 0, y: 0, width: 595, height: 842))
        return renderer.pdfData { kontext in
            for (bild, rahmen) in seiten {
                kontext.beginPage(withBounds: rahmen, pageInfo: [:])
                bild.draw(in: rahmen)
            }
        }
    }

    static func bild(von seite: PDFPage, breite: CGFloat) -> UIImage? {
        let rahmen = seite.bounds(for: .mediaBox)
        guard rahmen.width > 0 else { return nil }
        let faktor = breite / rahmen.width
        let groesse = CGSize(width: breite, height: rahmen.height * faktor)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: groesse, format: format).image { k in
            UIColor.white.setFill()
            k.fill(CGRect(origin: .zero, size: groesse))
            k.cgContext.translateBy(x: 0, y: groesse.height)
            k.cgContext.scaleBy(x: faktor, y: -faktor)
            seite.draw(with: .mediaBox, to: k.cgContext)
        }
    }

    static func seitenbilder(_ daten: Data, breite: CGFloat = 1400) -> [UIImage] {
        guard let d = PDFDocument(data: daten) else { return [] }
        return (0..<d.pageCount).compactMap { d.page(at: $0).flatMap { bild(von: $0, breite: breite) } }
    }

    static func seitenzahl(_ daten: Data) -> Int { PDFDocument(data: daten)?.pageCount ?? 0 }

    /// Seitenbreite in Punkt (1 pt = 1/72 Zoll), also in echter Größe:
    /// - Arztrechnung: A4, 210 mm = 595 pt.
    /// - Apothekenbeleg, lang und schmal (Kassenbon): 80 mm = 227 pt.
    /// - Apothekenbeleg sonst (Privatrezept, DIN A6 quer, 148 mm): 420 pt.
    static func breite(fuer bild: UIImage, art: Belegart) -> CGFloat {
        guard art == .apotheke else { return 595 }
        let verhaeltnis = bild.size.height / max(bild.size.width, 1)
        return verhaeltnis > 1.8 ? 227 : 420
    }

    /// Setzt jede Seite auf die echte Größe ihres Papierformats. Gezeichnet
    /// wird die alte Seite selbst (verlustfrei, Textebene bleibt), nur
    /// skaliert — ein Rezept, das als A4 erfasst wurde, wird wieder 148 mm
    /// breit.
    static func formatieren(_ daten: Data, format: Papierformat, eigeneBreiteMM: Int?) -> Data {
        formatieren(daten) { _ in Blatt(art: .sonstiges, format: format, breiteMM: eigeneBreiteMM) }
    }

    /// Je Seite eigenes Format (Rechnung A4, Verordnung A5, Rezept A6 quer …).
    /// Seiten ohne Format bleiben, wie sie sind.
    static func formatieren(_ daten: Data, blaetter: [Blatt]) -> Data {
        formatieren(daten) { i in blaetter.indices.contains(i) ? blaetter[i] : nil }
    }

    private static func formatieren(_ daten: Data, angabe: (Int) -> Blatt?) -> Data {
        guard let quelle = CGDataProvider(data: daten as CFData),
              let dokument = CGPDFDocument(quelle), dokument.numberOfPages > 0 else { return daten }
        let aus = NSMutableData()
        guard let verbraucher = CGDataConsumer(data: aus as CFMutableData) else { return daten }
        var vorgabe = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let c = CGContext(consumer: verbraucher, mediaBox: &vorgabe, nil) else { return daten }
        for i in 1...dokument.numberOfPages {
            guard let seite = dokument.page(at: i) else { continue }
            let sichtbar = sichtbareGroesse(seite)
            let rahmen: CGRect
            if let ziel = angabe(i - 1)?.seite(breite: Double(sichtbar.width), hoehe: Double(sichtbar.height)) {
                rahmen = CGRect(x: 0, y: 0,
                                width: CGFloat(Papierformat.punkte(ziel.breite)).rounded(),
                                height: CGFloat(Papierformat.punkte(ziel.hoehe)).rounded())
            } else {
                rahmen = CGRect(origin: .zero, size: sichtbar)
            }
            let box = withUnsafeBytes(of: rahmen) { Data($0) } as CFData
            let info = [kCGPDFContextMediaBox as String: box] as CFDictionary
            c.beginPDFPage(info)
            c.saveGState()
            c.scaleBy(x: rahmen.width / sichtbar.width, y: rahmen.height / sichtbar.height)
            // Rahmen so groß wie die Seite selbst: Die Umrechnung beachtet nur
            // Drehung und Ursprung, sie verkleinert nichts.
            c.concatenate(seite.getDrawingTransform(.mediaBox, rect: CGRect(origin: .zero, size: sichtbar),
                                                    rotate: 0, preserveAspectRatio: true))
            c.drawPDFPage(seite)
            c.restoreGState()
            c.endPDFPage()
        }
        c.closePDF()
        return aus as Data
    }

    /// Größe jeder Seite in Punkt, Drehung beachtet.
    static func seitengroessen(_ daten: Data) -> [CGSize] {
        guard let quelle = CGDataProvider(data: daten as CFData),
              let dokument = CGPDFDocument(quelle), dokument.numberOfPages > 0 else { return [] }
        return (1...dokument.numberOfPages).compactMap { dokument.page(at: $0).map(sichtbareGroesse) }
    }

    /// Größe der ersten Seite in Punkt, Drehung beachtet.
    static func ersteSeite(_ daten: Data) -> CGSize? {
        guard let quelle = CGDataProvider(data: daten as CFData),
              let dokument = CGPDFDocument(quelle), let seite = dokument.page(at: 1) else { return nil }
        return sichtbareGroesse(seite)
    }

    static func sichtbareGroesse(_ seite: CGPDFPage) -> CGSize {
        let r = seite.getBoxRect(.mediaBox)
        return seite.rotationAngle % 180 != 0 ? CGSize(width: r.height, height: r.width) : r.size
    }

    /// Liegt eine Seite (Größe in Punkt) schon in der Größe ihres Blatts?
    static func passt(_ groesse: CGSize, zu blatt: Blatt) -> Bool {
        guard let ziel = blatt.seite(breite: Double(groesse.width), hoehe: Double(groesse.height)) else { return true }
        let ist = Papierformat.millimeter(Double(groesse.width))
        return abs(ist - ziel.breite) <= ziel.breite * 0.08
    }

    /// Ist das PDF schon ungefähr so groß, wie das Format es verlangt?
    /// (Auf 8 % genau — dann lohnt kein Hinweis.)
    static func passt(_ daten: Data, zu format: Papierformat, eigeneBreiteMM: Int? = nil) -> Bool {
        guard let g = ersteSeite(daten) else { return true }
        let ziel = format.seite(breite: Double(g.width), hoehe: Double(g.height), eigeneBreiteMM: eigeneBreiteMM)
        let ist = Papierformat.millimeter(Double(g.width))
        return abs(ist - ziel.breite) <= ziel.breite * 0.08
    }

    /// Dreht ein Bild um 90° im Uhrzeigersinn.
    static func gedreht(_ bild: UIImage) -> UIImage {
        let groesse = CGSize(width: bild.size.height, height: bild.size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = bild.scale
        return UIGraphicsImageRenderer(size: groesse, format: format).image { k in
            k.cgContext.translateBy(x: groesse.width / 2, y: groesse.height / 2)
            k.cgContext.rotate(by: .pi / 2)
            bild.draw(in: CGRect(x: -bild.size.width / 2, y: -bild.size.height / 2,
                                 width: bild.size.width, height: bild.size.height))
        }
    }
}

/// Vorschaubilder der ersten Seite, einmal gerechnet und gemerkt.
@MainActor
final class Vorschaubilder {
    static let shared = Vorschaubilder()
    private let speicher = NSCache<NSString, UIImage>()

    func bild(_ schluessel: String) -> UIImage? { speicher.object(forKey: schluessel as NSString) }

    /// Nach einer Änderung der Seiten: neu rechnen.
    func vergessen(_ schluessel: String) { speicher.removeObject(forKey: schluessel as NSString) }

    func laden(url: URL, schluessel: String, breite: CGFloat = 360) async -> UIImage? {
        if let b = bild(schluessel) { return b }
        let fertig = await Task.detached(priority: .utility) { () -> UIImage? in
            guard let d = PDFDocument(url: url), let s = d.page(at: 0) else { return nil }
            return PDFWerk.bild(von: s, breite: breite)
        }.value
        if let fertig { speicher.setObject(fertig, forKey: schluessel as NSString) }
        return fertig
    }
}
