import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Setzt die Textstücke der Texterkennung zu ZEILEN zusammen — reine
/// Foundation, damit es sich ohne iPhone prüfen lässt.
///
/// Vision liefert Textstücke mit Lage, aber keine Zeilen: Eine Zeile der
/// Leistungstabelle kommt oft als fünf getrennte Stücke an. Der
/// Rechnungsleser braucht sie beisammen — „Rechnungsbetrag" und „77,93 €"
/// stehen nur in derselben Zeile, wenn man sie wieder zusammensetzt.
/// Zusammengesetzt wird nach der senkrechten Mitte.
///
/// Seit 1.0.8: Liegen zwei Stücke einer Zeile WEIT auseinander (andere
/// Spalte, etwa die drei Spalten einer Fußzeile), stehen sie mit einem
/// TABULATOR statt einem Leerzeichen beisammen. Für die Regeln ist ein Tab
/// Leerraum wie ein Leerzeichen (`\s`), aber wer einen Namen herausschneidet
/// („Kontoinhaber: Dr. Huber"), weiß jetzt, wo die Nachbarspalte beginnt —
/// bis 1.0.7 lief der Name in „IBAN …" der Nachbarspalte hinein und wurde
/// verworfen.
enum Zeilenbau {
    struct Stueck {
        var text: String
        /// Lage wie bei Vision: 0…1, Ursprung unten links.
        var rahmen: CGRect
    }

    /// - Parameter verhaeltnis: Höhe ÷ Breite des Bildes — Vision rechnet in
    ///   Bruchteilen von Breite bzw. Höhe; um einen Abstand mit der
    ///   Schrifthöhe zu vergleichen, braucht es das Seitenverhältnis.
    static func zeilen(aus stuecke: [Stueck], verhaeltnis: Double = 1.414) -> [String] {
        // Vision rechnet von unten nach oben — oben ist also das größere y.
        let sortiert = stuecke.sorted { $0.rahmen.midY > $1.rahmen.midY }
        var gruppen: [[Stueck]] = []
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
            let reihe = g.sorted { $0.rahmen.minX < $1.rahmen.minX }
            var zeile = ""
            for (i, s) in reihe.enumerated() {
                if i > 0 {
                    let vorher = reihe[i - 1]
                    let luecke = Double(s.rahmen.minX - vorher.rahmen.maxX)
                    let schrift = Double(max(s.rahmen.height, vorher.rahmen.height)) * verhaeltnis
                    zeile += luecke > schrift * 2.5 ? "\t" : " "
                }
                zeile += s.text
            }
            return zeile
        }
    }
}
