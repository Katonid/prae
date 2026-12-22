import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// Apples Dokumentscanner: findet die Ecken des Blatts, löst von selbst
/// aus, zieht die Seite gerade und nimmt beliebig viele Seiten
/// nacheinander auf. Die Ecken lassen sich darin von Hand nachziehen.
struct Dokumentscanner: UIViewControllerRepresentable {
    var fertig: ([UIImage]) -> Void
    var abbruch: () -> Void

    static var verfuegbar: Bool { VNDocumentCameraViewController.isSupported }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let c = VNDocumentCameraViewController()
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ c: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Koordinator { Koordinator(self) }

    final class Koordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let eltern: Dokumentscanner
        init(_ e: Dokumentscanner) { eltern = e }

        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let seiten = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            if seiten.isEmpty { eltern.abbruch() } else { eltern.fertig(seiten) }
        }

        func documentCameraViewControllerDidCancel(_ c: VNDocumentCameraViewController) {
            eltern.abbruch()
        }

        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFailWithError error: Error) {
            eltern.abbruch()
        }
    }
}

/// Fotos aus der Mediathek laden. Ist ein Blatt darauf, wird es gerade
/// gezogen (das ganze Foto bleibt zum Zurückschalten); sonst bleibt es
/// ein Foto.
enum Fotoleser {
    static func bilder(_ auswahl: [PhotosPickerItem]) async -> [Eingangsbild] {
        var ergebnis: [Eingangsbild] = []
        for eintrag in auswahl {
            guard let daten = try? await eintrag.loadTransferable(type: Data.self),
                  let bild = UIImage(data: daten) else { continue }
            ergebnis.append(await eingang(bild))
        }
        return ergebnis
    }

    static func eingang(_ bild: UIImage) async -> Eingangsbild {
        let aufrecht = Bildwerk.aufrecht(bild)
        if let ecken = await Bildwerk.ecken(in: aufrecht), ecken.flaeche > 0.15, ecken.flaeche < 0.97 {
            let blatt = await Bildwerk.geradeGezogen(aufrecht, ecken: ecken)
            return Eingangsbild(bild: blatt, quelle: aufrecht, ecken: ecken)
        }
        return Eingangsbild(bild: aufrecht, foto: true)
    }
}

/// Was andere Apps an „Kopie & Ablage" senden (Teilen, „Öffnen in",
/// Dateien): Bilder, PDFs, Text.
enum Eingangsleser {
    enum Ergebnis {
        case seiten([Eingangsbild])
        case text(String)
        case nichts
    }

    /// Liest die Datei SOFORT — der Zugriff gilt nur jetzt — und räumt die
    /// Kopie in `Inbox` weg.
    static func lesen(_ url: URL) async -> Ergebnis {
        let zugriff = url.startAccessingSecurityScopedResource()
        defer {
            if zugriff { url.stopAccessingSecurityScopedResource() }
            // Nur die Kopie, die iOS uns hinlegt. Auf dem Mac wird das
            // ORIGINAL geöffnet — es könnte in einem Ordner namens „Inbox"
            // liegen und wäre dann weg.
            #if !targetEnvironment(macCatalyst)
            if url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: url) }
            #endif
        }
        guard let daten = try? Data(contentsOf: url) else { return .nichts }
        let typ = UTType(filenameExtension: url.pathExtension.lowercased())

        if typ?.conforms(to: .pdf) == true || daten.starts(with: Array("%PDF".utf8)) {
            let seiten = pdfSeiten(daten)
            return seiten.isEmpty ? .nichts : .seiten(seiten)
        }
        if let bild = UIImage(data: daten) {
            return .seiten([await Fotoleser.eingang(bild)])
        }
        if typ?.conforms(to: .text) == true || typ == nil,
           let text = String(data: daten, encoding: .utf8) ?? String(data: daten, encoding: .isoLatin1),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .text(text)
        }
        return .nichts
    }

    /// Jede PDF-Seite als Bild (rund 250 dpi) — mit ihrer ECHTEN Größe aus
    /// der Datei. So kommt ein PDF in Originalgröße aus dem Drucker.
    static func pdfSeiten(_ daten: Data) -> [Eingangsbild] {
        guard let d = PDFDocument(data: daten) else { return [] }
        return (0..<min(d.pageCount, 50)).compactMap { i in
            guard let seite = d.page(at: i) else { return nil }
            let r = seite.bounds(for: .mediaBox)
            let quer = seite.rotation % 180 != 0
            let breitePt = quer ? r.height : r.width
            let hoehePt = quer ? r.width : r.height
            guard breitePt > 0, hoehePt > 0 else { return nil }
            let mm = CGSize(width: breitePt * 25.4 / 72, height: hoehePt * 25.4 / 72)
            let pixelBreite = min(3000, max(800, mm.width / 25.4 * 250))
            let groesse = CGSize(width: pixelBreite, height: pixelBreite * hoehePt / breitePt)
            // Selbst gezeichnet mit Maßstab 1: `thumbnail` rechnete mit dem
            // Bildschirmfaktor (×3) und bräuchte bei A4 Hunderte Megabyte.
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let bild = UIGraphicsImageRenderer(size: groesse, format: format).image { k in
                UIColor.white.setFill()
                k.fill(CGRect(origin: .zero, size: groesse))
                k.cgContext.translateBy(x: 0, y: groesse.height)
                k.cgContext.scaleBy(x: groesse.width / breitePt, y: -groesse.height / hoehePt)
                seite.draw(with: .mediaBox, to: k.cgContext)
            }
            return Eingangsbild(bild: bild, groesseMM: mm)
        }
    }
}
