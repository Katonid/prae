import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Vision

/// Bildbearbeitung für Scans: Lage, Entzerrung, Verbesserung, Größe.
/// (Grundlage aus der Belegmappe, erweitert um Automatik und Regler.)
enum Bildwerk {
    private static let kontext = CIContext(options: [.useSoftwareRenderer: false])

    /// Ein Bild mit Orientierung „oben". Vision und CoreImage lesen die
    /// Pixel, wie sie im Speicher liegen; ein hochkant gehaltenes Foto
    /// läge sonst quer.
    static func aufrecht(_ bild: UIImage) -> UIImage {
        guard bild.imageOrientation != .up || bild.scale != 1 else { return bild }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let groesse = CGSize(width: bild.size.width * bild.scale, height: bild.size.height * bild.scale)
        return UIGraphicsImageRenderer(size: groesse, format: format).image { _ in
            bild.draw(in: CGRect(origin: .zero, size: groesse))
        }
    }

    /// Auf höchstens `kante` Bildpunkte an der langen Seite. 3000 px auf A4
    /// sind gut 250 dpi — genug für Texterkennung und einen scharfen
    /// Ausdruck.
    static func verkleinert(_ bild: UIImage, kante: CGFloat = 3000) -> UIImage {
        let b = aufrecht(bild)
        let lang = max(b.size.width, b.size.height)
        guard lang > kante else { return b }
        let faktor = kante / lang
        let ziel = CGSize(width: (b.size.width * faktor).rounded(), height: (b.size.height * faktor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: ziel, format: format).image { _ in
            b.draw(in: CGRect(origin: .zero, size: ziel))
        }
    }

    /// Als JPEG (Qualität 0,92) im Speicher statt als ausgepackte Pixel:
    /// ein 12-MP-Bild belegt so rund 3 statt 49 MB. iOS packt es beim
    /// Gebrauch aus und darf den Zwischenspeicher wieder freigeben.
    static func gepackt(_ bild: UIImage) -> UIImage {
        guard let daten = aufrecht(bild).jpegData(compressionQuality: 0.92),
              let neu = UIImage(data: daten) else { return bild }
        return neu
    }

    /// Wendet Stil und Regler an. Läuft auf jedem Faden.
    static func anwenden(_ e: Bildeinstellung, auf bild: UIImage) -> UIImage {
        let auf = aufrecht(bild)
        guard !e.unveraendert, let cg = auf.cgImage else { return auf }
        let quelle = CIImage(cgImage: cg)
        var ci = quelle

        func farbregler(saettigung: Float, kontrast: Float, helligkeit: Float) {
            let f = CIFilter.colorControls()
            f.inputImage = ci
            f.saturation = saettigung
            f.contrast = kontrast
            f.brightness = helligkeit
            ci = f.outputImage ?? ci
        }
        func dokument(_ staerke: Float) {
            // Apples Dokumentverbesserung: hellt das Papier auf, glättet
            // Schatten und Farbstiche, lässt Schrift und Stempel stehen.
            let f = CIFilter.documentEnhancer()
            f.inputImage = ci
            f.amount = staerke
            ci = f.outputImage ?? ci
        }

        switch e.stil {
        case .automatisch:
            dokument(1)
        case .farbe:
            farbregler(saettigung: 1.12, kontrast: 1.12, helligkeit: 0.03)
        case .grau:
            dokument(1)
            farbregler(saettigung: 0, kontrast: 1.15, helligkeit: 0.02)
        case .schwarzweiss:
            // Papier wird weiß, Schrift schwarz — wie ein Fotokopierer.
            dokument(1.4)
            farbregler(saettigung: 0, kontrast: 1.9, helligkeit: 0.1)
        case .original:
            break
        }

        if abs(e.helligkeit) > 0.005 || abs(e.kontrast - 1) > 0.005 {
            farbregler(saettigung: 1, kontrast: Float(e.kontrast), helligkeit: Float(e.helligkeit))
        }
        if e.schaerfe > 0.01 {
            // Unscharfmaskierung mit einem Radius, der mit dem Bild wächst:
            // Vorschau (1400/2400 px) und Druck (3400 px) sehen gleich
            // scharf aus. Bis 1.0.6 wirkte `sharpenLuminance` in festen
            // Bildpunkten — im großen Druckbild fast unsichtbar.
            let lang = Double(max(cg.width, cg.height))
            let f = CIFilter.unsharpMask()
            f.inputImage = ci
            f.radius = Float(max(1, 2.4 * lang / 3400))
            f.intensity = Float(e.schaerfe * 1.6)
            ci = f.outputImage ?? ci
        }
        // Auf den Ausschnitt des Originals: Manche Filter wachsen am Rand.
        guard let fertig = kontext.createCGImage(ci, from: quelle.extent) else { return auf }
        return UIImage(cgImage: fertig)
    }

    /// Dreht ein Bild um 90° im Uhrzeigersinn.
    static func gedreht(_ bild: UIImage) -> UIImage {
        let b = aufrecht(bild)
        let groesse = CGSize(width: b.size.height, height: b.size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: groesse, format: format).image { k in
            k.cgContext.translateBy(x: groesse.width / 2, y: groesse.height / 2)
            k.cgContext.rotate(by: .pi / 2)
            b.draw(in: CGRect(x: -b.size.width / 2, y: -b.size.height / 2, width: b.size.width, height: b.size.height))
        }
    }

    /// Die Ecken des Blattes auf dem Bild (relativ, oben links) — oder
    /// `nil`. Erst Apples Dokumenterkennung, dann die Rechteckerkennung als
    /// zweiter Versuch (findet Belege auf hellem Grund manchmal besser).
    static func ecken(in bild: UIImage) async -> Viereck? {
        guard let cg = aufrecht(bild).cgImage else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> Viereck? in
            let ausfuehrer = VNImageRequestHandler(cgImage: cg, options: [:])
            let dokument = VNDetectDocumentSegmentationRequest()
            let rechteck = VNDetectRectanglesRequest()
            rechteck.maximumObservations = 1
            rechteck.minimumConfidence = 0.6
            rechteck.minimumSize = 0.2
            rechteck.quadratureTolerance = 30
            rechteck.minimumAspectRatio = 0.1
            try? ausfuehrer.perform([dokument, rechteck])
            func viereck(_ r: VNRectangleObservation) -> Viereck {
                func p(_ q: CGPoint) -> (Double, Double) { (Double(q.x), Double(q.y)) }
                return Viereck(visionObenLinks: p(r.topLeft), obenRechts: p(r.topRight),
                               untenRechts: p(r.bottomRight), untenLinks: p(r.bottomLeft))
            }
            if let d = dokument.results?.first, d.confidence > 0.6 {
                let v = viereck(d)
                if v.istKonvex { return feinschliff(v, cg) }
            }
            if let r = rechteck.results?.first {
                let v = viereck(r)
                if v.istKonvex { return feinschliff(v, cg) }
            }
            return nil
        }.value
    }

