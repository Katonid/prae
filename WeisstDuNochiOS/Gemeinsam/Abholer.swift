// Die Seite des Empfängers: holt die freigegebenen Tage und räumt ältere wieder weg.
// App und Widget benutzen beide diese Datei.
import CloudKit
import Foundation

struct Person: Codable, Equatable, Sendable {
    var name: String
    /// Gerätübergreifende Kennung des Albums beim Verteiler.
    var album = ""
    var albumTitel = ""
}

enum Namen {
    static let person = "person"
    static func tag(_ t: Kalendertag) -> String { "tag-" + t.kennung }
    static func foto(_ id: String) -> String { "foto-" + id }
    static func tag(aus name: String) -> Kalendertag? {
        name.hasPrefix("tag-") ? Kalendertag(kennung: String(name.dropFirst(4))) : nil
    }
}

/// Was auf dem Gerät des Empfängers liegt.
struct Ablage: Sendable {
    let ordner: URL

    init(_ name: String) {
        ordner = Einstellungen.ordner.appending(path: name)
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        var o = ordner
        var werte = URLResourceValues()
        werte.isExcludedFromBackup = true
        try? o.setResourceValues(werte)
    }

    func bild(_ id: String) -> URL { ordner.appending(path: "foto-\(id).jpg") }
    func film(_ id: String) -> URL { ordner.appending(path: "foto-\(id).mp4") }
    func hat(_ a: Aufnahme) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: bild(a.id).path) && (!(a.istVideo || a.istLive) || fm.fileExists(atPath: film(a.id).path))
    }

    private func json(_ name: String) -> URL { ordner.appending(path: name + ".json") }
    func lies<T: Decodable>(_ typ: T.Type, _ name: String) -> T? {
        (try? Data(contentsOf: json(name))).flatMap { try? JSONDecoder().decode(typ, from: $0) }
    }
    func schreibe(_ daten: Data?, _ name: String) {
        if let daten { try? daten.write(to: json(name), options: .atomic) } else { try? FileManager.default.removeItem(at: json(name)) }
    }
    func blatt(_ tag: Kalendertag) -> Tagesblatt? { lies(Tagesblatt.self, Namen.tag(tag)) }

    func uebernimm(_ id: String, _ fund: Fund) {
        let fm = FileManager.default
        for (von, nach) in [(fund.film, film(id)), (fund.bild, bild(id))] {
            guard let von else { continue }
            try? fm.removeItem(at: nach)
            try? fm.copyItem(at: von, to: nach)
        }
    }

    /// Älteres als zehn Tage verschwindet auch vom Gerät.
    func raeumeAuf(_ heute: Kalendertag) {
        let bleibt = Set(Fenster.sichtbar(heute).map(Namen.tag))
        let fotos = Set(Fenster.sichtbar(heute).compactMap(blatt).flatMap(\.aufnahmen).map { Namen.foto($0.id) })
        for u in (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? [] {
            let name = u.deletingPathExtension().lastPathComponent
            if (name.hasPrefix("tag-") && !bleibt.contains(name)) || (name.hasPrefix("foto-") && !fotos.contains(name)) {
                try? FileManager.default.removeItem(at: u)
            }
        }
    }

    func leere() {
        for u in (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? [] {
            try? FileManager.default.removeItem(at: u)
        }
    }
}

struct Abholer: Sendable {
    let wolke: any Quelle
    let ablage: Ablage

    /// `nurHeute` für das Widget: ein Tag und keine Filme, denn es hat nur Sekunden. `neues` wird nach jedem fertigen Schritt gerufen.
    func hole(nurHeute: Bool = false, neues: @Sendable () async -> Void = {}) async throws {
        // Das Frühere von Geräte- und Serveruhr: Vorstellen der Uhr öffnet keinen Tag.
        let heute = Kalendertag(min(.now, try await wolke.uhr()))
        let tage = nurHeute ? [heute] : Fenster.sichtbar(heute)
        let funde = try await wolke.hole([Namen.person] + tage.map(Namen.tag))
        if let p = funde[Namen.person]?.daten { ablage.schreibe(p, Namen.person) }
        for t in tage { ablage.schreibe(funde[Namen.tag(t)]?.daten, Namen.tag(t)) }
        await neues()
        for a in tage.compactMap(ablage.blatt).flatMap(\.aufnahmen) where nurHeute ? !FileManager.default.fileExists(atPath: ablage.bild(a.id).path) : !ablage.hat(a) {
            try Task.checkCancellation()
            if let fund = try await wolke.hole([Namen.foto(a.id)], ohneFilm: nurHeute)[Namen.foto(a.id)] {
                ablage.uebernimm(a.id, fund)
                await neues()
            }
        }
        ablage.raeumeAuf(heute)
    }

    /// Beim Verteiler hat das Widget je Person einen eigenen Ordner.
    static let widgetOrdner = "Widget-"
    static func widget(_ id: String) -> Abholer {
        let ablage = Ablage(widgetOrdner + id)
        #if DEBUG
        if Ordnerwolke.an { return Abholer(wolke: Ordnerwolke.probe, ablage: ablage) }
        #endif
        return Abholer(wolke: CKWolke(zone: CKRecordZone.ID(zoneName: id), geteilt: false), ablage: ablage)
    }

    /// Der Bereich, den der Empfänger angenommen hat.
    static func empfang() async throws -> Abholer? {
        #if DEBUG
        if Ordnerwolke.an { return Abholer(wolke: Ordnerwolke.probe, ablage: Ablage("Empfang")) }
        #endif
        guard let w = try await CKWolke.bereiche(geteilt: true).first else { return nil }
        return Abholer(wolke: w, ablage: Ablage("Empfang"))
    }
}
