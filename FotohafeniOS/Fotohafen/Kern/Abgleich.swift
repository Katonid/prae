import Foundation

/// Erkennt, ob ein Bild schon auf der DiskStation liegt — auch wenn eine
/// andere App es dorthin gebracht, umbenannt oder umgewandelt hat.
enum Abgleich {
    enum Art: Int { case bild = 0, roh = 1, video = 2 }

    static func art(endung: String) -> Art? {
        let e = endung.lowercased()
        if ["dng", "raw", "cr2", "cr3", "nef", "arw"].contains(e) { return .roh }
        if Eintrag.bildendungen.contains(e) { return .bild }
        if Eintrag.videoendungen.contains(e) { return .video }
        return nil
    }

    /// Eine Datei auf der DiskStation.
    struct Datei: Equatable {
        var pfad: String
        var art: Art
        var groesse: Int64
        var zeit: Double

        var name: String { String(pfad[pfad.index(after: pfad.lastIndex(of: "/") ?? pfad.startIndex)...]) }
        var stamm: String { name.lastIndex(of: ".").map { String(name[..<$0]) } ?? name }
        var ordner: String { pfad.lastIndex(of: "/").map { String(pfad[..<$0]) } ?? "" }
    }

    enum Urteil: Equatable {
        case da(Datei)
        /// Gleich groß, sonst spricht nichts dafür: Prüfsumme vergleichen.
        case zweifel([Datei])
        case neu
    }

    /// - Parameters:
    ///   - stamm: Name ohne Endung, wie ihn die Mediathek kennt.
    ///   - aufnahme: Aufnahmezeit (die Dateizeit, die gute Apps setzen).
    ///   - gefunden: Dateien mit gleicher Größe ODER gleichem Namen.
    static func urteil(stamm: String, art: Art, groesse: Int64, aufnahme: Double?, gefunden: [Datei]) -> Urteil {
        let gleicheArt = gefunden.filter { $0.art == art }
        let klein = stamm.lowercased()
        func nameGleich(_ d: Datei) -> Bool { d.stamm.lowercased() == klein }
        func zeitGleich(_ d: Datei) -> Bool { aufnahme.map { gleicheZeit($0, d.zeit) } ?? false }
        /// Auch „2024-05-01 IMG_1234“ oder „IMG_1234 (1)“.
        func nameEnthalten(_ d: Datei) -> Bool { klein.count >= 6 && d.stamm.lowercased().contains(klein) }

        let gleichGross = gleicheArt.filter { $0.groesse == groesse }
        if let d = gleichGross.first(where: { nameGleich($0) || nameEnthalten($0) || zeitGleich($0) }) { return .da(d) }
        // Gleicher Name UND dieselbe Sekunde, aber andere Größe: dasselbe
        // Bild, von einer anderen App umgewandelt (HEIC → JPG) oder verkleinert.
        if let d = gleicheArt.first(where: { nameGleich($0) && zeitGleich($0) }) { return .da(d) }
        return gleichGross.isEmpty ? .neu : .zweifel(gleichGross)
    }

    /// Dieselbe Sekunde — auch um ganze Stunden verschoben, denn manche App
    /// legt Ortszeit als Weltzeit ab.
    static func gleicheZeit(_ a: Double, _ b: Double) -> Bool {
        let abstand = abs(a - b)
        guard abstand <= 14 * 3600 + 2 else { return false }
        let rest = abstand.truncatingRemainder(dividingBy: 3600)
        return min(rest, 3600 - rest) <= 2
    }
}
