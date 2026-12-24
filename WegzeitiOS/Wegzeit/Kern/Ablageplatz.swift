import Foundation

/// Unter welchem Namen eine Datei in einen Ordner kommt.
enum Ablageplatz: Equatable {
    /// Genau diese Datei liegt dort schon.
    case schonDa(String)
    case frei(String)

    var name: String {
        switch self {
        case .schonDa(let name), .frei(let name): return name
        }
    }

    /// Nichts wird überschrieben: Bei gleichem Namen, aber anderem Inhalt
    /// wird durchgezählt. `inhalt` darf `nil` liefern (nicht lesbar) – dann
    /// gilt die vorhandene Datei als eine andere.
    static func suchen(stamm: String, daten: Data, belegt: (String) -> Bool,
                       inhalt: (String) -> Data?) -> Ablageplatz {
        var name = stamm + ".gpx"
        var nr = 2
        while belegt(name) {
            if inhalt(name) == daten { return .schonDa(name) }
            name = "\(stamm) \(nr).gpx"
            nr += 1
        }
        return .frei(name)
    }
}
