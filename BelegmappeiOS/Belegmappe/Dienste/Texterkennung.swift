import Foundation
import PDFKit
import UIKit
import Vision

/// Texterkennung auf dem Gerät (Vision). Nichts geht ins Netz.
enum Texterkennung {

    /// Text einer Seite, ZEILENWEISE in Lesereihenfolge.
    ///
    /// Vision liefert Textstücke mit Lage, aber keine Zeilen: Eine Zeile der
    /// Leistungstabelle („12.11.2026 · 1 · Beratung · 2,3 · 10,72") kommt
    /// oft als fünf getrennte Stücke an. Der Rechnungsleser braucht sie aber
    /// beisammen — „Rechnungsbetrag" und „77,93 €" stehen nur in derselben
    /// Zeile, wenn man sie wieder zusammensetzt. Zusammengesetzt wird nach
    /// der senkrechten Mitte: Stücke, deren Mitten weniger als eine halbe
    /// Zeilenhöhe auseinanderliegen, gehören zu einer Zeile.
    static func text(aus bild: CGImage) async -> String {
        await Task.detached(priority: .userInitiated) { () -> String in
            let anfrage = VNRecognizeTextRequest()
            anfrage.recognitionLevel = .accurate
            anfrage.recognitionLanguages = ["de-DE", "en-US"]
            anfrage.usesLanguageCorrection = true
            let ausfuehrer = VNImageRequestHandler(cgImage: bild, options: [:])
            do {
                try ausfuehrer.perform([anfrage])
            } catch {
                return ""
            }
            let stuecke: [(text: String, rahmen: CGRect)] = (anfrage.results ?? []).compactMap { b in
                guard let t = b.topCandidates(1).first?.string else { return nil }
                return (t, b.boundingBox)
            }
            return zeilen(aus: stuecke).joined(separator: "\n")
        }.value
    }

    static func zeilen(aus stuecke: [(text: String, rahmen: CGRect)]) -> [String] {
        // Vision rechnet von unten nach oben — oben ist also das größere y.
        let sortiert = stuecke.sorted { $0.rahmen.midY > $1.rahmen.midY }
        var gruppen: [[(text: String, rahmen: CGRect)]] = []
        for s in sortiert {
            if let letzte = gruppen.last, let erste = letzte.first {
                let hoehe = max(erste.rahmen.height, s.rahmen.height)
                if abs(erste.rahmen.midY - s.rahmen.midY) < hoehe * 0.5 {
                    gruppen[gruppen.count - 1].append(s)
                    continue
                }
            }
            gruppen.append([s])
        }
        return gruppen.map { g in
            g.sorted { $0.rahmen.minX < $1.rahmen.minX }.map(\.text).joined(separator: " ")
        }
    }

    /// Text aller Seiten von Bildern.
    static func text(aus bilder: [UIImage], fortschritt: ((Int) -> Void)? = nil) async -> String {
        await seiten(aus: bilder, fortschritt: fortschritt).joined(separator: "\n\n")
    }

    /// Text JE SEITE — eine Seite ohne Text bleibt als leerer Eintrag
    /// stehen, damit die Zählung zu den Seiten passt.
    static func seiten(aus bilder: [UIImage], fortschritt: ((Int) -> Void)? = nil) async -> [String] {
        var seiten: [String] = []
        for (i, bild) in bilder.enumerated() {
            fortschritt?(i)
            if let cg = Bildwerk.aufrecht(bild).cgImage {
                seiten.append(await text(aus: cg))
            } else {
                seiten.append("")
            }
        }
        return seiten
    }

    /// Text eines PDFs: die Textebene, wenn es eine gibt (PDF aus einer
    /// E-Mail), sonst die gerenderten Seiten über die Texterkennung (Scan).
    static func text(ausPDF daten: Data) async -> String {
        await seiten(ausPDF: daten).joined(separator: "\n\n")
    }

    static func seiten(ausPDF daten: Data) async -> [String] {
        guard let dokument = PDFDocument(data: daten) else { return [] }
        var seiten: [String] = []
        for i in 0..<dokument.pageCount {
            guard let seite = dokument.page(at: i) else { continue }
            let eigen = seite.string ?? ""
            // Unter zwanzig Zeichen ist keine Textebene da, nur Versprengtes.
            if eigen.filter({ !$0.isWhitespace }).count >= 20 {
                seiten.append(eigen)
            } else if let bild = PDFWerk.bild(von: seite, breite: 2000), let cg = bild.cgImage {
                seiten.append(await text(aus: cg))
            } else {
                seiten.append("")
            }
        }
        return seiten
    }
}
