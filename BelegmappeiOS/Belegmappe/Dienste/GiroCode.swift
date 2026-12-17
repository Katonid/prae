import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// Der GiroCode (EPC-QR-Code, „Scan2Pay"): ein QR-Code, den viele
/// Banking-Apps lesen und daraus eine fertig ausgefüllte Überweisung machen.
///
/// Eine App kann keine Überweisung AUSLÖSEN — dafür gibt es auf iOS keine
/// Schnittstelle, und der Weg über PSD2 braucht eine Zulassung als
/// Zahlungsauslösedienst. Der GiroCode ist der Weg, der ohne all das geht:
/// Die Überweisung macht die Bank-App, aber niemand tippt mehr eine IBAN ab.
///
/// Aufbau nach EPC069-12, Fassung 002 (BIC darf leer bleiben):
///
///     BCD / 002 / 1 / SCT / BIC / Name / IBAN / EUR12.34 / / / Verwendungszweck
enum GiroCode {
    static func inhalt(name: String, iban: String, bic: String, cent: Int?, zweck: String) -> String? {
        let i = iban.uppercased().filter { !$0.isWhitespace }
        guard Rechnungsleser.ibanGueltig(i) else { return nil }
        let empfaenger = String(name.trimmingCharacters(in: .whitespaces).prefix(70))
        guard !empfaenger.isEmpty else { return nil }
        var betrag = ""
        if let cent, cent > 0, cent <= 99_999_999_999 {
            betrag = String(format: "EUR%d.%02d", cent / 100, cent % 100)
        }
        return [
            "BCD", "002", "1", "SCT",
            bic.uppercased().filter { !$0.isWhitespace },
            empfaenger, i, betrag,
            "", "",
            String(zweck.replacingOccurrences(of: "\n", with: " ").prefix(140)),
        ].joined(separator: "\n")
    }

    static func bild(_ inhalt: String, kante: CGFloat = 900) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(inhalt.utf8)
        f.correctionLevel = "M"
        guard let roh = f.outputImage else { return nil }
        let faktor = kante / roh.extent.width
        let gross = roh.samplingNearest().transformed(by: CGAffineTransform(scaleX: faktor, y: faktor))
        guard let cg = CIContext().createCGImage(gross, from: gross.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
