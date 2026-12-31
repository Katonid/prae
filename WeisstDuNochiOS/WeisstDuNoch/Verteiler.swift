import CloudKit
import Photos
import SwiftUI
import WidgetKit

/// Hält für jeden Empfänger das ganze Album und die Tagespläne für ein Jahr in der Cloud.
@MainActor @Observable
final class Verteiler {
    static let shared = Verteiler()

    struct Empfaenger: Identifiable {
        let id: String
        /// Beim eigenen Rückblick die Mediathek, sonst die iCloud.
        let quelle: any Quelle
        var wolke: (any Wolke)? { quelle as? any Wolke }
        var istEigen: Bool { id == Eigen.id }
        var person: Person
        var zustand = "Wird geprüft …"
        var fehler = false
        var albumFehlt = false
        /// Beim letzten vollständigen Durchgang nicht aus der Mediathek zu bekommen.
        var sorgen: [Sorge] = []
    }

    struct Sorge: Identifiable {
        let aufnahme: Aufnahme
        /// Kennung in der Mediathek dieses Geräts.
        let ortlich: String?
        let grund: String
        var id: String { aufnahme.id }
    }

    private(set) var empfaenger: [Empfaenger] = []
    private(set) var eigen: Empfaenger?
    private(set) var geladen = false
    private(set) var laeuft = false
    var meldung: String?
    /// Solange eine Einladung vorbereitet oder verschickt wird, ruht das Hochladen.
    var pausiert = false

    @ObservationIgnored private var nochmal = false
    @ObservationIgnored private var beobachter: Fotobeobachter?
    @ObservationIgnored private var takt: Task<Void, Never>?
    @ObservationIgnored private var bald: Task<Void, Never>?
    @ObservationIgnored private var spaeter: Task<Void, Never>?
    @ObservationIgnored private var wach: NSObjectProtocol?

    private var istMac: Bool { ProcessInfo.processInfo.isMacCatalystApp }

