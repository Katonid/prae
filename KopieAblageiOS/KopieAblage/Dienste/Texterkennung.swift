import UIKit
import Vision

/// Texterkennung auf dem Gerät (Vision). Nichts geht ins Netz.
enum Texterkennung {

    /// Liest ein Bild und liefert die Zeilen samt WÖRTERN mit ihrer Lage.
    /// - `genau: false` (schnell): für die Größenschätzung gleich nach dem
    ///   Scan — es zählen nur die Zeilenhöhen.
    /// - `genau: true`: für das durchsuchbare PDF — jedes Wort mit eigenem
    ///   Rahmen, damit die unsichtbare Textebene über der Schrift liegt und
    ///   sich Wort für Wort markieren lässt.
    static func erkennen(_ bild: UIImage, genau: Bool) async -> [Textzeile] {
        guard let cg = Bildwerk.aufrecht(bild).cgImage else { return [] }
        return await Task.detached(priority: .userInitiated) { () -> [Textzeile] in
            lesen(cg, genau: genau)
        }.value
    }

    private static func lesen(_ bild: CGImage, genau: Bool) -> [Textzeile] {
        let anfrage = VNRecognizeTextRequest()
        anfrage.recognitionLevel = genau ? .accurate : .fast
        // Nur Sprachen setzen, die diese Stufe kann — eine unbekannte
        // Sprache ließe die ganze Anfrage scheitern.
        let gewuenscht = ["de-DE", "en-US"]
        let moeglich = (try? anfrage.supportedRecognitionLanguages()) ?? []
        let sprachen = gewuenscht.filter { moeglich.contains($0) }
        if !sprachen.isEmpty { anfrage.recognitionLanguages = sprachen }
        anfrage.usesLanguageCorrection = genau
        // Kleingedrucktes nicht übergehen (Fußzeilen in 6 Punkt).
        if genau { anfrage.minimumTextHeight = 0.004 }

        let ausfuehrer = VNImageRequestHandler(cgImage: bild, options: [:])
        do {
            try ausfuehrer.perform([anfrage])
        } catch {
            return []
        }
        return (anfrage.results ?? []).compactMap { beobachtung -> Textzeile? in
            guard let kandidat = beobachtung.topCandidates(1).first else { return nil }
            let text = kandidat.string
            let r = beobachtung.boundingBox
            var woerter: [Textzeile.Wort] = []
            if genau {
                for bereich in Textwerkzeuge.woerter(in: text) {
                    guard let kasten = try? kandidat.boundingBox(for: bereich)?.boundingBox,
                          kasten.width > 0, kasten.height > 0 else { continue }
                    woerter.append(Textzeile.Wort(text: String(text[bereich]),
                                                  x: kasten.minX, y: kasten.minY,
                                                  breite: kasten.width, hoehe: kasten.height))
                }
            }
            return Textzeile(text: text, x: r.minX, y: r.minY, breite: r.width, hoehe: r.height, woerter: woerter)
        }
    }
}
