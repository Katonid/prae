// Was wird an welchem Tag gezeigt, und was liegt wie lange in der Cloud? Reine Rechnung.
import Foundation

enum Fenster {
    /// So viele Tage darf der Empfänger zurückblättern.
    static let zurueck = 10
    /// So viele Tage liegen fertig geplant in der Cloud. So lange läuft es ohne Mac weiter.
    /// In dieser Spanne kommt jede Aufnahme des Albums mindestens einmal vor; es liegen also
    /// immer ALLE Fotos in der Cloud (Wunsch des Nutzers: Stromausfall im Urlaub).
    static let voraus = 366
    /// Diese Tage bekommen beim ersten Hochladen alle Empfänger zuerst.
    static let zuerst = 14

    /// In der Reihenfolge, in der hochgeladen wird: heute, die letzten Tage, dann die kommenden.
    static func verteilt(_ heute: Kalendertag, voraus: Int = voraus) -> [Kalendertag] {
        ([0] + (1...zurueck).map { -$0 } + Array(1...voraus)).map { heute.verschoben(um: $0) }
    }
    /// Heute zuerst.
    static func sichtbar(_ heute: Kalendertag) -> [Kalendertag] {
        (0...zurueck).map { heute.verschoben(um: -$0) }
    }
}

struct Aufnahme: Codable, Hashable, Identifiable, Sendable {
    /// Auf allen Geräten des Verteilers gleich (aus der iCloud-Kennung des Fotos).
    var id: String
    var tag: Kalendertag
    var uhrzeit: String
    var istVideo: Bool
    var istLive: Bool
    /// Breite geteilt durch Höhe.
    var form: Double
    var text: String?
    var jahre = 0
    /// 0 = genau der Jahrestag, sonst wie viele Tage der Jahrestag her ist.
    var abstand = 0
    /// Welches Gerät des Verteilers sie beigesteuert hat.
    var geraet = ""
}

struct Tagesblatt: Codable, Equatable, Sendable {
    var tag: Kalendertag
    var aufnahmen: [Aufnahme]

    var abstand: Int { aufnahmen.first?.abstand ?? 0 }

    /// Nach Jahren, jüngste Erinnerung zuerst.
    var gruppen: [Gruppe] {
        Dictionary(grouping: aufnahmen, by: \.jahre)
            .map { Gruppe(jahre: $0.key, aufnahmen: $0.value.sorted { ($0.tag.nr, $0.uhrzeit, $0.id) < ($1.tag.nr, $1.uhrzeit, $1.id) }) }
            .sorted { $0.jahre < $1.jahre }
    }
}

struct Gruppe: Identifiable, Equatable {
    let jahre: Int
    let aufnahmen: [Aufnahme]
    var id: Int { jahre }

    var ueberschrift: String {
        let text = jahre == 1 ? "Vor einem Jahr" : "Vor \(jahre) Jahren"
        let n = aufnahmen.first?.abstand ?? 0
        return n == 0 ? text : text + ", \(n == 1 ? "einen Tag" : "\(n) Tage") früher"
    }
}

enum Plan {
    /// Aufnahmen vom selben Tag früherer Jahre. Gibt es keine, die vom letzten Tag DAVOR,
    /// der welche hat – nie von einem späteren: Der ist noch nicht dran.
    static func blatt(fuer heute: Kalendertag, aus alle: [Aufnahme]) -> Tagesblatt {
        let nr = heute.nr
        var bester = Int.max
        var treffer: [Aufnahme] = []
        for a in alle {
            for jahr in [heute.jahr, heute.jahr - 1] where jahr > a.tag.jahr {
                let abstand = nr - a.tag.jahrestag(in: jahr).nr
                guard abstand >= 0 else { continue }     // Jahrestag kommt erst noch
                if abstand < bester { bester = abstand; treffer = [] }
                if abstand == bester {
                    var b = a
                    b.jahre = jahr - a.tag.jahr
                    b.abstand = abstand
                    treffer.append(b)
                }
                break
            }
        }
        return Tagesblatt(tag: heute, aufnahmen: treffer.sorted { $0.id < $1.id })
    }

    /// Mac und iPhone verteilen beide, kennen aber nicht immer dieselben Fotos. Deshalb nimmt
    /// ein Gerät nur weg, was es selbst beigesteuert hat. Der Mac übernimmt alles, was er auch
    /// kennt; was dort aus dem Album fliegt, verschwindet also in jedem Fall.
    static func vereint(eigenes: Tagesblatt, vorhanden: Tagesblatt?, geraet: String, uebernimmt: Bool) -> Tagesblatt {
        var aus = eigenes.aufnahmen.map { a in var b = a; b.geraet = geraet; return b }
        for alt in vorhanden?.aufnahmen ?? [] where alt.geraet != geraet {
            if let i = aus.firstIndex(where: { $0.id == alt.id }) {
                if !uebernimmt { aus[i].geraet = alt.geraet }
            } else {
                aus.append(alt)
            }
        }
        let naechster = aus.map(\.abstand).min() ?? 0
        return Tagesblatt(tag: eigenes.tag, aufnahmen: aus.filter { $0.abstand == naechster }.sorted { $0.id < $1.id })
    }
}