    /// Einmal beim Start in der Rolle „verteilen".
    func starte() {
        guard takt == nil else { return }
        if istMac {
            // Ohne das legt macOS die App im Hintergrund schlafen.
            wach = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                         reason: "Fotos täglich verteilen")
        }
        takt = Task {
            while !Task.isCancelled {
                await laufe()
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    func laufeBald() {
        bald?.cancel()
        bald = Task {
            try? await Task.sleep(for: .seconds(5))
            // Eigene Aufgabe: Ein neuer Aufruf bricht nur das Warten ab, nie ein laufendes Hochladen.
            if !Task.isCancelled { Task { await laufe() } }
        }
    }

    private func spaeterNochmal() {
        spaeter?.cancel()
        spaeter = Task {
            try? await Task.sleep(for: .seconds(120))
            if !Task.isCancelled { laufeBald() }
        }
    }

    private func freieBahn() async throws {
        while pausiert { try await Task.sleep(for: .milliseconds(500)) }
    }

    func laufe() async {
        if laeuft { nochmal = true; return }
        laeuft = true
        defer { laeuft = false }
        repeat {
            nochmal = false
            if Mediathek.erlaubt, beobachter == nil {
                beobachter = Fotobeobachter { Task { @MainActor in Verteiler.shared.laufeBald() } }
            }
            await versorgeEigen()
            do { try await ladeEmpfaenger() } catch {
                // Schon Bekanntes bleibt stehen; eine kurze Störung meldet sich nicht bei jedem Versuch.
                if Geduld.voruebergehend(error) { spaeterNochmal() }
                if !geladen || !Geduld.voruebergehend(error) { meldung = Fehlertext.von(error) }
                geladen = true
                return
            }
            // Beim ersten Mal dauert das Hochladen: Erst bekommen alle die nächsten Tage.
            if empfaenger.count > 1 { for e in empfaenger { await versorge(e, voraus: Fenster.zuerst) } }
            for e in empfaenger { await versorge(e, voraus: Fenster.voraus) }
            WidgetCenter.shared.reloadAllTimelines()
        } while nochmal
    }

    private func setze(_ id: String, _ text: String, fehler: Bool = false, albumFehlt: Bool = false) {
        guard let i = empfaenger.firstIndex(where: { $0.id == id }) else { return }
        empfaenger[i].zustand = text
        empfaenger[i].fehler = fehler
        empfaenger[i].albumFehlt = albumFehlt
    }

    private func ladeEmpfaenger() async throws {
        var wolken: [(String, any Wolke)] = []
        #if DEBUG
        if Ordnerwolke.an { wolken = [("probe", Ordnerwolke.probe)] }
        #endif
        if wolken.isEmpty { wolken = try await CKWolke.bereiche(geteilt: false).map { ($0.zone.zoneName, $0) } }
        var neu: [Empfaenger] = []
        for (id, w) in wolken {
            guard let d = try await w.hole([Namen.person])[Namen.person]?.daten,
                  let p = try? JSONDecoder().decode(Person.self, from: d) else { continue }
            var e = empfaenger.first { $0.id == id } ?? Empfaenger(id: id, quelle: w, person: p)
            e.person = p
            neu.append(e)
        }
        empfaenger = neu.sorted { $0.person.name < $1.person.name }
        geladen = true
        merkeFuerWidget()
    }

    /// Wer entfernt ist, verschwindet auch aus dem Widget, samt Fotos.
    private func merkeFuerWidget() {
        // Solange die iCloud noch nicht gelesen ist, bleiben die bekannten Personen stehen.
        var neu = geladen ? Dictionary(empfaenger.map { ($0.id, $0.person.name) }, uniquingKeysWith: { a, _ in a }) : Einstellungen.personen
        neu[Eigen.id] = eigen?.person.name
        guard neu != Einstellungen.personen else { return }
        Einstellungen.personen = neu
        for u in (try? FileManager.default.contentsOfDirectory(at: Einstellungen.ordner, includingPropertiesForKeys: nil)) ?? []
        where u.lastPathComponent.hasPrefix(Abholer.widgetOrdner) && neu[String(u.lastPathComponent.dropFirst(Abholer.widgetOrdner.count))] == nil {
            try? FileManager.default.removeItem(at: u)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Verteilen

    private func versorge(_ e: Empfaenger, voraus: Int) async {
        guard let wolke = e.wolke else { return }
        guard Mediathek.erlaubt else { return setze(e.id, "Kein voller Zugriff auf die Fotos.", fehler: true) }
        guard let albumID = albumHier(e) else {
            return setze(e.id, "Das Album „\(e.person.albumTitel)“ gibt es auf diesem Gerät nicht.", fehler: true, albumFehlt: true)
        }
        do {
            let geraet = Einstellungen.geraet, mac = istMac, heute = Kalendertag(.now)
            // Alles Rechnen und Warten auf Fotos abseits der Oberfläche.
            let (eigene, ortlich) = try await Task.detached { () throws -> ([Tagesblatt], [String: String]) in
                guard let album = Mediathek.album(albumID) else { throw Mediathek.Packfehler.nichtLadbar }
                let alle = Mediathek.aufnahmen(in: album)
                let roh = Fenster.verteilt(heute, voraus: voraus).map { Plan.blatt(fuer: $0, aus: alle) }
                let fest = Mediathek.festeKennungen(roh.flatMap(\.aufnahmen).map(\.id))
                let blaetter = roh.map { b in
                    Tagesblatt(tag: b.tag, aufnahmen: b.aufnahmen.map { a in var n = a; n.id = fest[a.id] ?? a.id; return n })
                }
                return (blaetter, Dictionary(fest.map { ($0.value, $0.key) }, uniquingKeysWith: { a, _ in a }))
            }.value

            let vorhanden = try await wolke.alle()
            // Ein plötzlich leeres Album ist eher ein laufender Abgleich von „Fotos" als Absicht.
            // Dann bleibt in der Cloud alles stehen. Wer wirklich leeren will, entfernt die Person.
            if ortlich.isEmpty, vorhanden.keys.contains(where: { $0.hasPrefix("foto-") }) {
                return setze(e.id, "Das Album ist hier gerade leer. In der iCloud bleibt alles, wie es war.", fehler: true)
            }
            var plan = eigene.map { b in
                Plan.vereint(eigenes: b, vorhanden: vorhanden[Namen.tag(b.tag)].flatMap { try? JSONDecoder().decode(Tagesblatt.self, from: $0) },
                             geraet: geraet, uebernimmt: mac)
            }

            // Tag für Tag: erst die Fotos, dann das Tagesblatt. So nennt ein Blatt nie ein Foto,
            // das noch fehlt, und schon mitten im ersten Hochladen ist alles Fertige zu sehen.
            var da = Set(vorhanden.keys), versucht = Set<String>(), wartend: [String: Data] = [:]
            let anzahl = Set(plan.flatMap(\.aufnahmen).map(\.id)).filter { !da.contains(Namen.foto($0)) }.count
            var sorgen: [Sorge] = []
            let schreiber = JSONEncoder()
            schreiber.outputFormatting = .sortedKeys
            // Laden Mac und iPhone zugleich, nähmen beide immer dasselbe Foto. Merkt das iPhone,
            // dass jemand mitlädt, macht es vom Ende des Jahres her weiter; man trifft sich.
            var offen = Array(plan.indices), vonHinten = false
            while !offen.isEmpty {
                let i = vonHinten ? offen.removeLast() : offen.removeFirst()
                for a in plan[i].aufnahmen where !da.contains(Namen.foto(a.id)) && versucht.insert(a.id).inserted {
                    let bis = !vonHinten && i > Fenster.zurueck + 1 ? " Versorgt bis \(plan[i - 1].tag.text("d. MMMM yyyy"))." : ""
                    setze(e.id, "Lädt hoch: \(versucht.count) von \(anzahl).\(bis)")
                    try await freieBahn()
                    switch try await lade(a, ortlich[a.id], wolke) {
                    case .geladen: da.insert(Namen.foto(a.id))
                    case .schonDa:
                        da.insert(Namen.foto(a.id))
                        if !mac, i > Fenster.zurueck + Fenster.zuerst { vonHinten = true }
                    case .misslungen(let grund): sorgen.append(Sorge(aufnahme: a, ortlich: ortlich[a.id], grund: grund))
                    }
                    if versucht.count % 10 == 0, !wartend.isEmpty { try await wolke.speichere(wartend); wartend = [:] }
                }
                plan[i].aufnahmen.removeAll { !da.contains(Namen.foto($0.id)) }
                let daten = try schreiber.encode(plan[i]), name = Namen.tag(plan[i].tag)
                if vorhanden[name] != daten { wartend[name] = daten }
            }
            try await freieBahn()
            try await wolke.speichere(wartend)

            guard voraus == Fenster.voraus else { return }
            // Weg kommt, was nicht mehr im Album ist, dazu Tagesblätter älter als zehn Tage.
            let gebraucht = Set(plan.map { Namen.tag($0.tag) } + plan.flatMap(\.aufnahmen).map { Namen.foto($0.id) } + [Namen.person])
            let weg = da.subtracting(gebraucht)
            if !weg.isEmpty { try await wolke.loesche(Array(weg)) }

            if let k = empfaenger.firstIndex(where: { $0.id == e.id }) { empfaenger[k].sorgen = sorgen }
            let bis = plan.last!.tag.text("d. MMMM yyyy")
            if plan.allSatisfy(\.aufnahmen.isEmpty) {
                setze(e.id, "Im Album ist noch nichts.")
            } else if !sorgen.isEmpty {
                setze(e.id, "Versorgt bis \(bis). \(sorgen.count == 1 ? "Eine Aufnahme ließ" : "\(sorgen.count) Aufnahmen ließen") sich nicht laden, nächster Versuch in einer Stunde.", fehler: true)
            } else {
                setze(e.id, "Alles in der iCloud. Läuft von selbst bis \(bis).")
            }
        } catch where Geduld.voruebergehend(error) {
            setze(e.id, "Die iCloud ist gerade beschäftigt oder nicht erreichbar. Es geht in zwei Minuten von selbst weiter.")
            spaeterNochmal()
        } catch {
            setze(e.id, Fehlertext.von(error), fehler: true)
        }
    }

    /// `misslungen`: Die Aufnahme ließ sich nicht aus der Mediathek laden. Fehler der iCloud brechen den Lauf ab.
    private enum Ladung { case geladen, schonDa, misslungen(String) }

    private func lade(_ a: Aufnahme, _ ortlich: String?, _ wolke: any Wolke) async throws -> Ladung {
        // Vielleicht war das andere Gerät inzwischen schneller.
        if try await wolke.gibtEs(Namen.foto(a.id)) { return .schonDa }
        guard let ortlich else { return .misslungen(Mediathek.Packfehler.nichtHier.localizedDescription) }
        let ordner = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let paket: Mediathek.Paket
        do { paket = try await Mediathek.packe(ortlich, in: ordner) } catch { return .misslungen(error.localizedDescription) }
        try await wolke.speichere(Namen.foto(a.id), daten: Data(), bild: paket.bild, film: paket.film)
        return .geladen
    }

    // MARK: Eigener Rückblick

    /// Liest nur die Mediathek; geht auch ohne Internet und ohne iCloud.
    private func versorgeEigen() async {
        ladeEigen()
        guard let e = eigen, !e.fehler, let album = albumHier(e) else { return }
        await Task.detached { await Eigen.fuelleWidget(album: album) }.value
    }

    func finde(_ id: String) -> Empfaenger? { id == Eigen.id ? eigen : empfaenger.first { $0.id == id } }

    func ladeEigen() {
        defer { merkeFuerWidget() }
        guard let p = Eigen.person else { eigen = nil; return }
        var e = Empfaenger(id: Eigen.id, quelle: Mediathekquelle(album: ""), person: p)
        if !Mediathek.erlaubt {
            (e.zustand, e.fehler) = ("Kein voller Zugriff auf die Fotos.", true)
        } else if let album = albumHier(e) {
            e = Empfaenger(id: Eigen.id, quelle: Mediathekquelle(album: album), person: p)
            e.zustand = "Kommt direkt aus deinen Fotos. Es wird nichts hochgeladen."
        } else {
            (e.zustand, e.fehler, e.albumFehlt) = ("Das Album „\(p.albumTitel)“ gibt es auf diesem Gerät nicht.", true, true)
        }
        eigen = e
    }

    func waehleEigen(_ album: Album) {
        Eigen.person = beschreibe(Eigen.name, album, id: Eigen.id)
        ladeEigen()
        Task { await versorgeEigen() }
    }

    func entferneEigen() {
        Eigen.person = nil
        Ablage("Vorschau-" + Eigen.id).leere()
        ladeEigen()
    }

    /// Verteilte Aufnahme → Foto in der Mediathek dieses Geräts.
    func ortlicheKennung(_ id: String, _ e: Empfaenger) async -> String? {
        if e.istEigen { return Eigen.ortlich(id) }
        guard let albumID = albumHier(e) else { return nil }
        return await Task.detached {
            guard let a = Mediathek.album(albumID) else { return nil }
            return Mediathek.festeKennungen(Mediathek.aufnahmen(in: a).map(\.id)).first { $0.value == id }?.key
        }.value
    }

    // MARK: Album

    /// Die örtliche Wahl gilt nur, solange niemand auf einem anderen Gerät das Album gewechselt hat.
    func albumHier(_ e: Empfaenger) -> String? {
        let marke = e.person.album + "|" + e.person.albumTitel
        if let w = Einstellungen.ablage.stringArray(forKey: "album-" + e.id), w.count == 2, w[0] == marke, Mediathek.album(w[1]) != nil { return w[1] }
        return Mediathek.sucheAlbum(kennung: e.person.album, titel: e.person.albumTitel)
    }

    private func beschreibe(_ name: String, _ album: Album, id: String) -> Person {
        let p = Person(name: name, album: Mediathek.wolkenkennung(album: album.id), albumTitel: album.titel)
        Einstellungen.ablage.set([p.album + "|" + p.albumTitel, album.id], forKey: "album-" + id)
        return p
    }

    func legeAn(name: String, album: Album) async -> Bool {
        do {
            let zone = CKRecordZone(zoneName: CKWolke.vorsilbe + UUID().uuidString)
            _ = try await CKWolke.container.privateCloudDatabase.save(zone)
            let p = beschreibe(name, album, id: zone.zoneID.zoneName)
            try await CKWolke(zone: zone.zoneID, geteilt: false)
                .speichere(Namen.person, daten: try JSONEncoder().encode(p), bild: nil, film: nil)
            Task { await laufe() }
            return true
        } catch { meldung = Fehlertext.von(error); return false }
    }

    func aendere(_ e: Empfaenger, name: String, album: Album?) async -> Bool {
        do {
            var p = e.person
            if let album { p = beschreibe(name, album, id: e.id) }
            p.name = name
            try await e.wolke?.speichere(Namen.person, daten: try JSONEncoder().encode(p), bild: nil, film: nil)
            Task { await laufe() }
            return true
        } catch { meldung = Fehlertext.von(error); return false }
    }

    /// Löscht den Bereich samt Freigabe. Die Fotos in der Mediathek bleiben unberührt.
    func entferne(_ e: Empfaenger) async {
        guard let w = e.quelle as? CKWolke else { return }
        do {
            _ = try await w.datenbank.deleteRecordZone(withID: w.zone)
            empfaenger.removeAll { $0.id == e.id }
            merkeFuerWidget()
        } catch { meldung = Fehlertext.von(error) }
    }

    func nimmHeraus(_ s: Sorge, aus e: Empfaenger) async {
        guard let ortlich = s.ortlich, let id = albumHier(e), let album = Mediathek.album(id), album.canPerform(.removeContent) else {
            meldung = "Aus diesem Album lässt sich auf diesem Gerät nichts herausnehmen."
            return
        }
        do {
            try await Mediathek.nimmHeraus(ortlich, aus: album)
            if let k = empfaenger.firstIndex(where: { $0.id == e.id }) { empfaenger[k].sorgen.removeAll { $0.id == s.id } }
            await laufe()
        } catch { meldung = Fehlertext.von(error) }
    }

    func fuegeHinzu(_ ids: [String], zu e: Empfaenger) async {
        guard let id = albumHier(e), let album = Mediathek.album(id), album.canPerform(.addContent) else {
            meldung = "Zu diesem Album lassen sich auf diesem Gerät keine Fotos hinzufügen."
            return
        }
        do {
            try await Mediathek.fuegeHinzu(ids, zu: album)
            let wer = e.istEigen ? "Du siehst" : "\(e.person.name) sieht"
            meldung = ids.count == 1
                ? "Ein Foto ist jetzt im Album „\(album.localizedTitle ?? "")“. \(wer) es an seinem Jahrestag."
                : "\(ids.count) Fotos sind jetzt im Album „\(album.localizedTitle ?? "")“. \(wer) jedes an seinem Jahrestag."
            await laufe()
        } catch { meldung = Fehlertext.von(error) }
    }
}
