// Welche Tage des Jahres haben Aufnahmen, welche nicht? Reine Rechnung.
import Foundation

struct Jahrestag: Hashable, Identifiable, Sendable {
    let monat: Int, tag: Int
    var id: Int { monat * 100 + tag }

    /// Alle 366 Tage, mit dem 29. Februar.
    static let alle: [Jahrestag] = (0..<366).map {
        let t = Kalendertag(2024, 1, 1).verschoben(um: $0)
        return Jahrestag(monat: t.monat, tag: t.tag)
    }
    func text(_ muster: String = "d. MMMM") -> String { Kalendertag(2024, monat, tag).text(muster) }
}

struct Jahresuebersicht: Sendable {
    /// Je Tag die Aufnahmen, jüngste zuerst.
    let tage: [Jahrestag: [Aufnahme]]

    init(_ alle: [Aufnahme]) {
        tage = Dictionary(grouping: alle) { Jahrestag(monat: $0.tag.monat, tag: $0.tag.tag) }
            .mapValues { $0.sorted { ($1.tag.nr, $0.uhrzeit, $0.id) < ($0.tag.nr, $1.uhrzeit, $1.id) } }
    }

    var fehlende: [Jahrestag] { Jahrestag.alle.filter { tage[$0] == nil } }

    struct Luecke: Identifiable, Equatable {
        let von: Jahrestag, bis: Jahrestag, anzahl: Int
        var id: Int { von.id }
        var text: String { anzahl == 1 ? von.text() : "\(von.text()) bis \(bis.text())" }
    }
    /// Zusammenhängende Tage ohne Aufnahme.
    var luecken: [Luecke] {
        var aus: [Luecke] = [], beginn: Int?
        for i in 0...Jahrestag.alle.count {
            let leer = i < Jahrestag.alle.count && tage[Jahrestag.alle[i]] == nil
            if leer { beginn = beginn ?? i } else if let b = beginn {
                aus.append(Luecke(von: Jahrestag.alle[b], bis: Jahrestag.alle[i - 1], anzahl: i - b))
                beginn = nil
            }
        }
        return aus
    }

    /// Was an einem leeren Tag stehen bleibt: der letzte Tag davor mit Aufnahmen, auch über den Jahreswechsel.
    func ersatz(fuer t: Jahrestag) -> Jahrestag? {
        guard let i = Jahrestag.alle.firstIndex(of: t) else { return nil }
        return (1..<366).lazy.map { Jahrestag.alle[(i - $0 + 366) % 366] }.first { tage[$0] != nil }
    }
}
