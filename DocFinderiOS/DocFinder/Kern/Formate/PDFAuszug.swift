#if canImport(PDFKit)
import Foundation
import PDFKit

/// PDF: eingebetteter Text, und nur wo er fehlt Texterkennung — Seite für Seite.
enum PDFAuszug {
    static func lesen(_ url: URL) throws -> Auszug {
        var stellen: [Textstelle] = []
        var ocrSeiten = 0, unlesbar = 0, anzahl = 0, i = 0
        // PDFKit behält gelesene Seiten im Speicher. Bei dicken Dokumenten
        // wird deshalb alle 100 Seiten neu geöffnet.
        repeat {
            try autoreleasepool {
                guard let pdf = PDFDocument(url: url) else { throw Auszugsfehler.beschaedigt("Keine lesbare PDF-Datei") }
                if pdf.isLocked, !pdf.unlock(withPassword: "") { throw Auszugsfehler.verschluesselt }
                anzahl = pdf.pageCount
                let ende = min(anzahl, i + 100)
                while i < ende {
                    try Task.checkCancellation()
                    try autoreleasepool {
                        guard let seite = pdf.page(at: i) else { unlesbar += 1; return }
                        var text = seite.string ?? ""
                        // Ausgefüllte Formularfelder stehen nicht im Seitentext.
                        let felder = seite.annotations.compactMap(\.widgetStringValue).filter { !$0.isEmpty }
                        if !felder.isEmpty { text += "\n" + felder.joined(separator: "\n") }
                        var ocr = false
                        if brauchtTexterkennung(text), let bild = bild(seite) {
                            let erkannt = try Bildtext.erkennen(bild)
                            if !erkannt.isEmpty { text += "\n" + erkannt; ocr = true; ocrSeiten += 1 }
                        }
                        stellen.append(Textstelle(art: .seite, nummer: i + 1, text: text, ocr: ocr))
                    }
                    i += 1
                }
            }
        } while i < anzahl
        return Auszug(stellen: stellen, ocrSeiten: ocrSeiten,
                      hinweis: unlesbar > 0 ? "\(unlesbar) von \(anzahl) Seiten waren nicht lesbar" : nil)
    }

    /// Zu wenige Buchstaben (nur Stempel oder Seitenzahl) oder Zeichensalat
    /// aus Schriften ohne Zuordnungstabelle.
    static func brauchtTexterkennung(_ text: String) -> Bool {
        var buchstaben = 0, unbrauchbar = 0
        for s in text.unicodeScalars {
            if s.value == 0xFFFD || (0xE000...0xF8FF).contains(s.value) { unbrauchbar += 1 }
            else if s.properties.isAlphabetic || (48...57).contains(s.value) { buchstaben += 1 }
        }
        return buchstaben < 30 || unbrauchbar * 3 > buchstaben
    }

    /// Seite als Graubild, rund 250 dpi.
    private static func bild(_ seite: PDFPage) -> CGImage? { bildMitLage(seite)?.bild }

    /// Dazu die Umrechnung von Bildanteilen (0…1) in Seitenkoordinaten.
    static func bildMitLage(_ seite: PDFPage) -> (bild: CGImage, zurueck: CGAffineTransform)? {
        guard let ref = seite.pageRef else { return nil }
        let kasten = ref.getBoxRect(.cropBox)
        let quer = ref.rotationAngle % 180 != 0
        let masse = quer ? CGSize(width: kasten.height, height: kasten.width) : kasten.size
        guard masse.width > 1, masse.height > 1 else { return nil }
        let faktor = min(250 / 72, 3600 / max(masse.width, masse.height))
        let (b, h) = (Int(masse.width * faktor), Int(masse.height * faktor))
        guard b > 20, h > 20, let k = CGContext(data: nil, width: b, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                               space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        k.setFillColor(gray: 1, alpha: 1)
        k.fill(CGRect(x: 0, y: 0, width: b, height: h))
        k.interpolationQuality = .high
        k.scaleBy(x: faktor, y: faktor)
        let lage = ref.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: masse), rotate: 0, preserveAspectRatio: true)
        k.concatenate(lage)
        k.drawPDFPage(ref)
        guard let bild = k.makeImage() else { return nil }
        return (bild, CGAffineTransform(scaleX: masse.width, y: masse.height).concatenating(lage.inverted()))
    }
}
#endif
