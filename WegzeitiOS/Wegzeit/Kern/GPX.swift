import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

// Dieser Ordner kommt ohne MapKit und SwiftUI aus, damit er sich auch unter
// Linux übersetzen und prüfen lässt (`Kernpruefung/pruefen.sh`).

struct Punkt: Equatable {
    var breite: Double
    var laenge: Double
    var hoehe: Double?
    /// Sekunden seit 1970 (Weltzeit).
    var zeit: Double?

    /// Abstand in Metern (Haversine).
    func abstand(zu p: Punkt) -> Double {
        let r = Double.pi / 180
        let db = (p.breite - breite) * r, dl = (p.laenge - laenge) * r
        let a = sin(db / 2) * sin(db / 2)
            + cos(breite * r) * cos(p.breite * r) * sin(dl / 2) * sin(dl / 2)
        return 2 * 6_371_000 * asin(min(1, sqrt(a)))
    }
}

struct Track {
    var name = ""
    /// Zwischen zwei Abschnitten wurde nicht aufgezeichnet.
    var abschnitte: [[Punkt]] = []

    /// Tragen die Punkte überwiegend Uhrzeiten, und vergeht dabei Zeit?
    var hatZeiten: Bool {
        let alle = abschnitte.joined()
        let zeiten = alle.compactMap(\.zeit)
        guard zeiten.count >= 2, zeiten.count * 2 >= alle.count else { return false }
        return zeiten.min()! < zeiten.max()!
    }
}

struct Wegpunkt {
    var name: String
    var ort: Punkt
}

struct GPXDatei {
    var tracks: [Track] = []
    var wegpunkte: [Wegpunkt] = []
    /// Die Datei bricht mittendrin ab; gezeigt wird, was bis dahin lesbar war.
    var abgebrochen = false

    /// Alle Tracks hintereinander. `nil`, wenn das keinen Sinn ergibt: nur
    /// einer da, Zeiten gemischt oder zeitlich überlappend (zwei Geräte
    /// zugleich – der Punkt spränge zwischen ihnen hin und her).
    var alleZusammen: Track? {
        guard tracks.count > 1 else { return nil }
        let mitZeit = tracks.filter(\.hatZeiten)
        if mitZeit.isEmpty {
            return Track(name: "", abschnitte: tracks.flatMap(\.abschnitte))
        }
        guard mitZeit.count == tracks.count else { return nil }
        let spannen = tracks.map { t -> (von: Double, bis: Double, track: Track) in
            let z = t.abschnitte.joined().compactMap(\.zeit)
            return (z.min()!, z.max()!, t)
        }.sorted { $0.von < $1.von }
        for (a, b) in zip(spannen, spannen.dropFirst()) where b.von < a.bis { return nil }
        return Track(name: "", abschnitte: spannen.flatMap(\.track.abschnitte))
    }
}

enum GPXFehler: LocalizedError {
    case unlesbar, ohneStrecke

    var errorDescription: String? {
        switch self {
        case .unlesbar: return "Das ist keine lesbare GPX-Datei."
        case .ohneStrecke: return "In der Datei steht keine Strecke (weder Track noch Route)."
        }
    }
}

final class GPXLeser: NSObject, XMLParserDelegate {
    private var pfad: [String] = []
    private var text = ""
    private var istGPX = false
    private var punkt: Punkt?
    private var punktname = ""
    private var abschnitt: [Punkt] = []
    private var track = Track()
    private var tracks: [Track] = []
    private var routen: [Track] = []
    private var wegpunkte: [Wegpunkt] = []

    static func lesen(_ daten: Data) throws -> GPXDatei {
        let leser = GPXLeser()
        let parser = XMLParser(data: daten)
        parser.delegate = leser
        // Offene Marken zählen mit: Nicht jeder Parser meldet das vorzeitige Ende.
        let ganz = parser.parse() && leser.pfad.isEmpty
        if !ganz { leser.restSichern() }
        guard leser.istGPX else { throw GPXFehler.unlesbar }
        // Eine Route ist die geplante Linie; liegt daneben eine Aufzeichnung,
        // zählt die Aufzeichnung.
        let brauchbar = { (t: Track) in t.abschnitte.reduce(0) { $0 + $1.count } >= 2 }
        var strecken = leser.tracks.filter(brauchbar)
        if strecken.isEmpty { strecken = leser.routen.filter(brauchbar) }
        guard !strecken.isEmpty else { throw ganz ? GPXFehler.ohneStrecke : .unlesbar }
        return GPXDatei(tracks: strecken, wegpunkte: leser.wegpunkte, abgebrochen: !ganz)
    }

    /// Bei einer abgeschnittenen Datei fehlen die schließenden Marken.
    private func restSichern() {
        if !abschnitt.isEmpty { track.abschnitte.append(abschnitt) }
        guard !track.abschnitte.isEmpty else { return }
        if pfad.contains("rte") { routen.append(track) } else { tracks.append(track) }
    }

