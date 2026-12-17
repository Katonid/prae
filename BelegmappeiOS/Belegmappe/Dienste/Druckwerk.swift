import UIKit

/// Ausdrucke für die Einreichung auf Papier.
///
/// Wie viele Exemplare gebraucht werden, steht an der Person (0, 1 oder 2 —
/// Ansage des Nutzers, 12/2026). Gedruckt wird immer auf A4:
/// - Ein großer Beleg (Arztrechnung) bekommt je Seite ein Blatt.
/// - Kleine Belege (Privatrezept, Apothekenquittung, Kassenbon) kommen in
///   ORIGINALGRÖSSE nebeneinander auf ein Blatt, mit einer feinen
///   Schnittlinie — ein Rezept auf A4 aufgeblasen nähme keine Beihilfestelle
///   gern, und es spart Papier.
///
/// Die Zahl der Exemplare steckt im PDF selbst (jeder Beleg n-mal
/// hintereinander), nicht im Druckdialog — `UIPrintInfo` kennt keine
/// Exemplarzahl, und so stimmt sie auch ohne Dialog.
@MainActor
enum Druckwerk {
    static let a4 = CGSize(width: 595, height: 842)
    private static let rand: CGFloat = 28
    private static let abstand: CGFloat = 14

    /// Eine Seite eines Belegs mit ihrer sichtbaren Größe (Drehung beachtet).
    private struct Stueck {
        let seite: CGPDFPage
        let groesse: CGSize
        var klein: Bool { groesse.width <= 440 && groesse.height <= 440 }
    }

    private static func stuecke(_ daten: Data) -> [Stueck] {
        guard let quelle = CGDataProvider(data: daten as CFData),
              let dokument = CGPDFDocument(quelle) else { return [] }
        return (0..<dokument.numberOfPages).compactMap { i in
            guard let seite = dokument.page(at: i + 1) else { return nil }
            let rahmen = seite.getBoxRect(.mediaBox)
            let quer = seite.rotationAngle % 180 != 0
            return Stueck(seite: seite, groesse: quer ? CGSize(width: rahmen.height, height: rahmen.width) : rahmen.size)
        }
    }

    /// Setzt die Belege, jeden `exemplare`-mal, auf A4-Blätter.
    static func bogen(_ belege: [(pdf: Data, exemplare: Int)]) -> Data? {
        var folge: [Stueck] = []
        for beleg in belege where beleg.exemplare > 0 {
            let seiten = stuecke(beleg.pdf)
            for _ in 0..<beleg.exemplare { folge += seiten }
        }
        guard !folge.isEmpty else { return nil }

        let blatt = CGRect(origin: .zero, size: a4)
        return UIGraphicsPDFRenderer(bounds: blatt).pdfData { k in
            // Regalprinzip für die kleinen: von links nach rechts, Reihe um Reihe.
            var x = rand, y = rand, reihe: CGFloat = 0
            var offen = false
            for s in folge {
                if !s.klein {
                    k.beginPage()
                    offen = false
                    zeichnen(s, in: blatt, k.cgContext)
                    continue
                }
                let nutzbar = a4.width - 2 * rand
                var g = s.groesse
                if g.width > nutzbar { g = CGSize(width: nutzbar, height: g.height * nutzbar / g.width) }
                if offen, x + g.width > a4.width - rand + 0.5 {
                    x = rand
                    y += reihe + abstand
                    reihe = 0
                }
                if !offen || y + g.height > a4.height - rand + 0.5 {
                    k.beginPage()
                    offen = true
                    x = rand
                    y = rand
                    reihe = 0
                }
                let ziel = CGRect(x: x, y: y, width: g.width, height: g.height)
                zeichnen(s, in: ziel, k.cgContext)
                schnittlinie(um: ziel, k.cgContext)
                x += g.width + abstand
                reihe = max(reihe, g.height)
            }
        }
    }

    /// Zeichnet eine PDF-Seite in ein Rechteck (UIKit-Lage: oben links).
    /// `getDrawingTransform` beachtet die Drehung der Seite und verkleinert
    /// nur — eine Seite wird nie größer gedruckt, als sie ist.
    private static func zeichnen(_ s: Stueck, in ziel: CGRect, _ c: CGContext) {
        c.saveGState()
        c.translateBy(x: 0, y: a4.height)
        c.scaleBy(x: 1, y: -1)
        let unten = CGRect(x: ziel.minX, y: a4.height - ziel.maxY, width: ziel.width, height: ziel.height)
        c.concatenate(s.seite.getDrawingTransform(.mediaBox, rect: unten, rotate: 0, preserveAspectRatio: true))
        c.drawPDFPage(s.seite)
        c.restoreGState()
    }

    private static func schnittlinie(um r: CGRect, _ c: CGContext) {
        c.saveGState()
        c.setStrokeColor(UIColor.gray.withAlphaComponent(0.6).cgColor)
        c.setLineWidth(0.5)
        c.setLineDash(phase: 0, lengths: [4, 3])
        c.stroke(r.insetBy(dx: -3, dy: -3))
        c.restoreGState()
    }

    /// Schickt das PDF an den gemerkten Drucker — ohne Rückfrage — oder
    /// zeigt den Druckdialog. `true`, wenn gedruckt wurde.
    static func drucken(_ daten: Data, name: String, drucker: URL?) async -> Bool {
        let steuerung = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.jobName = name
        info.outputType = .general
        info.duplex = .none
        steuerung.printInfo = info
        steuerung.printingItem = daten
        return await withCheckedContinuation { fortsetzung in
            let fertig: UIPrintInteractionController.CompletionHandler = { _, gedruckt, _ in
                fortsetzung.resume(returning: gedruckt)
            }
            if let drucker {
                steuerung.print(to: UIPrinter(url: drucker), completionHandler: fertig)
            } else if let a = anker() {
                steuerung.present(from: a.stelle, in: a.ansicht, animated: true, completionHandler: fertig)
            } else {
                steuerung.present(animated: true, completionHandler: fertig)
            }
        }
    }

    /// Einmal einen Drucker wählen und merken.
    static func druckerWaehlen(vorher: URL?) async -> UIPrinter? {
        let wahl = UIPrinterPickerController(initiallySelectedPrinter: vorher.map { UIPrinter(url: $0) })
        return await withCheckedContinuation { fortsetzung in
            let fertig: UIPrinterPickerController.CompletionHandler = { w, gewaehlt, _ in
                fortsetzung.resume(returning: gewaehlt ? w.selectedPrinter : nil)
            }
            if let a = anker() {
                wahl.present(from: a.stelle, in: a.ansicht, animated: true, completionHandler: fertig)
            } else {
                wahl.present(animated: true, completionHandler: fertig)
            }
        }
    }

    /// Auf dem iPad braucht ein Druckdialog einen Ankerpunkt; auf dem
    /// iPhone erscheint er als Blatt von unten.
    private static func anker() -> (ansicht: UIView, stelle: CGRect)? {
        guard UIDevice.current.userInterfaceIdiom == .pad,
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
