import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Vision

/// Wie eine gescannte Seite aussehen soll.
enum Bildfilter: String, CaseIterable, Identifiable, Codable {
    case farbe, grau, schwarzweiss, original
    var id: String { rawValue }

    var titel: String {
        switch self {
        case .farbe: return "Farbe"
        case .grau: return "Graustufen"
        case .schwarzweiss: return "Schwarzweiß"
        case .original: return "Original"
        }
    }

    var symbol: String {
        switch self {
        case .farbe: return "paintpalette"
        case .grau: return "circle.lefthalf.filled"
        case .schwarzweiss: return "doc.plaintext"
        case .original: return "photo"
        }
    }
}

/// Bildbearbeitung für Scans: Lage, Entzerrung, Verbesserung, Größe.
enum Bildwerk {
    private static let kontext = CIContext(options: [.useSoftwareRenderer: false])

    /// Ein Bild mit Orientierung „oben" — Vision und CoreImage lesen die
    /// Pixel, wie sie im Speicher liegen, und ein hochkant gehaltenes Foto
    /// läge sonst quer.
    static func aufrecht(_ bild: UIImage) -> UIImage {
        guard bild.imageOrientation != .up else { return bild }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: bild.size, format: format).image { _ in
            bild.draw(in: CGRect(origin: .zero, size: bild.size))
        }
    }

    /// Auf höchstens `kante` Bildpunkte an der langen Seite. 2400 px auf A4
    /// sind gut 200 dpi — genug für Texterkennung und Ausdruck, und ein
    /// Scan bleibt bei einigen hundert Kilobyte je Seite.
    static func verkleinert(_ bild: UIImage, kante: CGFloat = 2400) -> UIImage {
        let b = aufrecht(bild)
        let lang = max(b.size.width, b.size.height) * b.scale
        guard lang > kante else { return b }
        let faktor = kante / lang
        let ziel = CGSize(width: (b.size.width * b.scale * faktor).rounded(),
                          height: (b.size.height * b.scale * faktor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: ziel, format: format).image { _ in
            b.draw(in: CGRect(origin: .zero, size: ziel))
        }
    }

    static func anwenden(_ filter: Bildfilter, auf bild: UIImage) -> UIImage {
        guard filter != .original, let cg = aufrecht(bild).cgImage else { return bild }
        var ci = CIImage(cgImage: cg)
        switch filter {
        case .farbe:
            let f = CIFilter.colorControls()
            f.inputImage = ci
            f.saturation = 1.08
            f.contrast = 1.12
            f.brightness = 0.03
            ci = f.outputImage ?? ci
        case .grau:
            let f = CIFilter.colorControls()
            f.inputImage = ci
            f.saturation = 0
            f.contrast = 1.18
            f.brightness = 0.04
            ci = f.outputImage ?? ci
        case .schwarzweiss:
            // Papier wird weiß, Schrift schwarz — wie ein Fotokopierer.
            let grau = CIFilter.colorControls()
            grau.inputImage = ci
            grau.saturation = 0
            grau.contrast = 1.9
            grau.brightness = 0.12
            ci = grau.outputImage ?? ci
        case .original:
            break
        }
        let schaerfe = CIFilter.sharpenLuminance()
        schaerfe.inputImage = ci
        schaerfe.sharpness = 0.45
        ci = schaerfe.outputImage ?? ci
        guard let fertig = kontext.createCGImage(ci, from: ci.extent) else { return bild }
        return UIImage(cgImage: fertig)
    }

    /// Für FOTOS aus der Mediathek: Blatt finden und gerade ziehen. Der
    /// Dokumentscanner der Kamera macht das selbst; ein Foto aus der
    /// Mediathek kommt schief an. Findet Vision kein Blatt, bleibt das Bild
    /// wie es ist.
    static func entzerrt(_ bild: UIImage) async -> UIImage {
        let auf = aufrecht(bild)
        guard let cg = auf.cgImage else { return bild }
        return await Task.detached(priority: .userInitiated) { () -> UIImage in
            let anfrage = VNDetectDocumentSegmentationRequest()
            let ausfuehrer = VNImageRequestHandler(cgImage: cg, options: [:])
            guard (try? ausfuehrer.perform([anfrage])) != nil,
                  let blatt = anfrage.results?.first,
                  blatt.confidence > 0.6 else { return auf }
            let b = CGFloat(cg.width), h = CGFloat(cg.height)
            func punkt(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * b, y: p.y * h) }
            // Ein Blatt, das fast das ganze Bild füllt, ist schon gerade genug.
            let flaeche = blatt.boundingBox.width * blatt.boundingBox.height
            guard flaeche > 0.15, flaeche < 0.97 else { return auf }
            let f = CIFilter.perspectiveCorrection()
            f.inputImage = CIImage(cgImage: cg)
            f.topLeft = punkt(blatt.topLeft)
            f.topRight = punkt(blatt.topRight)
            f.bottomLeft = punkt(blatt.bottomLeft)
            f.bottomRight = punkt(blatt.bottomRight)
            guard let aus = f.outputImage,
                  let fertig = kontext.createCGImage(aus, from: aus.extent) else { return auf }
            return UIImage(cgImage: fertig)
        }.value
    }

    /// Wo liegt das Blatt im Bild? Für das nachträgliche Geradeziehen —
    /// anders als `entzerrt` ohne Flächengrenze: Der Nutzer sieht das
    /// Ergebnis und kann jede Ecke nachziehen. `nil`, wenn Vision nichts
    /// findet.
    static func ecken(_ bild: UIImage) async -> Viereck? {
        guard let cg = aufrecht(bild).cgImage else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> Viereck? in
            let anfrage = VNDetectDocumentSegmentationRequest()
            let ausfuehrer = VNImageRequestHandler(cgImage: cg, options: [:])
            guard (try? ausfuehrer.perform([anfrage])) != nil,
                  let blatt = anfrage.results?.first,
                  blatt.confidence > 0.5 else { return nil }
            let v = Viereck.ausVision(obenLinks: blatt.topLeft, obenRechts: blatt.topRight,
                                      untenRechts: blatt.bottomRight, untenLinks: blatt.bottomLeft)
            return v.brauchbar ? v : nil
        }.value
    }

    /// Zieht das Viereck (normiert, Ursprung oben links) zum Rechteck
    /// gerade. Ohne brauchbares Viereck bleibt das Bild, wie es ist.
    static func gerade(_ bild: UIImage, _ v: Viereck) -> UIImage {
        let auf = aufrecht(bild)
        guard v.brauchbar, !v.istVoll, let cg = auf.cgImage else { return auf }
        let p = v.bildpunkte(breite: Double(cg.width), hoehe: Double(cg.height))
        let f = CIFilter.perspectiveCorrection()
        f.inputImage = CIImage(cgImage: cg)
        f.topLeft = p[0]
        f.topRight = p[1]
        f.bottomRight = p[2]
        f.bottomLeft = p[3]
        guard let aus = f.outputImage,
              let fertig = kontext.createCGImage(aus, from: aus.extent.integral) else { return auf }
        return UIImage(cgImage: fertig)
    }
}
