import Foundation
import Network
import Photos
import UIKit

/// Was die Oberfläche über den Stand der Sicherung weiß.
@MainActor
final class Anzeige: ObservableObject {
    static let geteilt = Anzeige()

    struct Unterwegs: Identifiable, Equatable {
        var id: String
        var name: String
        var anteil: Double
    }
    struct Fehlschlag: Identifiable, Equatable {
        var id: String
        var text: String
    }

    @Published var gesamt = 0
    @Published var offen = 0
    @Published var laeuft = false
    @Published var unterwegs: [Unterwegs] = []
    @Published var wartend = 0
    @Published var taetigkeit: String?
    @Published var meldung: String?
    @Published var fehler: [Fehlschlag] = []
    @Published var letzte: Date?
    var gesichert: Int { max(0, gesamt - offen) }
}

/// Bringt die Bilder auf die DiskStation.
///
/// Ablauf: Offene Bilder suchen → Ordner auf der DiskStation ansehen →
/// fehlende Dateien vorbereiten → der Übertragungssitzung des Systems
/// übergeben (`Bote`). Vorbereitet wird immer nur ein Vorrat; er wird
/// nachgefüllt, solange die App läuft oder iOS sie weckt.
actor Sicherung {
    static let geteilt = Sicherung()

    private struct Abbruch: Error { let text: String }

    private static let vorratDateien = 60
    private static let vorratBytes: Int64 = 2_000_000_000
    private static let reserve: Int64 = 500_000_000

    private let buch = Buch.geteilt
    private let bote = Bote.geteilt
    private let station = DiskStation.geteilt
    private let netz = NWPathMonitor()
    private var weg: NWPath?

    private var lauf: Task<Void, Never>?
    private var ordnerinhalt: [String: [String: Int64]] = [:]
    private var zustellung: (@Sendable () -> Void)?
    private var bereit = false
    /// Noch ein Lauf im Anschluss; der Wert sagt, ob von Hand verlangt.
    private var nochmal: Bool?
    private var letzterVersuch = Date.distantPast
    private var hindernis: String?
    private var taetigkeit: String?
    /// Je Lauf nur einmal neu vergleichen, sonst drehte es sich im Kreis.
    private var neuVerglichen = Set<String>()

    /// Vom Nutzer angehalten; gilt, bis er fortsetzt.
    static var angehalten: Bool {
        get { UserDefaults.standard.bool(forKey: "angehalten") }
        set { UserDefaults.standard.set(newValue, forKey: "angehalten") }
    }

    // MARK: Start

    /// Einmal beim Start der App — auch wenn iOS sie nur im Hintergrund weckt.
    func einrichten() {
        guard !bereit else { return }
        bereit = true
        _ = bote.sitzung
        Task { for await ereignis in bote.ereignisse { await verarbeiten(ereignis) } }
        netz.pathUpdateHandler = { pfad in Task { await self.netzGeaendert(pfad) } }
        netz.start(queue: .global(qos: .utility))
        Task { await anzeigeSchleife() }
    }

    private func netzGeaendert(_ pfad: NWPath) async {
        let vorher = weg
        weg = pfad
        guard pfad.status == .satisfied, let vorher, vorher != pfad else { return }
        // Zu Hause gilt eine andere Adresse als unterwegs: neu ansetzen, statt
        // auf Übertragungen zu warten, die ins Leere gehen.
        await neuAnsetzen(verwerfen: false)
    }

    /// Stößt einen Lauf an, falls keiner läuft. `vonHand`: hebt „angehalten“ auf.
    @discardableResult
    func starten(vonHand: Bool = false) -> Task<Void, Never>? {
        if vonHand { Self.angehalten = false }
        guard !Self.angehalten else { return nil }
        if let lauf {
            // Er kennt noch nicht, was gerade dazukam — danach noch einer.
            nochmal = nochmal ?? false || vonHand
            return lauf
        }
        letzterVersuch = Date()
        let neu = Task {
            await self.durchlauf(alles: vonHand)
            self.laufZuEnde()
        }
        lauf = neu
        return neu
    }
    private func laufZuEnde() {
        lauf = nil
        if let vonHand = nochmal, hindernis == nil {
            nochmal = nil
            starten(vonHand: vonHand)
        }
        nochmal = nil
    }

    func anhalten() async {
        Self.angehalten = true
        nochmal = nil
        lauf?.cancel()
        for aufgabe in await bote.sitzung.allTasks { aufgabe.cancel() }
        hindernis = nil
        await melden()
    }

    /// Nach geänderten Einstellungen: laufenden Durchgang beenden und mit den
    /// neuen Werten beginnen. `verwerfen`: auch Vorbereitetes nicht mehr senden.
    func neuAnsetzen(verwerfen: Bool) async {
        let alterLauf = lauf
        alterLauf?.cancel()
        await alterLauf?.value
        if verwerfen {
            buch.auftraege().forEach(buch.streichen)
            for aufgabe in await bote.sitzung.allTasks { aufgabe.cancel() }
        }
        hindernis = nil
        // Von Hand Ausgewähltes geht auch ohne Automatik weiter.
        starten()
        await zaehlen()
    }

    /// Vergisst die Merkliste und vergleicht alles neu mit der DiskStation.
    func neuAbgleichen() async {
        UserDefaults.standard.removeObject(forKey: Self.bestandOrdner)
        buch.leeren()
        await neuAnsetzen(verwerfen: true)
    }

    /// Wartet, bis alles vorbereitet und übergeben ist, höchstens so lange.
    func bisUebergeben(hoechstens sekunden: Int) async {
        for _ in 0..<(sekunden * 2) where lauf != nil { try? await Task.sleep(for: .milliseconds(500)) }
    }

    /// Für Läufe im Hintergrund: wartet, bis auch alles übertragen ist.
    func bisAllesDaIst(_ zwischendurch: @Sendable (Int, Int) -> Void) async {
        while !Task.isCancelled, lauf != nil || (hindernis == nil && !Self.angehalten && !buch.auftraege().isEmpty) {
            let (gesamt, offen) = await MainActor.run { (Anzeige.geteilt.gesamt, Anzeige.geteilt.offen) }
            zwischendurch(gesamt - offen, gesamt)
            try? await Task.sleep(for: .seconds(2))
        }
    }

    // MARK: Der Lauf

    private func durchlauf(alles: Bool) async {
        let werte = Einstellungen.laden()
        guard werte.eingerichtet, Bestand.darfLesen else { return }
        hindernis = nil
        ordnerinhalt = [:]
        neuVerglichen = []
        do {
            try await aufNetzWarten(werte)
            _ = try await station.adressePruefen()
            try await auftraegeAbgleichen(werte)

            let wuensche = buch.wuensche()
            var bilder = Bestand.bilder(kennungen: wuensche)
            // Was es in der Mediathek nicht mehr gibt, nicht ewig mitschleppen.
            let vorhanden = Set(bilder.map(\.localIdentifier))
            for fort in wuensche where !vorhanden.contains(fort) { buch.wunschErfuellt(fort) }
            if werte.automatisch || alles {
                bilder += offene(werte).filter { !vorhanden.contains($0.localIdentifier) }
            }
            await zaehlen()
            guard !bilder.isEmpty else { return }
            try await bestandEinlesen(werte)
            for bild in bilder {
                try await aufPlatzWarten()
                try await vorbereiten(bild, werte)
            }
        } catch is CancellationError {
        } catch let abbruch as Abbruch {
            hindernis = abbruch.text
        } catch {
            // Ein abgebrochener Lauf ist kein Hindernis, sondern Absicht.
            if !Task.isCancelled { hindernis = fehlertext(error) }
        }
        await zaehlen()
    }

    private func offene(_ werte: Einstellungen) -> [PHAsset] {
        let staende = buch.staende()
        return Bestand.bilder(werte).filter { bild in
            guard let stand = staende[bild.localIdentifier], stand.fertig else { return true }
            // Seit der Sicherung bearbeitet? Dann noch einmal ansehen.
            return (bild.modificationDate?.timeIntervalSince1970 ?? 0) > stand.geaendert + 0.5
        }
    }

    private func aufNetzWarten(_ werte: Einstellungen) async throws {
        // Der erste Befund kommt kurz nach dem Start.
        for _ in 0..<20 where weg == nil { try await Task.sleep(for: .milliseconds(100)) }
        guard let weg, weg.status == .satisfied else { throw Abbruch(text: "Keine Verbindung. Es geht von selbst weiter, sobald es wieder ein Netz gibt.") }
        if werte.nurWLAN, weg.usesInterfaceType(.cellular) { throw Abbruch(text: "Wartet auf WLAN.") }
    }

    /// Hält den Vorrat klein: jede vorbereitete Datei belegt Platz auf dem Gerät.
    private func aufPlatzWarten() async throws {
        while true {
            try Task.checkCancellation()
            if let hindernis { throw Abbruch(text: hindernis) }
            let wartend = buch.auftraege()
            if wartend.count < Self.vorratDateien, wartend.reduce(0, { $0 + $1.groesse }) < Self.vorratBytes { return }
            vorratVoll()
            try await Task.sleep(for: .seconds(1))
        }
    }

    // MARK: Ein Bild

    private func vorbereiten(_ bild: PHAsset, _ werte: Einstellungen) async throws {
        let kennung = bild.localIdentifier
        guard !buch.auftraege().contains(where: { $0.bild == kennung }) else { return }
        do {
            try await zerlegen(bild, werte)
        } catch let fehler where fehler is CancellationError || fehler is Abbruch
            || fehler is Verbindungsfehler || fehler is URLError || (fehler as? DSMFehler)?.anmeldung == true {
            // Betrifft nicht dieses Bild, sondern den ganzen Lauf.
            throw fehler
        } catch {
            if let f = error as? DSMFehler, f.platteVoll || f.code == 105 || f.code == 407 { throw error }
            buch.fehler(kennung, fehlertext(error))
        }
    }

    private func zerlegen(_ bild: PHAsset, _ werte: Einstellungen) async throws {
        let kennung = bild.localIdentifier
        let geaendert = bild.modificationDate?.timeIntervalSince1970 ?? 0
        let (wunschname, teile) = Bestand.teile(bild, werte)
        guard !teile.isEmpty else { throw Bildfehler.keineDateien }

        var groessen: [Int64] = []
        for teil in teile { groessen.append(try await Bestand.groesse(teil.ressource)) }

        let erledigt = buch.erledigt(kennung)
        // Eine bearbeitete Fassung kann sich noch einmal ändern, das Original
        // nie. Nur in diesem Fall wird auf der DiskStation überschrieben.
        let geaenderte = teile.indices.filter { i in
            guard teile[i].bearbeitet, let alt = erledigt[teile[i].kennung] else { return false }
            return alt != groessen[i]
        }
        var fehlend = teile.indices.filter { erledigt[teile[$0].kennung] == nil }
        var stand = buch.stand(kennung) ?? Buch.Stand(geaendert: 0, fertig: false, basis: "", ordner: "", fehler: nil)
        stand.geaendert = geaendert
        stand.fehler = nil

        // Ein begonnenes Bild behält Namen und Ordner, sonst fänden Standbild
        // und Video nicht zusammen.
        let neu = erledigt.isEmpty || stand.basis.isEmpty
        if neu {
            stand.ordner = Ziel.ordner(stamm: werte.ziel, struktur: werte.struktur, datum: bild.creationDate)
            stand.basis = wunschname
        }

        // Liegt es schon irgendwo auf der DiskStation, egal von welcher App?
        var gefunden = false
        for i in fehlend {
            guard let datei = try await schonDa(teile[i], stamm: wunschname, groesse: groessen[i], bild: bild) else { continue }
            buch.erledigen(kennung, teil: teile[i].kennung, groesse: groessen[i])
            fehlend.removeAll { $0 == i }
            if neu, !gefunden, !teile[i].bearbeitet {
                // Fehlt nur das Video zum Standbild, gehört es daneben.
                (stand.ordner, stand.basis, gefunden) = (datei.ordner, datei.stamm, true)
            }
        }
        if !fehlend.isEmpty {
            let vorhanden = try await inhalt(stand.ordner)
            let wahl = Ziel.waehlen(basis: stand.basis, teile: fehlend.map { .init(anhang: teile[$0].anhang, groesse: groessen[$0]) }, vorhanden: vorhanden)
            stand.basis = wahl.basis
            let schon = zip(fehlend, wahl.da).filter { $0.1 }.map { $0.0 }
            for i in schon { buch.erledigen(kennung, teil: teile[i].kennung, groesse: groessen[i]) }
            fehlend.removeAll(where: schon.contains)
        }
        let zuSenden = fehlend + geaenderte
        stand.fertig = zuSenden.isEmpty
        buch.setzen(kennung, stand)
        if zuSenden.isEmpty { buch.wunschErfuellt(kennung) }

        var fertigGemacht: [Auftrag] = []
        do {
            for i in zuSenden {
                try Task.checkCancellation()
                let auftrag = try await verpacken(teile[i], groesse: groessen[i], bild: bild, stand: stand, ersetzen: geaenderte.contains(i))
                fertigGemacht.append(auftrag)
            }
        } catch {
            // Ein Live Photo kommt ganz oder gar nicht.
            fertigGemacht.forEach(buch.streichen)
            throw error
        }
        // Erst ALLE eintragen, dann senden — sonst gälte das Bild als fertig,
        // sobald die erste Datei durch ist.
        fertigGemacht.forEach(buch.schreiben)
        for auftrag in fertigGemacht {
            ordnerinhalt[stand.ordner]?[auftrag.name.lowercased()] = auftrag.groesse
            try await senden(auftrag)
        }
    }

    private enum Bildfehler: LocalizedError {
        case keineDateien
        var errorDescription: String? { "Zu diesem Bild gibt die Mediathek keine Datei heraus." }
    }

    private func verpacken(_ teil: Bestand.Teil, groesse: Int64, bild: PHAsset, stand: Buch.Stand, ersetzen: Bool) async throws -> Auftrag {
        let frei = (try? buch.ausgang.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? .max
        guard frei > groesse + Self.reserve else {
            throw Abbruch(text: "Auf diesem Gerät ist zu wenig Platz frei, um die nächste Datei vorzubereiten.")
        }
        var auftrag = Auftrag(id: UUID().uuidString, bild: bild.localIdentifier, teil: teil.kennung, ordner: stand.ordner,
                              name: stand.basis + teil.anhang, groesse: groesse,
                              geaendert: bild.modificationDate?.timeIntervalSince1970 ?? 0, versuche: 0)
        var felder = [("path", auftrag.ordner), ("create_parents", "true")]
        // Ohne diese Angabe lehnt die DiskStation bei gleichem Namen ab, statt
        // zu überschreiben. Überschrieben wird nur die eigene ältere Bearbeitung.
        if ersetzen { felder.append(("overwrite", "true")) }
        if let datum = bild.creationDate { felder.append(("mtime", "\(Int64(datum.timeIntervalSince1970 * 1000))")) }
        auftrag.groesse = try await Bestand.vorbereiten(
            teil.ressource, kopf: Formular.kopf(grenze: auftrag.id, felder: felder, dateiname: auftrag.name),
            fuss: Formular.fuss(grenze: auftrag.id), nach: buch.datei(auftrag.id))
        return auftrag
    }

    // MARK: Was schon da ist

    private func schonDa(_ teil: Bestand.Teil, stamm: String, groesse: Int64, bild: PHAsset) async throws -> Abgleich.Datei? {
        guard let art = Abgleich.art(endung: teil.endung) else { return nil }
        let name = teil.bearbeitet ? stamm + "_bearbeitet" : stamm
        switch Abgleich.urteil(stamm: name, art: art, groesse: groesse, aufnahme: bild.creationDate?.timeIntervalSince1970,
                               gefunden: buch.bestandSuchen(groesse: groesse, stamm: name)) {
        case .da(let datei): return datei
        case .neu: return nil
        case .zweifel(let dateien):
            let eigene = try await Bestand.md5(teil.ressource)
            for datei in dateien {
                do { if try await station.md5(datei.pfad) == eigene { return datei } } catch let f as DSMFehler where !f.anmeldung {
                    // Datei inzwischen weg oder nicht lesbar: zählt nicht.
                }
            }
            return nil
        }
    }

    /// Liest ein, was auf der DiskStation liegt. Bewusst VOR der ersten
    /// Übertragung und bei Fehlern mit Abbruch: Lieber nichts senden als
    /// alles doppelt.
    private func bestandEinlesen(_ werte: Einstellungen) async throws {
        var wurzeln = Set(werte.vergleichsordner)
        wurzeln.insert(werte.ziel)
        // Unterordner eines schon genannten Ordners nicht zweimal lesen.
        let ordner = wurzeln.filter { o in !wurzeln.contains { $0 != o && o.hasPrefix($0 + "/") } }.sorted()
        let vorrat = UserDefaults.standard
        if vorrat.stringArray(forKey: Self.bestandOrdner) == ordner {
            let alter = Date().timeIntervalSince1970 - vorrat.double(forKey: Self.bestandZeit)
            // Im Hintergrund ist die Zeit knapp; da genügt das vorhandene
            // Verzeichnis. Eigene Übertragungen stehen ohnehin im Buch.
            let imHintergrund = await MainActor.run { UIApplication.shared.applicationState == .background }
            if alter < 24 * 3600 || (imHintergrund && alter < 30 * 24 * 3600) { return }
        }

        taetigkeit = "Sehe nach, was schon auf der DiskStation liegt …"
        defer { taetigkeit = nil }
        buch.bestandBeginnen()
        var offen = ordner
        var anzahl = 0
        while !offen.isEmpty {
            try Task.checkCancellation()
            let stapel = Array(offen.suffix(4))
            offen.removeLast(stapel.count)
            let listen = try await withThrowingTaskGroup(of: [Eintrag].self) { gruppe in
                for pfad in stapel {
                    gruppe.addTask { [station] in
                        do { return try await station.inhalt(pfad) } catch let f as DSMFehler where !f.anmeldung && f.code != 402 {
                            if f.code == 408, pfad == werte.ziel { return [] }
                            // Ein einzelner gesperrter Unterordner hält nichts auf,
                            // ein ausdrücklich gewählter Ordner schon.
                            if ordner.contains(pfad) { throw Abbruch(text: "Der Ordner \(pfad) lässt sich nicht lesen: \(f.text)") }
                            return []
                        }
                    }
                }
                return try await gruppe.reduce(into: []) { $0 += $1 }
            }
            let dateien = listen.compactMap { e -> Abgleich.Datei? in
                guard !e.ordner, let art = Abgleich.art(endung: e.endung) else { return nil }
                return Abgleich.Datei(pfad: e.pfad, art: art, groesse: e.groesse, zeit: e.geaendert?.timeIntervalSince1970 ?? 0)
            }
            buch.bestandDazu(dateien)
            offen += listen.filter(\.ordner).map(\.pfad)
            anzahl += dateien.count
            taetigkeit = "Sehe nach, was schon auf der DiskStation liegt … \(anzahl) Bilder und Videos"
        }
        buch.bestandUebernehmen()
        vorrat.set(ordner, forKey: Self.bestandOrdner)
        vorrat.set(Date().timeIntervalSince1970, forKey: Self.bestandZeit)
    }

    private static let bestandOrdner = "bestandOrdner"
    private static let bestandZeit = "bestandZeit"

    /// Was schon im Ordner liegt (Name kleingeschrieben → Größe).
    private func inhalt(_ ordner: String) async throws -> [String: Int64] {
        if let bekannt = ordnerinhalt[ordner] { return bekannt }
        var liste: [String: Int64] = [:]
        do {
            for eintrag in try await station.inhalt(ordner) { liste[eintrag.name.lowercased()] = eintrag.groesse }
        } catch let f as DSMFehler where f.code == 408 {
            // Vorher anlegen: Mehrere Übertragungen zugleich kämen sich beim
            // Anlegen desselben Ordners in die Quere.
            try await station.ordnerAnlegen(ordner)
        }
        // Was gerade unterwegs ist, belegt seinen Namen schon.
        for a in buch.auftraege() where a.ordner == ordner { liste[a.name.lowercased()] = a.groesse }
        ordnerinhalt[ordner] = liste
        return liste
    }

    // MARK: Übertragen

    private func senden(_ auftrag: Auftrag, statt sid: String? = nil) async throws {
        let s = try await station.sitzung(statt: sid)
        var anfrage = URLRequest(url: s.adresse("SYNO.FileStation.Upload", 2, "upload"))
        anfrage.httpMethod = "POST"
        anfrage.setValue("multipart/form-data; boundary=\(auftrag.id)", forHTTPHeaderField: "Content-Type")
        if let marke = s.marke { anfrage.setValue(marke, forHTTPHeaderField: "X-SYNO-TOKEN") }
        anfrage.allowsCellularAccess = !Einstellungen.laden().nurWLAN
        bote.senden(anfrage, datei: buch.datei(auftrag.id), auftrag: auftrag.id)
    }

    /// Bringt Merkliste und Übertragungssitzung zusammen: Was verloren ging,
    /// wird neu gesendet; was an die falsche Adresse geht (zu Hause/unterwegs)
    /// oder nicht mehr zur WLAN-Einstellung passt, ebenfalls.
    private func auftraegeAbgleichen(_ werte: Einstellungen) async throws {
        let s = try await station.sitzung()
        var laufend = Set<String>()
        for aufgabe in await bote.sitzung.allTasks {
            guard let id = aufgabe.taskDescription, buch.auftrag(id) != nil, let anfrage = aufgabe.originalRequest,
                  anfrage.url?.host == s.basis.host, anfrage.url?.port == s.basis.port,
                  anfrage.allowsCellularAccess != werte.nurWLAN else { aufgabe.cancel(); continue }
            laufend.insert(id)
        }
        for var auftrag in buch.auftraege() where !laufend.contains(auftrag.id) {
            guard FileManager.default.fileExists(atPath: buch.datei(auftrag.id).path) else { buch.streichen(auftrag); continue }
            auftrag.versuche = 0
            buch.schreiben(auftrag)
            try await senden(auftrag)
        }
        // Reste, zu denen es keinen Auftrag mehr gibt.
        let gueltig = Set(buch.auftraege().map(\.id))
        for rest in (try? FileManager.default.contentsOfDirectory(atPath: buch.ausgang.path)) ?? [] where !gueltig.contains(rest) {
            try? FileManager.default.removeItem(at: buch.datei(rest))
        }
    }

    private func verarbeiten(_ ereignis: Bote.Ereignis) async {
        switch ereignis {
        case .allesZugestellt:
            // iOS hat die App geweckt. Gleich Nachschub vorbereiten, damit
            // die Kette nicht abreißt — `vorratVoll` gibt die App wieder frei.
            starten()
            if lauf == nil { vorratVoll() } else {
                Task { try? await Task.sleep(for: .seconds(20)); self.vorratVoll() }
                Task { await self.lauf?.value; self.vorratVoll() }
            }
        case .ergebnis(let id, let sid, let status, let daten, let fehler):
            guard var auftrag = buch.auftrag(id) else { return }
            do {
                if let fehler { throw fehler }
                guard status == 200 else { throw Verbindungsfehler.unerwarteteAntwort(status) }
                _ = try Antwort.lesen(daten)
                buch.erledigen(auftrag.bild, teil: auftrag.teil, groesse: auftrag.groesse)
                buch.streichen(auftrag)
                bildAbschliessen(auftrag)
            } catch let f as URLError where f.code == .cancelled {
                // Angehalten oder auf eine andere Adresse umgezogen; der
                // Auftrag bleibt stehen und wird beim nächsten Lauf gesendet.
            } catch let f as DSMFehler where f.schonVorhanden {
                // Angekommen, aber die Antwort ging verloren — oder jemand
                // war schneller. Der nächste Lauf vergleicht den Ordner neu.
                ordnerinhalt[auftrag.ordner] = nil
                buch.streichen(auftrag)
                guard neuVerglichen.insert(auftrag.bild + auftrag.teil).inserted else {
                    buch.fehler(auftrag.bild, f.text)
                    return
                }
                if let bild = Bestand.bilder(kennungen: [auftrag.bild]).first {
                    do { try await vorbereiten(bild, Einstellungen.laden()) } catch { hindernis = fehlertext(error) }
                }
            } catch let f as DSMFehler where f.platteVoll {
                hindernis = f.text
            } catch {
                auftrag.versuche += 1
                buch.schreiben(auftrag)
                let sitzungWeg = (error as? DSMFehler)?.sitzungWeg ?? false
                if auftrag.versuche <= 3 {
                    do { try await senden(auftrag, statt: sitzungWeg ? sid : nil) } catch { hindernis = fehlertext(error) }
                } else if error is URLError {
                    hindernis = fehlertext(Verbindungsfehler.nichtErreichbar(error.localizedDescription))
                } else {
                    buch.streichen(auftrag)
                    buch.fehler(auftrag.bild, fehlertext(error))
                }
            }
        }
    }

    private func bildAbschliessen(_ auftrag: Auftrag) {
        guard !buch.auftraege().contains(where: { $0.bild == auftrag.bild }), var stand = buch.stand(auftrag.bild), stand.fehler == nil else { return }
        buch.wunschErfuellt(auftrag.bild)
        stand.fertig = true
        stand.geaendert = auftrag.geaendert
        buch.setzen(auftrag.bild, stand)
    }

    // MARK: Hintergrund

    func zustellungMerken(_ fertig: @escaping @Sendable () -> Void) { zustellung = fertig }

    /// Sagt iOS, dass die App wieder schlafen darf.
    private func vorratVoll() {
        zustellung?()
        zustellung = nil
    }

    // MARK: Anzeige

    func zaehlen() async {
        let werte = Einstellungen.laden()
        guard werte.eingerichtet, Bestand.darfLesen else { return }
        let gesamt = Bestand.bilder(werte).count
        let offen = offene(werte).count
        await MainActor.run {
            Anzeige.geteilt.gesamt = gesamt
            Anzeige.geteilt.offen = offen
        }
        await melden()
    }

    private func anzeigeSchleife() async {
        var vorher = 0
        var warAktiv = false
        while true {
            let wartend = buch.auftraege().count
            // Auch EINMAL nach dem Ende melden, sonst bleibt „läuft“ stehen.
            let aktiv = wartend > 0 || lauf != nil
            if aktiv || warAktiv { await melden() }
            warAktiv = aktiv
            // Zählen kostet bei großen Mediatheken spürbar Zeit.
            if wartend == 0, vorher > 0 { await zaehlen() }
            vorher = wartend
            // DiskStation im Ruhezustand oder kurz weg: von selbst wieder versuchen.
            if hindernis != nil, lauf == nil, Date().timeIntervalSince(letzterVersuch) > 180, Einstellungen.laden().automatisch { starten() }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func melden() async {
        let auftraege = buch.auftraege()
        let fortschritt = bote.fortschritt
        let aktiv = auftraege.compactMap { a -> Anzeige.Unterwegs? in
            guard let bytes = fortschritt[a.id] else { return nil }
            return .init(id: a.id, name: a.name, anteil: a.groesse > 0 ? min(1, Double(bytes) / Double(a.groesse)) : 0)
        }
        let fehler = buch.fehlerliste().map { Anzeige.Fehlschlag(id: $0.bild, text: $0.text) }
        let letzte = buch.letzteSicherung()
        let laeuft = !Self.angehalten && hindernis == nil && (lauf != nil || !auftraege.isEmpty)
        let taetigkeit = taetigkeit
        let text = Self.angehalten ? "Angehalten." : hindernis
        await MainActor.run {
            let a = Anzeige.geteilt
            if a.unterwegs != aktiv { a.unterwegs = aktiv }
            if a.wartend != auftraege.count { a.wartend = auftraege.count }
            if a.fehler != fehler { a.fehler = fehler }
            if a.letzte != letzte { a.letzte = letzte }
            if a.laeuft != laeuft { a.laeuft = laeuft }
            if a.taetigkeit != taetigkeit { a.taetigkeit = taetigkeit }
            if a.meldung != text { a.meldung = text }
        }
    }
}
