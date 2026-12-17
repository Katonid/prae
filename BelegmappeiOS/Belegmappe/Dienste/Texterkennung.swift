import Foundation
import PDFKit
import UIKit
import Vision

/// Texterkennung auf dem Gerät (Vision). Nichts geht ins Netz.
enum Texterkennung {

    /// Text einer Seite, ZEILENWEISE in Lesereihenfolge (`Zeilenbau`).
    ///
    /// Bankdaten bekommen eine zweite Chance (1.0.8, Ansage des Nutzers:
    /// „die Bankverbindung steht doch in der Fußzeile"):
    /// - Je Textstück fragt die App bis zu fünf Lesarten ab; scheitert die
    ///   erste an der IBAN-Prüfsumme, gilt die erste, die sie besteht.
    /// - Steht „IBAN" oder „Konto" auf der Seite, aber keine gültige IBAN
    ///   wurde gefunden, wird die Seite ein zweites Mal OHNE Sprachkorrektur
    ///   gelesen — die „verbessert" Ziffernblöcke gern zu Wörtern. Von
    ///   diesem Durchgang zählen nur Zeilen mit gültiger IBAN.
    static func text(aus bild: CGImage) async -> String {
        let verhaeltnis = Double(bild.height) / Double(max(bild.width, 1))
        return await Task.detached(priority: .userInitiated) { () -> String in
            var zeilen = Zeilenbau.zeilen(aus: erkennen(bild, sprachkorrektur: true), verhaeltnis: verhaeltnis)
            if Rechnungsleser.bankdatenNachlesen(zeilen) {
                let zweite = Zeilenbau.zeilen(aus: erkennen(bild, sprachkorrektur: false), verhaeltnis: verhaeltnis)
                zeilen += zweite.filter { Rechnungsleser.iban([$0]) != nil || Rechnungsleser.ibanAusKonto([$0]) != nil }
            }
            return zeilen.joined(separator: "\n")
        }.value
    }

    private static func erkennen(_ bild: CGImage, sprachkorrektur: Bool) -> [Zeilenbau.Stueck] {
        let anfrage = VNRecognizeTextRequest()
        anfrage.recognitionLevel = .accurate
        anfrage.recognitionLanguages = ["de-DE", "en-US"]
        anfrage.usesLanguageCorrection = sprachkorrektur
        // Fußzeilen stehen oft in 6-Punkt-Schrift — nicht übergehen.
        anfrage.minimumTextHeight = 0.004
        let ausfuehrer = VNImageRequestHandler(cgImage: bild, options: [:])
        do {
            try ausfuehrer.perform([anfrage])
        } catch {
            return []
        }
        return (anfrage.results ?? []).compactMap { b in
            let lesarten = b.topCandidates(5).map(\.string)
            guard !lesarten.isEmpty else { return nil }
            return Zeilenbau.Stueck(text: Rechnungsleser.besteLesart(lesarten), rahmen: b.boundingBox)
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
