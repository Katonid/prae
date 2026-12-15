import Foundation
import ImageIO
import UIKit

// DURCHSICHTIGE BILDER OHNE WEISSEN RAND (ab 1.0.73).
//
// Frage des Nutzers 12/2026: „Kann die App PDF-Dateien mit transparentem
// Hintergrund bzw. PNG-Dateien mit transparentem Hintergrund eben auch
// transparent darstellen?" — und danach „Bitte setze beides um."
//
// Ein PNG kam schon immer mit Alphakanal ins Buch (Ablage, Vorschau, PDF).
// Was die Durchsicht zunichtemachte, war der weiße Fotorand des Lebensbuchs:
// Er ist ein weißes Rechteck UNTER dem ganzen Bild (Bildschirm:
// `blockAnsicht`, PDF: `Buchausgabe`), und im PDF dazu die weiße Fläche,
// an der der Schatten hängt (`Seitensatz.zeichneSchatten`).
//
// Jetzt sieht die App bei jedem Bild EINMAL nach, ob es wirklich
// durchsichtige Bildpunkte hat — nicht nur einen Alphakanal: Ein PNG mit
// Kanal, aber durchweg deckend, ist ein gewöhnliches Foto und behält
// seinen Rand. Das Ergebnis steht in `Foto.durchsichtig`; nachgesehen wird
// im Hintergrund beim Öffnen und nach jeder Änderung, wenn ein Foto noch
// keinen Befund hat (neu eingelesen, ersetzt, aus einer PDF).
enum Durchsicht {
    /// `true`, wenn das Bild durchsichtige Stellen hat; `nil`, wenn die
    /// Datei (noch) nicht lesbar ist — dann wird es später erneut versucht.
    static func pruefe(_ adresse: URL) -> Bool? {
        guard let quelle = CGImageSourceCreateWithURL(adresse as CFURL, nil),
              CGImageSourceGetCount(quelle) > 0 else { return nil }
        // Ohne Alphakanal kann nichts durchscheinen — das sind fast alle
        // Fotos (HEIC, JPEG), und für sie reicht der Kopf der Datei.
        if let merkmale = CGImageSourceCopyPropertiesAtIndex(quelle, 0, nil) as? [CFString: Any],
           let alpha = merkmale[kCGImagePropertyHasAlpha] as? Bool, !alpha
        {
            return false
        }
        let wunsch: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 160,
        ]
        guard let bild = CGImageSourceCreateThumbnailAtIndex(quelle, 0, wunsch as CFDictionary)
        else { return nil }
        switch bild.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: break
        }
        // Die Bildpunkte selbst: in eine kleine RGBA-Fläche gezeichnet und
        // den Alphawert gelesen. Eine einzige deutlich durchsichtige Stelle
        // genügt (eine freigestellte Figur hat davon Tausende; ein deckendes
        // Bild keine).
        let breite = bild.width, hoehe = bild.height
        guard breite > 0, hoehe > 0 else { return false }
        var punkte = [UInt8](repeating: 255, count: breite * hoehe * 4)
        let gezeichnet: Bool = punkte.withUnsafeMutableBytes { speicher in
            guard let ort = speicher.baseAddress,
                  let flaeche = CGContext(data: ort, width: breite, height: hoehe,
                                          bitsPerComponent: 8, bytesPerRow: breite * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            flaeche.clear(CGRect(x: 0, y: 0, width: breite, height: hoehe))
            flaeche.draw(bild, in: CGRect(x: 0, y: 0, width: breite, height: hoehe))
            return true
        }
        guard gezeichnet else { return nil }
        var stelle = 3
        while stelle < punkte.count {
            if punkte[stelle] < 240 { return true }
            stelle += 4
        }
        return false
    }
}

extension Reise {
    /// Die Wirkung eines Blocks samt der Frage, ob sein Bild durchsichtig
    /// ist. Für Wege ohne `Reisewerk` (PDF); sucht das Foto linear.
    func wirkung(_ block: Block) -> Blockwirkung {
        let durchsichtig = block.fotoID.flatMap { foto($0)?.durchsichtig } ?? false
        return block.wirkung(gestaltung, durchsichtig: durchsichtig)
    }
}

extension Reisewerk {
    /// Dasselbe über den Stellenvorrat der Fotos (ab 1.0.56) — für alles,
    /// was je Zeichnen fragt.
    func wirkung(_ block: Block) -> Blockwirkung {
        let durchsichtig = block.fotoID.flatMap { foto($0)?.durchsichtig } ?? false
        return block.wirkung(reise.gestaltung, durchsichtig: durchsichtig)
    }

    /// Sieht bei allen Fotos ohne Befund nach (im Hintergrund, je Werk nur
    /// ein Lauf zugleich). Billig zu rufen: Ohne offene Fotos passiert nichts.
    func durchsichtNachtragen() {
        guard !durchsichtLaeuft else { return }
        let offen = reise.fotos.filter { $0.durchsichtig == nil }.map { ($0.id, $0.datei) }
        guard !offen.isEmpty else { return }
        durchsichtLaeuft = true
        let kennung = reise.id
        Task.detached(priority: .utility) { [weak self] in
            var befunde: [UUID: Bool] = [:]
            for (id, datei) in offen {
                if let befund = Durchsicht.pruefe(Bildarchiv.shared.pfad(kennung, datei: datei)) {
                    befunde[id] = befund
                }
            }
            let ergebnis = befunde
            await MainActor.run {
                self?.durchsichtUebernehmen(ergebnis, dateien: Dictionary(offen, uniquingKeysWith: { a, _ in a }))
            }
        }
    }

    private func durchsichtUebernehmen(_ befunde: [UUID: Bool], dateien: [UUID: String]) {
        durchsichtLaeuft = false
        guard !befunde.isEmpty else { return }
        var geaendert = false
        var neu = reise
        for stelle in neu.fotos.indices {
            let foto = neu.fotos[stelle]
            // Nur übernehmen, wenn das Foto noch dieselbe Datei trägt — ein
            // inzwischen ersetztes Bild wird beim nächsten Lauf geprüft.
            guard foto.durchsichtig == nil, let befund = befunde[foto.id],
                  dateien[foto.id] == foto.datei else { continue }
            neu.fotos[stelle].durchsichtig = befund
            geaendert = true
        }
        if geaendert { reise = neu }
    }
}
