import UIKit

/// Ausdrucke für die Einreichung auf Papier.
///
/// Wie viele Ausfertigungen fehlen, rechnet `Rechnung.fehlend(bei:)`.
/// Gedruckt wird immer auf A4, nach `Bogenplan` (beidseitig je Beleg):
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

    /// Eine Seite eines Belegs mit ihrer sichtbaren Größe (Drehung beachtet).
    private struct Stueck {
        let seite: CGPDFPage
        let groesse: CGSize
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

    /// Beidseitig drucken? Gerätesache (Einstellungen → Drucker), Vorgabe ja.
    nonisolated static var beidseitig: Bool {
        UserDefaults.standard.object(forKey: "beidseitig") as? Bool ?? true
    }

    /// Farbig drucken? Gerätesache (Einstellungen → Drucker), Vorgabe nein:
    /// Schwarz-weiß spart die Farbpatronen.
    nonisolated static var farbig: Bool {
        UserDefaults.standard.object(forKey: "farbig") as? Bool ?? false
    }

    /// Kleine Belege (Rezepte, Bons) zusammen auf ein Blatt? Gerätesache,
    /// Vorgabe nein: jeder Beleg auf ein eigenes Blatt (1.0.19).
    nonisolated static var sammeln: Bool {
        UserDefaults.standard.object(forKey: "kleineSammeln") as? Bool ?? false
    }

    /// Setzt die Belege, jeden `exemplare`-mal, auf A4-Blätter — nach
    /// `Bogenplan` (beidseitig: jeder Beleg beginnt auf einem neuen Blatt).
    static func bogen(_ belege: [(pdf: Data, exemplare: Int)], beidseitig: Bool = Druckwerk.beidseitig,
                      sammeln: Bool = Druckwerk.sammeln) -> Data? {
        let quellen = belege.map { stuecke($0.pdf) }
        var eingabe: [(seiten: [CGSize], exemplare: Int)] = []
        for (i, beleg) in belege.enumerated() {
            let groessen: [CGSize] = quellen[i].map { $0.groesse }
            eingabe.append((seiten: groessen, exemplare: beleg.exemplare))
        }
        let plan = Bogenplan.planen(eingabe, beidseitig: beidseitig, sammeln: sammeln)
        guard !plan.isEmpty else { return nil }
        let blatt = CGRect(origin: .zero, size: a4)
        return UIGraphicsPDFRenderer(bounds: blatt).pdfData { k in
            for eintrag in plan {
                k.beginPage()
                switch eintrag {
                case .leer:
                    break
                case let .seite(beleg, seite, klein):
                    let s = quellen[beleg][seite]
                    if klein {
                        let ziel = CGRect(x: Bogenplan.rand, y: Bogenplan.rand, width: s.groesse.width, height: s.groesse.height)
                        zeichnen(s, in: ziel, k.cgContext)
                        schnittlinie(um: ziel, k.cgContext)
                    } else {
                        zeichnen(s, in: blatt, k.cgContext)
                    }
                case let .sammel(plaetze):
                    for p in plaetze {
                        guard let s = quellen[p.beleg].first else { continue }
                        zeichnen(s, in: p.rahmen, k.cgContext)
                        schnittlinie(um: p.rahmen, k.cgContext)
                    }
                }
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
        // Schwarz-weiß: AirPrint bekommt „monochrome" und druckt nur mit
        // Schwarz. Farbig: wie bisher gemischt (Text und Bilder).
        info.outputType = farbig ? .general : .grayscale
        // Beidseitig an der langen Kante: Vorder- und Rückseite einer
        // Rechnung auf einem Blatt (der Plan legt dazu leere Rückseiten ein).
        info.duplex = beidseitig ? .longEdge : .none
        steuerung.printInfo = info
        // In ECHTER Größe drucken: Ein PDF als `printingItem` zieht iOS auf
        // den bedruckbaren Bereich — ein Rezept käme dann ein paar Prozent
        // kleiner heraus. Der eigene Renderer setzt das A4-Blatt 1 : 1 aufs
        // Papier (nur auf kleinerem Papier wie Letter wird verkleinert).
        steuerung.printingItem = nil
        steuerung.printingItems = nil
        steuerung.printFormatter = nil
        if let renderer = Bogenrenderer(daten: daten) {
            steuerung.printPageRenderer = renderer
        } else {
            steuerung.printPageRenderer = nil
            steuerung.printingItem = daten
        }
        steuerung.delegate = papierwahl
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

    /// Druckt EINEN Beleg einmal, in Originalgröße auf A4 — mit Druckdialog.
    /// Für „Drucken" in der Rechnung und in der Dokumentansicht; bis 1.0.4
    /// ging das PDF dort unverändert an iOS und wurde blattfüllend gedruckt.
    static func einzeln(_ daten: Data, name: String) async {
        guard let bogen = bogen([(pdf: daten, exemplare: 1)]) else { return }
        _ = await drucken(bogen, name: name, drucker: nil)
    }

    private static let papierwahl = Papierwahl()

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

/// Wählt A4 aus dem, was der Drucker anbietet.
@MainActor
private final class Papierwahl: NSObject, UIPrintInteractionControllerDelegate {
    func printInteractionController(_ printInteractionController: UIPrintInteractionController,
                                    choosePaper paperList: [UIPrintPaper]) -> UIPrintPaper {
        UIPrintPaper.bestPaper(forPageSize: Druckwerk.a4, withPapersFrom: paperList)
    }
}

/// Zeichnet die Blätter des Bogens im Maßstab 1 : 1 auf das Papier.
/// Die Koordinaten in `drawPage` sind die des Papiers (oben links = 0, 0).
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
