import UIKit

/// Drucken im Maßstab 1 : 1 — die Lehre aus der Belegmappe (1.0.5):
/// Ein PDF als `printingItem` zieht iOS auf den bedruckbaren Bereich, ein
/// Beleg käme dann ein paar Prozent kleiner heraus. Der eigene Renderer
/// setzt jeden Bogen Millimeter für Millimeter aufs Papier.
@MainActor
enum Druckwerk {

    static func punkte(_ mm: Double) -> CGFloat { CGFloat(mm * 72 / 25.4) }

    /// Ein PDF mit einem Bogen je Seite: jede Seite an ihrer `Lage`.
    static func boegen(_ seiten: [(bild: UIImage, lage: Lage)], bogen: Bogen) -> Data {
        let blatt = CGRect(x: 0, y: 0, width: punkte(bogen.breite), height: punkte(bogen.hoehe))
        return UIGraphicsPDFRenderer(bounds: blatt).pdfData { k in
            for s in seiten {
                k.beginPage()
                k.cgContext.saveGState()
                k.cgContext.clip(to: blatt)
                let ziel = CGRect(x: punkte(s.lage.x), y: punkte(s.lage.y),
                                  width: punkte(s.lage.breite), height: punkte(s.lage.hoehe))
                let jpeg = s.bild.jpegData(compressionQuality: 0.85).flatMap(UIImage.init(data:)) ?? s.bild
                jpeg.draw(in: ziel)
                k.cgContext.restoreGState()
            }
        }
    }

    /// Ein abgelegtes Dokument drucken: jede Seite in IHRER Größe (die im
    /// PDF steckt), mittig auf dem Bogen — nur wenn sie größer ist als das
    /// Papier, wird sie verkleinert.
    static func dokumentBoegen(_ daten: Data, bogen: Bogen) -> Data? {
        guard let quelle = CGDataProvider(data: daten as CFData),
              let dokument = CGPDFDocument(quelle), dokument.numberOfPages > 0 else { return nil }
        let blatt = CGRect(x: 0, y: 0, width: punkte(bogen.breite), height: punkte(bogen.hoehe))
        return UIGraphicsPDFRenderer(bounds: blatt).pdfData { k in
            for i in 1...dokument.numberOfPages {
                guard let seite = dokument.page(at: i) else { continue }
                let box = seite.getBoxRect(.mediaBox)
                let quer = seite.rotationAngle % 180 != 0
                let groesse = quer ? CGSize(width: box.height, height: box.width) : box.size
                let s = min(1, blatt.width / max(groesse.width, 1), blatt.height / max(groesse.height, 1))
                let w = groesse.width * s, h = groesse.height * s
                let ziel = CGRect(x: (blatt.width - w) / 2, y: (blatt.height - h) / 2, width: w, height: h)
                k.beginPage()
                let c = k.cgContext
                c.saveGState()
                c.translateBy(x: 0, y: blatt.height)
                c.scaleBy(x: 1, y: -1)
                let unten = CGRect(x: ziel.minX, y: blatt.height - ziel.maxY, width: ziel.width, height: ziel.height)
                c.concatenate(seite.getDrawingTransform(.mediaBox, rect: unten, rotate: 0, preserveAspectRatio: true))
                c.drawPDFPage(seite)
                c.restoreGState()
            }
        }
    }

    /// Zeigt den Druckdialog (Drucker, Exemplare, Seiten). `true`, wenn
    /// der Auftrag abgeschickt wurde.
    static func drucken(_ daten: Data, name: String, bogen: Bogen, farbig: Bool) async -> Bool {
        let steuerung = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.jobName = name
        // Schwarz-weiß: AirPrint bekommt „monochrom" und nimmt nur Schwarz.
        info.outputType = farbig ? .general : .grayscale
        info.duplex = .none
        steuerung.printInfo = info
        steuerung.printingItem = nil
        steuerung.printingItems = nil
        steuerung.printFormatter = nil
        if let renderer = Bogenrenderer(daten: daten) {
            steuerung.printPageRenderer = renderer
        } else {
            steuerung.printPageRenderer = nil
            steuerung.printingItem = daten
        }
        papierwahl.bogen = bogen
        steuerung.delegate = papierwahl
        return await withCheckedContinuation { fortsetzung in
            let fertig: UIPrintInteractionController.CompletionHandler = { _, gedruckt, _ in
                fortsetzung.resume(returning: gedruckt)
            }
            if let a = anker() {
                steuerung.present(from: a.stelle, in: a.ansicht, animated: true, completionHandler: fertig)
            } else {
                steuerung.present(animated: true, completionHandler: fertig)
            }
        }
    }

    private static let papierwahl = Papierwahl()

    /// Auf iPad und Mac (`.mac`) braucht ein Druckdialog einen Ankerpunkt;
    /// auf dem iPhone erscheint er als Blatt von unten.
    private static func anker() -> (ansicht: UIView, stelle: CGRect)? {
        guard UIDevice.current.userInterfaceIdiom != .phone,
              let fenster = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) else { return nil }
        var oben = fenster.rootViewController
        while let darueber = oben?.presentedViewController { oben = darueber }
        guard let ansicht = oben?.view else { return nil }
        let b = ansicht.bounds
        return (ansicht, CGRect(x: b.midX - 1, y: b.midY - 1, width: 2, height: 2))
    }
}

/// Wählt das Papier des Bogens aus dem, was der Drucker anbietet.
@MainActor
private final class Papierwahl: NSObject, UIPrintInteractionControllerDelegate {
    var bogen: Bogen = .a4

    func printInteractionController(_ printInteractionController: UIPrintInteractionController,
                                    choosePaper paperList: [UIPrintPaper]) -> UIPrintPaper {
        let groesse = CGSize(width: Druckwerk.punkte(bogen.breite), height: Druckwerk.punkte(bogen.hoehe))
        return UIPrintPaper.bestPaper(forPageSize: groesse, withPapersFrom: paperList)
    }
}

/// Zeichnet die Bögen im Maßstab 1 : 1 auf das Papier. Die Koordinaten in
/// `drawPage` sind die des Papiers (oben links = 0, 0). Nur wenn das Papier
/// kleiner ist als der Bogen, wird verkleinert.
final class Bogenrenderer: UIPrintPageRenderer {
    private let dokument: CGPDFDocument

    init?(daten: Data) {
        guard let quelle = CGDataProvider(data: daten as CFData),
              let dokument = CGPDFDocument(quelle), dokument.numberOfPages > 0 else { return nil }
        self.dokument = dokument
        super.init()
    }

    override var numberOfPages: Int { dokument.numberOfPages }

    override func drawPage(at pageIndex: Int, in printableRect: CGRect) {
        guard let seite = dokument.page(at: pageIndex + 1),
              let c = UIGraphicsGetCurrentContext() else { return }
        let papier = paperRect
        let box = seite.getBoxRect(.mediaBox)
        guard box.width > 0, box.height > 0, papier.width > 0 else { return }
        let s = min(1, papier.width / box.width, papier.height / box.height)
        let w = box.width * s, h = box.height * s
        let x = papier.minX + (papier.width - w) / 2
        let y = papier.minY + (papier.height - h) / 2
        c.saveGState()
        c.translateBy(x: x, y: y + h)
        c.scaleBy(x: s, y: -s)
        c.translateBy(x: -box.minX, y: -box.minY)
        c.drawPDFPage(seite)
        c.restoreGState()
    }
}