    /// Rückt Ecken an den echten Blattrand (`Kantenschliff`). Seit 1.0.7 —
    /// Apples Erkennung ließ oft einen Streifen Hintergrund stehen.
    static func verfeinert(_ v: Viereck, in bild: UIImage) async -> Viereck {
        guard let cg = aufrecht(bild).cgImage else { return v }
        return await Task.detached(priority: .userInitiated) { feinschliff(v, cg) }.value
    }

    private static func feinschliff(_ v: Viereck, _ cg: CGImage) -> Viereck {
        guard let grau = graubild(cg, kante: 1600) else { return v }
        return Kantenschliff.verfeinert(v, in: grau)
    }

    /// Das Bild als Graustufen (Zeile 0 oben), höchstens `kante` px.
    static func graubild(_ cg: CGImage, kante: Int) -> Graubild? {
        let lang = max(cg.width, cg.height)
        let f = lang > kante ? Double(kante) / Double(lang) : 1
        let w = max(1, Int(Double(cg.width) * f)), h = max(1, Int(Double(cg.height) * f))
        var px = [UInt8](repeating: 0, count: w * h)
        let ok = px.withUnsafeMutableBytes { roh -> Bool in
            guard let k = CGContext(data: roh.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                    bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            k.interpolationQuality = .medium
            k.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? Graubild(breite: w, hoehe: h, pixel: px) : nil
    }

    /// Zieht das Viereck `ecken` gerade. Das ganze Bild bleibt, wie es ist.
    static func geradeGezogen(_ bild: UIImage, ecken: Viereck) async -> UIImage {
        let auf = aufrecht(bild)
        guard !ecken.istGanz, let cg = auf.cgImage else { return auf }
        let fertig = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            let b = CGFloat(cg.width), h = CGFloat(cg.height)
            // CoreImage zählt von UNTEN links, in Bildpunkten.
            func punkt(_ p: Eckpunkt) -> CGPoint { CGPoint(x: CGFloat(p.x) * b, y: (1 - CGFloat(p.y)) * h) }
            let f = CIFilter.perspectiveCorrection()
            f.inputImage = CIImage(cgImage: cg)
            f.topLeft = punkt(ecken.obenLinks)
            f.topRight = punkt(ecken.obenRechts)
            f.bottomLeft = punkt(ecken.untenLinks)
            f.bottomRight = punkt(ecken.untenRechts)
            guard let aus = f.outputImage,
                  let fertig = kontext.createCGImage(aus, from: aus.extent.integral) else { return nil }
            return UIImage(cgImage: fertig)
        }.value
        return fertig ?? auf
    }
}
