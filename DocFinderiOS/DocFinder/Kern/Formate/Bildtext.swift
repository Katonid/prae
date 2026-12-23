#if canImport(Vision)
import Foundation
import ImageIO
import Vision

/// Texterkennung mit Apples Vision — vollständig auf dem Gerät.
enum Bildtext {
    static func lesen(_ url: URL) throws -> Auszug {
        guard let quelle = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(quelle) > 0 else {
            throw Auszugsfehler.beschaedigt("Kein lesbares Bild")
        }
        // Mehrseitige TIFFs; bei HEIC & Co. ist nur das Hauptbild gemeint.
        let endung = url.pathExtension.lowercased()
        let anzahl = endung.hasPrefix("tif") ? CGImageSourceGetCount(quelle) : 1
        var stellen: [Textstelle] = []
        var gelesen = 0
        for i in 0..<anzahl {
            try Task.checkCancellation()
            try autoreleasepool {
                let wahl: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 4000,
                                             kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true]
                guard let bild = CGImageSourceCreateThumbnailAtIndex(quelle, i, wahl as CFDictionary) else { return }
                gelesen += 1
                let text = try erkennen(bild)
                if !text.isEmpty { stellen.append(Textstelle(art: .seite, nummer: i + 1, text: text, ocr: true)) }
            }
        }
        guard gelesen > 0 else { throw Auszugsfehler.beschaedigt("Das Bild lässt sich nicht öffnen") }
        return Auszug(stellen: stellen, ocrSeiten: stellen.count, hinweis: gelesen < anzahl ? "Einzelne Seiten waren nicht lesbar" : nil)
    }

    static func seitenzahl(_ url: URL) -> Int {
        guard let q = CGImageSourceCreateWithURL(url as CFURL, nil) else { return 0 }
        let n = CGImageSourceGetCount(q)
        return url.pathExtension.lowercased().hasPrefix("tif") ? n : min(1, n)
    }

    static func bild(_ url: URL, _ i: Int, kante: Int = 4000) -> CGImage? {
        guard let q = CGImageSourceCreateWithURL(url as CFURL, nil), i >= 0, i < CGImageSourceGetCount(q) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(q, i, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: kante,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true] as [CFString: Any] as CFDictionary)
    }

    /// Wo die Suchwörter im Bild stehen, je Fundstelle in Anteilen (0…1,
    /// Ursprung unten links). Über Zeilen getrennte Wörter fehlen.
    static func rahmen(_ bild: CGImage, _ markierer: Markierer) -> [[CGRect]] {
        ((try? zeilen(bild)) ?? []).flatMap { z in
            markierer.bereiche(z.string).compactMap { b in (try? z.boundingBox(for: b)).flatMap { $0 }.map { [$0.boundingBox] } }
        }
    }

    static func erkennen(_ bild: CGImage) throws -> String { try zeilen(bild).map(\.string).joined(separator: "\n") }

    private static func zeilen(_ bild: CGImage) throws -> [VNRecognizedText] {
        let anfrage = VNRecognizeTextRequest()
        anfrage.recognitionLevel = .accurate
        anfrage.recognitionLanguages = ["de-DE", "en-US"]
        anfrage.usesLanguageCorrection = true
        do { try VNImageRequestHandler(cgImage: bild).perform([anfrage]) }
        catch { throw Auszugsfehler.beschaedigt("Die Texterkennung ist gescheitert") }
        return (anfrage.results ?? []).compactMap { $0.topCandidates(1).first }.filter { $0.confidence >= 0.3 }
    }
}
#endif
