import PDFKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Öffnet den Druckdialog des Systems für ein fertiges PDF.
@MainActor enum Drucker {
    static func drucken(_ pdf: Data, titel: String) throws {
        #if os(macOS)
        let angaben = NSPrintInfo()
        angaben.topMargin = 0; angaben.bottomMargin = 0; angaben.leftMargin = 0; angaben.rightMargin = 0
        guard let auftrag = PDFDocument(data: pdf)?.printOperation(for: angaben, scalingMode: .pageScaleDownToFit, autoRotate: true) else {
            throw Mailfehler.abgelehnt("Das Dokument ließ sich nicht aufbereiten.")
        }
        auftrag.jobTitle = titel
        if let f = NSApp.keyWindow ?? NSApp.mainWindow { auftrag.runModal(for: f, delegate: nil, didRun: nil, contextInfo: nil) } else { auftrag.run() }
        #else
        guard UIPrintInteractionController.canPrint(pdf) else { throw Mailfehler.abgelehnt("Das Dokument ließ sich nicht aufbereiten.") }
        let druck = UIPrintInteractionController.shared
        let angaben = UIPrintInfo.printInfo()
        angaben.jobName = titel; angaben.outputType = .general
        druck.printInfo = angaben
        druck.printingItem = pdf
        // Das iPad will eine Stelle, an der das Fenster hängt.
        let ansicht = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        if UIDevice.current.userInterfaceIdiom == .pad, let ansicht {
            druck.present(from: CGRect(x: ansicht.bounds.midX, y: ansicht.bounds.maxY - 60, width: 1, height: 1), in: ansicht, animated: true)
        } else { druck.present(animated: true) }
        #endif
    }
}