    /// Manche Programme schreiben `gpx:trkpt` statt `trkpt`.
    private func kurz(_ name: String) -> String {
        name.split(separator: ":").last.map(String.init) ?? name
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes a: [String: String]) {
        let name = kurz(name)
        pfad.append(name)
        text = ""
        switch name {
        case "gpx": istGPX = true
        case "trk", "rte": track = Track(); abschnitt = []
        case "trkseg": abschnitt = []
        case "trkpt", "rtept", "wpt":
            punktname = ""
            punkt = nil
            if let b = zahl(a["lat"]), let l = zahl(a["lon"]), abs(b) <= 90, abs(l) <= 180 {
                punkt = Punkt(breite: b, laenge: l)
            }
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters s: String) { text += s }
    func parser(_ parser: XMLParser, foundCDATA d: Data) { text += String(decoding: d, as: UTF8.self) }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?,
                qualifiedName: String?) {
        let name = kurz(name)
        if !pfad.isEmpty { pfad.removeLast() }
        // Nur unmittelbare Kinder zählen: In <extensions> stehen gern
        // gleichnamige Felder mit anderer Bedeutung.
        let eltern = pfad.last ?? ""
        let inhalt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        text = ""
        let imPunkt = ["trkpt", "rtept", "wpt"].contains(eltern)
        switch name {
        case "ele" where imPunkt: punkt?.hoehe = zahl(inhalt)
        case "time" where imPunkt: punkt?.zeit = Zeitstempel.lesen(inhalt)
        case "name" where imPunkt: punktname = inhalt
        case "name" where eltern == "trk" || eltern == "rte": track.name = inhalt
        case "trkpt", "rtept":
            if let punkt { abschnitt.append(punkt) }
            punkt = nil
        case "wpt":
            if let punkt { wegpunkte.append(Wegpunkt(name: punktname, ort: punkt)) }
            punkt = nil
        case "trkseg":
            if !abschnitt.isEmpty { track.abschnitte.append(abschnitt) }
            abschnitt = []
        case "trk":
            tracks.append(track)
            track = Track()
        case "rte":
            if !abschnitt.isEmpty { track.abschnitte.append(abschnitt) }
            abschnitt = []
            routen.append(track)
            track = Track()
        default: break
        }
    }

    private func zahl(_ s: String?) -> Double? {
        guard let s, let z = Double(s.trimmingCharacters(in: .whitespaces)), z.isFinite else { return nil }
        return z
    }
}

/// ISO-8601 von Hand gelesen: `ISO8601DateFormatter` braucht für
/// Sekundenbruchteile einen zweiten Anlauf und ist bei zehntausenden
/// Punkten spürbar langsam. Ohne Zonenangabe gilt Weltzeit, wie GPX es
/// vorschreibt.
enum Zeitstempel {
    static func lesen(_ s: String) -> Double? {
        let z = Array(s.utf8)
        func n(_ von: Int, _ anzahl: Int) -> Int? {
            guard von + anzahl <= z.count else { return nil }
            var w = 0
            for b in z[von..<von + anzahl] {
                guard b >= 48, b <= 57 else { return nil }
                w = w * 10 + Int(b - 48)
            }
            return w
        }
        guard z.count >= 19, let jahr = n(0, 4), z[4] == 45, let monat = n(5, 2), z[7] == 45,
              let tag = n(8, 2), let std = n(11, 2), z[13] == 58, let min = n(14, 2),
              z[16] == 58, let sek = n(17, 2),
              (1...12).contains(monat), (1...31).contains(tag), std < 25, min < 60, sek < 61
        else { return nil }
        var i = 19
        var bruch = 0.0
        if i < z.count, z[i] == 46 || z[i] == 44 {
            i += 1
            var stelle = 0.1
            while i < z.count, z[i] >= 48, z[i] <= 57 {
                bruch += Double(z[i] - 48) * stelle
                stelle /= 10
                i += 1
            }
        }
        var versatz = 0
        if i < z.count, z[i] == 43 || z[i] == 45, let h = n(i + 1, 2) {
            let doppelpunkt = i + 3 < z.count && z[i + 3] == 58
            let m = n(i + (doppelpunkt ? 4 : 3), 2) ?? 0
            versatz = (h * 60 + m) * 60 * (z[i] == 45 ? -1 : 1)
        }
        // Tage seit 1970 im gregorianischen Kalender (Hinnant).
        let j = monat <= 2 ? jahr - 1 : jahr
        let aera = (j >= 0 ? j : j - 399) / 400
        let ja = j - aera * 400
        let tj = (153 * (monat + (monat > 2 ? -3 : 9)) + 2) / 5 + tag - 1
        let tage = aera * 146_097 + ja * 365 + ja / 4 - ja / 100 + tj - 719_468
        return Double(tage * 86_400 + std * 3_600 + min * 60 + sek - versatz) + bruch
    }
}
