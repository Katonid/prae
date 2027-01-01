import SwiftUI

/// Alles, worin sich die Apps unterscheiden. Jede App legt in ihrem Ordner
/// `extension Ort { static let hier = Ort(…) }` an; der Kern kennt keinen Ort.
struct Ort {
    /// Erscheint als „<name> live“.
    let name: String
    /// `kameras.js` auf GitHub Pages. Beigelegt ist eine Kopie als `kameras.js.txt`.
    let liste: URL
    let akzent: Color
    /// Schrift auf der Akzentfarbe.
    let aufAkzent: Color
    /// Dunkelster Ton, auch Grund der Kacheln.
    let grund: Color
    /// Verlauf des Himmels von oben, endet auf `grund`.
    let himmel: [Color]
    /// Malt die Silhouette in die untere Hälfte des Fensters.
    let silhouette: (inout GraphicsContext, CGSize) -> Void
    /// Bewegter Vordergrund darüber, mit der Zeit in Sekunden; etwa Wellen.
    var bewegt: ((inout GraphicsContext, CGSize, TimeInterval) -> Void)?

    var titel: String { "\(name) live" }
    static let kennung = Bundle.main.bundleIdentifier ?? "ortelive"
}

extension Color {
    static var nacht: Color { Ort.hier.grund }
    static var akzent: Color { Ort.hier.akzent }
}
