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
