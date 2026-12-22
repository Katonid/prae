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

    static func erkennen(_ bild: CGImage) throws -> String {
        let anfrage = VNRecognizeTextRequest()
        anfrage.recognitionLevel = .accurate
        anfrage.recognitionLanguages = ["de-DE", "en-US"]
        anfrage.usesLanguageCorrection = true
        do { try VNImageRequestHandler(cgImage: bild).perform([anfrage]) }
        catch { throw Auszugsfehler.beschaedigt("Die Texterkennung ist gescheitert") }
        return (anfrage.results ?? []).compactMap { $0.topCandidates(1).first }.filter { $0.confidence >= 0.3 }
            .map(\.string).joined(separator: "\n")
    }
}
#endif
