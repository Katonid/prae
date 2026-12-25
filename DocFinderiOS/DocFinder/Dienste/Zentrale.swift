import Foundation
import Observation
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Ein angemeldetes Microsoft-Konto (ohne Zugangsdaten).
struct Konto: Codable, Identifiable, Hashable { var id: String; var name: String }

/// Was die Oberfläche über den Abgleich einer Quelle wissen will.
enum Abgleichstand: Equatable {
    case aus, keineCloud, laeuft, fehler(String)
    case bereit(Date, geraet: String)
}

/// Verbindet alles: Quellen, Datenbanken, Läufe, Abgleich zwischen Geräten.
@MainActor @Observable
final class Zentrale {
    private(set) var quellen: [Quelle] = []
    private(set) var statistik: [String: Indexstatistik] = [:]
    private(set) var fortschritt: [String: Fortschritt] = [:]
    private(set) var abgleich: [String: Abgleichstand] = [:]
    /// Quellen anderer Geräte: was deren Hauptgerät zuletzt gemeldet hat.
    private(set) var laufstand: [String: Laufstand] = [:]
    /// Quellen anderer Geräte, deren Index hier gerade geladen wird (Bytes).
    private(set) var empfang: [String: Int64] = [:]
    /// Quellen, deren Datenbank beschädigt ist.
    private(set) var beschaedigt: Set<String> = []
    let plan = Laufplan()
    var warteschlange: [String] { plan.wartend }
    var laufend: String? { plan.laufend }
    private(set) var konten: [Konto] = []
    private(set) var cloudBereit: Bool?
    /// Steigt mit jeder Änderung am Index — die Suche fragt dann neu.
    private(set) var indexfassung = 0
    var hinweis: String?
    /// iPhone und iPad: das Original, das gerade im Vollbild gezeigt wird.
    var gezeigt: URL?
    /// Dokument, dessen Original gerade bereitgestellt wird.
    private(set) var oeffnend: String?

    @ObservationIgnored let register: Indexregister
    @ObservationIgnored let lesezeichen = Lesezeichen()
    @ObservationIgnored private var cloud: ICloudOrdner?
    @ObservationIgnored private var beobachter: ICloudBeobachter?
    @ObservationIgnored private var standbeobachter: ICloudBeobachter?
    @ObservationIgnored private var standaufgabe: Task<Void, Never>?
    @ObservationIgnored private var standNochmal = false
    @ObservationIgnored private var gemeldet: [String: Laufstand] = [:]
    @ObservationIgnored private var abgleichaufgabe: Task<Void, Never>?
    @ObservationIgnored private var abgleichNochmal = false
    @ObservationIgnored private var empfangsaufgabe: Task<Void, Never>?
    @ObservationIgnored private var empfangNochmal = false
    @ObservationIgnored private var nachfassen: Task<Void, Never>?
    @ObservationIgnored private var standholer: Task<Void, Never>?
    @ObservationIgnored private var gesendet: [String: Date] = [:]
    @ObservationIgnored private var wachhalter: NSObjectProtocol?
    @ObservationIgnored private var gestartet = false
    @ObservationIgnored private var automatikBereit = false

    private static let ablage = URL.applicationSupportDirectory.appendingPathComponent("DocFinder", isDirectory: true)
    static let arbeitsordner = FileManager.default.temporaryDirectory.appendingPathComponent("docfinder", isDirectory: true)

    /// Kennung dieses Geräts — zufällig, verrät nichts.
    static let geraet: String = {
        if let g = UserDefaults.standard.string(forKey: "geraet") { return g }
        let g = UUID().uuidString
        UserDefaults.standard.set(g, forKey: "geraet")
        return g
    }()
    static var geraetename: String {
        #if os(macOS)
        Host.current().localizedName ?? "Mac"
        #else
        UIDevice.current.name
        #endif
    }

    init() {
        try? FileManager.default.createDirectory(at: Self.ablage, withIntermediateDirectories: true)
        // Der Index gehört nicht ins Backup: Er ist groß, vertraulich und
        // lässt sich jederzeit neu bauen.
        var ordner = Self.ablage
        var werte = URLResourceValues()
        werte.isExcludedFromBackup = true
        try? ordner.setResourceValues(werte)
        register = Indexregister(ordner: Self.ablage.appendingPathComponent("Index", isDirectory: true))
        quellen = Self.laden("quellen") ?? []
        konten = Self.laden("konten") ?? []
        plan.reihenfolge = { [weak self] in self?.quellen.map(\.id) ?? [] }
        plan.arbeit = { [weak self] in await self?.laufen($0) }
        plan.beschaeftigt = { [weak self] in self?.wachhalten($0) }
        // Reste eines abgebrochenen Laufs.
        try? FileManager.default.removeItem(at: Self.arbeitsordner)
        try? FileManager.default.createDirectory(at: Self.arbeitsordner, withIntermediateDirectories: true)
    }

    // MARK: Merken

    static func laden<T: Decodable>(_ name: String) -> T? {
        (try? Data(contentsOf: ablage.appendingPathComponent("\(name).json"))).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
    static func sichern<T: Encodable>(_ name: String, _ wert: T) {
        try? JSONEncoder().encode(wert).write(to: ablage.appendingPathComponent("\(name).json"), options: .atomic)
    }
    private func quellenSichern() { Self.sichern("quellen", quellen) }

    func quelle(_ id: String) -> Quelle? { quellen.first { $0.id == id } }

    private func aendern(_ id: String, _ arbeit: (inout Quelle) -> Void) {
        guard let i = quellen.firstIndex(where: { $0.id == id }) else { return }
        arbeit(&quellen[i])
        quellenSichern()
    }

    /// Die Datenbanken der aktiven Quellen.
    var suchbereite: [Indexdatenbank] {
        quellen.filter { $0.aktiv && register.vorhanden($0.id) }.compactMap { index($0.id) }
    }

    func index(_ id: String) -> Indexdatenbank? {
        guard !beschaedigt.contains(id) else { return nil }
        do { return try register.index(id) }
        catch {
            if (error as? Datenbankfehler)?.beschaedigt == true { beschaedigt.insert(id) } else { hinweis = error.localizedDescription }
            return nil
        }
    }

    // MARK: Start

    func start() async {
        guard !gestartet else { return }
        gestartet = true
        for q in quellen { statistikLaden(q.id) }
        cloud = await ICloudOrdner.finden()
        cloudBereit = cloud != nil
        if cloud != nil {
            beobachter = ICloudBeobachter("manifest.json") { [weak self] in self?.empfangen(); self?.standHolen() }
            standbeobachter = ICloudBeobachter(Indexaustausch.standdatei) { [weak self] in self?.standHolen() }
            abgleichen()
        }
        // Erst wenn der Stand ALLER Quellen bekannt ist, geht es los. Sonst
        // begänne die, deren Datenbank zufällig zuerst antwortet.
        for q in quellen where statistik[q.id] == nil { await statistikHolen(q.id) }
        automatikBereit = true
        Task { [weak self] in
            while let self {
                self.standMelden()
                self.standHolen()
                try? await Task.sleep(for: .seconds(45))
            }
        }
        // Automatik: jede Minute nachsehen, ob etwas fällig ist.
        Task { [weak self] in
            while let self {
                self.faelligeEinreihen()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    /// Die App kommt nach vorn.
    func aktivGeworden() {
        guard gestartet else { return }
        abgleichen()
        standHolen()
        faelligeEinreihen()
    }

    static let intervallSchluessel = "automatikMinuten"
    private func faelligeEinreihen() {
        guard automatikBereit else { return }
        let minuten = UserDefaults.standard.object(forKey: Self.intervallSchluessel) as? Int ?? 60
        guard minuten > 0 else { return }
        for q in quellen where q.aktiv && q.rolle == .hauptgeraet && !beschaedigt.contains(q.id) {
            // Von Hand Angehaltenes läuft erst auf Knopfdruck weiter.
            if fortschritt[q.id]?.phase == .angehalten { continue }
            guard let s = statistik[q.id] else { continue }     // noch nicht gelesen
            // Von einem Neustart unterbrochen? Dann gleich weiter.
            if letzterVersuch[q.id] == nil, s.ausstehend > 0 { indizieren(q.id); continue }
            let zuletzt = letzterVersuch[q.id] ?? Date(timeIntervalSince1970: s.letzterAbgleich)
            if Date().timeIntervalSince(zuletzt) > Double(minuten) * 60 { indizieren(q.id) }
        }
    }
    @ObservationIgnored private var letzterVersuch: [String: Date] = [:]

    func statistikLaden(_ id: String) { Task { await statistikHolen(id) } }

    private func statistikHolen(_ id: String) async {
        guard register.vorhanden(id), let i = index(id) else { statistik[id] = Indexstatistik(); return }
        let s = await Task.detached { try? i.statistik() }.value
        if let s, statistik[id] != s { statistik[id] = s }
    }

    // MARK: Quellen verwalten

    @discardableResult
    func ordnerHinzufuegen(_ url: URL, name: String, abgleich: Bool) throws -> String {
        var q = Quelle(name: name, art: Lesezeichen.art(url), ort: Lesezeichen.ortsname(url))
        q.abgleichErlaubt = abgleich
        do { try lesezeichen.merken(url, fuer: q.id) }
        catch { throw Quellenfehler.abgelehnt("Der Ordner ließ sich nicht freigeben: \(error.localizedDescription)") }
        quellen.append(q)
        quellenSichern()
        indizieren(q.id)
        return q.id
    }

    func onedriveHinzufuegen(_ konto: Konto, name: String, unterordner: String, abgleich: Bool) -> String {
        var q = Quelle(name: name, art: .onedriveKonto, ort: konto.name + (unterordner.isEmpty ? "" : " › " + unterordner))
        q.konto = konto.id
        q.unterordner = unterordner
        q.abgleichErlaubt = abgleich
        quellen.append(q)
        quellenSichern()
        indizieren(q.id)
        return q.id
    }

    /// Ordnet einer Quelle auf diesem Gerät (erneut) ihren Ordner zu.
    func zuordnen(_ id: String, _ url: URL) {
        do { try lesezeichen.merken(url, fuer: id); aendern(id) { _ in } }
        catch { hinweis = "Der Ordner ließ sich nicht freigeben: \(error.localizedDescription)" }
    }

    func umbenennen(_ id: String, _ name: String) { aendern(id) { $0.name = name }; abgleichen() }

    func aktivSetzen(_ id: String, _ an: Bool) {
        aendern(id) { $0.aktiv = an }
        if !an { anhalten(id) }
        indexfassung += 1
    }

    func abgleichSetzen(_ id: String, _ an: Bool) {
        guard let q = quelle(id), q.rolle == .hauptgeraet else { return }
        aendern(id) { $0.abgleichErlaubt = an }
        gemeldet[id] = nil; gesendet[id] = nil
        if !an { rueckzugVormerken(q) }
        abgleichen()
    }

    func entfernen(_ id: String) {
        guard let q = quelle(id) else { return }
        anhalten(id)
        if q.rolle == .uebernommen {
            var weg: Set<String> = Self.laden("ausgeblendet") ?? []
            weg.insert(id)
            Self.sichern("ausgeblendet", weg)
        } else if q.abgleichErlaubt { rueckzugVormerken(q) }
        oertlichLoeschen(id)
        if let k = q.konto, !quellen.contains(where: { $0.konto == k }) { abmelden(k) }
        abgleichen()
    }

    private func oertlichLoeschen(_ id: String) {
        register.loeschen(id)
        lesezeichen.vergessen(id)
        quellen.removeAll { $0.id == id }
        quellenSichern()
        statistik[id] = nil; fortschritt[id] = nil; abgleich[id] = nil
        laufstand[id] = nil; gemeldet[id] = nil; gesendet[id] = nil; empfang[id] = nil
        beschaedigt.remove(id)
        indexfassung += 1
    }

    var ausgeblendete: Int { (Self.laden("ausgeblendet") as Set<String>?)?.count ?? 0 }
    func ausgeblendeteZeigen() { Self.sichern("ausgeblendet", Set<String>()); abgleichen() }

    /// Löscht die Datenbank und baut sie neu auf.
    func neuAufbauen(_ id: String) {
        guard let q = quelle(id) else { return }
        anhalten(id)
        Task {
            await plan.auslaufen(id)
            register.loeschen(id)
            beschaedigt.remove(id)
            statistik[id] = Indexstatistik()
            indexfassung += 1
            if q.rolle == .hauptgeraet { indizieren(id) } else { abgleichen() }
        }
    }

    func allesNeuLesen(_ id: String) {
        guard let i = index(id) else { return }
        try? i.allesNeuLesen()
        indizieren(id)
    }

    func nochmalVersuchen(_ id: String, _ dokumente: [Dokument]) {
        guard let i = index(id) else { return }
        try? i.nochmalVersuchen(dokumente.map(\.id))
        indizieren(id)
    }

    // MARK: Indizierung

    func anbieter(_ q: Quelle) throws -> any Quellenanbieter {
        if q.art == .onedriveKonto {
            guard let k = q.konto else { throw Quellenfehler.anmeldungNoetig }
            return GraphQuelle(netz: Netzwerk(), tokens: Kontotoken.fuer(k), unterordner: q.unterordner)
        }
        return Ordnerquelle(wurzel: try lesezeichen.url(q.id),
                            auslagern: UserDefaults.standard.object(forKey: "auslagern") as? Bool ?? true)
    }

    private func bereitZumLesen(_ id: String) -> Bool {
        guard let q = quelle(id) else { return false }
        return q.aktiv && q.rolle == .hauptgeraet
    }

    func indizieren(_ id: String) {
        guard bereitZumLesen(id), plan.einreihen(id) else { return }
        letzterVersuch[id] = Date()
    }

    /// Diese Quelle zuerst: an die Spitze der Liste, Laufendes unterbrechen.
    /// Der Fortschritt der unterbrochenen Quelle bleibt; sie kommt danach.
    func vorziehen(_ id: String) {
        guard bereitZumLesen(id), let i = quellen.firstIndex(where: { $0.id == id }) else { return }
        quellen.insert(quellen.remove(at: i), at: 0)
        quellenSichern()
        letzterVersuch[id] = Date()
        plan.vorziehen(id)
    }

    /// Die Liste der Quellen IST die Reihenfolge beim Einlesen.
    func verschieben(_ von: IndexSet, nach: Int) {
        quellen.move(fromOffsets: von, toOffset: nach)
        quellenSichern()
    }

    func alleIndizieren() { for q in quellen { indizieren(q.id) }; abgleichen() }
    func anhalten(_ id: String) { plan.anhalten(id) }
    func allesAnhalten() { plan.allesAnhalten() }

    private func laufen(_ id: String) async {
        guard let q = quelle(id), let index = index(id) else { return }
        fortschritt[id] = nil
        let quellenanbieter: any Quellenanbieter
        do { quellenanbieter = try anbieter(q) }
        catch {
            fortschritt[id] = Fortschritt(phase: .fehler, meldung: error.localizedDescription)
            return
        }
        let drossel = Drossel()
        let gleichzeitig = Self.gleichzeitig
        let beginn = Date()
        var zuletztAbgeglichen = beginn
        // Eigene Aufgabe abseits des Hauptfadens; Abbrechen reicht durch.
        let arbeit = Task.detached(priority: .utility) {
            await Indexierer.lauf(index, quellenanbieter, gleichzeitig: gleichzeitig) { f in
                guard drossel.durch(f) else { return }
                Task { @MainActor [weak self] in
                    guard let self, self.laufend == id else { return }
                    self.fortschritt[id] = f
                }
            }
        }
        // Bei tagelangen Erstläufen sollen iPhone und iPad nicht bis zum
        // Schluss warten: alle 20 Minuten ein Zwischenstand.
        let takt = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard let self, !Task.isCancelled else { return }
                self.statistikLaden(id)
                if Date().timeIntervalSince(zuletztAbgeglichen) > 1200 { zuletztAbgeglichen = Date(); self.abgleichen() }
            }
        }
        let ende = await withTaskCancellationHandler { await arbeit.value } onCancel: { arbeit.cancel() }
        takt.cancel()
        fortschritt[id] = ende
        await statistikHolen(id)
        indexfassung += 1
        abgleichen()
        standMelden()
    }

    static var gleichzeitig: Int {
        #if os(macOS)
        max(2, min(6, ProcessInfo.processInfo.activeProcessorCount / 2))
        #else
        2
        #endif
    }

    private func wachhalten(_ an: Bool) {
        #if os(macOS)
        if an {
            let wach = UserDefaults.standard.object(forKey: "wachhalten") as? Bool ?? true
            wachhalter = ProcessInfo.processInfo.beginActivity(
                options: wach ? .userInitiated : .userInitiatedAllowingIdleSystemSleep, reason: "Dokumente werden indiziert")
        } else if let w = wachhalter { ProcessInfo.processInfo.endActivity(w); wachhalter = nil }
        #else
        UIApplication.shared.isIdleTimerDisabled = an
        #endif
    }

    // MARK: Abgleich zwischen den Geräten

    private func rueckzugVormerken(_ q: Quelle) {
        // Gemerkt statt nur versucht: Ohne Netz oder iCloud bliebe die Kopie
        // sonst liegen, obwohl die Freigabe zurückgezogen ist.
        var offen: [Quelle] = Self.laden("rueckzuege") ?? []
        offen.removeAll { $0.id == q.id }
        offen.append(q)
        Self.sichern("rueckzuege", offen)
    }

    /// Senden und Empfangen laufen getrennt: Ein großer Index in der einen
    /// Richtung darf die andere nicht aufhalten.
    func abgleichen() { senden(); empfangen() }

    private var austausch: Indexaustausch? {
        cloud.map { Indexaustausch(ordner: $0, geraet: Self.geraet, geraetename: Self.geraetename, ablage: Self.arbeitsordner) }
    }

    /// NIE vom iCloud-Beobachter aus rufen: Der meldet auch die eigenen
    /// Ablagen. Während eines Laufs gibt es immer Neues zu senden, also
    /// löste jedes Paket sofort das nächste aus.
    private func senden() {
        guard let austausch else { return }
        guard abgleichaufgabe == nil else { abgleichNochmal = true; return }
        abgleichaufgabe = Task {
            repeat {
                abgleichNochmal = false
                await senderunde(austausch)
            } while abgleichNochmal
            abgleichaufgabe = nil
        }
    }

    private func empfangen() {
        guard let austausch else { return }
        guard empfangsaufgabe == nil else { empfangNochmal = true; return }
        empfangsaufgabe = Task {
            var offen = false
            repeat {
                empfangNochmal = false
                offen = await empfangsrunde(austausch)
            } while empfangNochmal
            empfangsaufgabe = nil
            // iCloud lädt im Hintergrund weiter, meldet sich danach aber nicht.
            // Höchstens EIN Wiederholversuch steht an, sonst stapelten sie sich.
            nachfassen?.cancel()
            nachfassen = offen ? Task {
                try? await Task.sleep(for: .seconds(60))
                if !Task.isCancelled { empfangen() }
            } : nil
        }
    }

    private func senderunde(_ austausch: Indexaustausch) async {
        // Eine noch laufende Standmeldung legte sonst hinter dem Rückzug wieder etwas ab.
        if (Self.laden("rueckzuege") as [Quelle]?)?.isEmpty == false { await standaufgabe?.value }
        // 1. Zurückgezogene Freigaben
        for q in (Self.laden("rueckzuege") as [Quelle]?) ?? [] {
            // Inzwischen wieder erlaubt? Dann gibt es nichts zurückzuziehen.
            var erledigt = quelle(q.id)?.abgleichErlaubt == true
            if !erledigt { erledigt = await abseits { try await austausch.zurueckziehen(q) } == nil }
            if erledigt {
                var offen: [Quelle] = Self.laden("rueckzuege") ?? []
                offen.removeAll { $0.id == q.id }
                Self.sichern("rueckzuege", offen)
            }
        }
        // 2. Eigene Quellen bereitstellen. Zuerst die noch nie gelesenen
        // ankündigen: Sonst fehlten sie anderswo, bis sie an der Reihe sind.
        let bestand = register
        for q in quellen where q.rolle == .hauptgeraet && q.abgleichErlaubt && !bestand.vorhanden(q.id) && !beschaedigt.contains(q.id) {
            if let fehler = await abseits({ try await austausch.ankuendigen(q, in: bestand) }) {
                abgleich[q.id] = .fehler(fehler.localizedDescription)
            }
        }
        for q in quellen where q.rolle == .hauptgeraet {
            guard q.abgleichErlaubt else { abgleich[q.id] = .aus; continue }
            guard register.vorhanden(q.id), let index = index(q.id) else { continue }
            // Was gerade gelesen wird, geht höchstens alle 15 Minuten hinaus.
            if laufend == q.id, let z = gesendet[q.id], Date().timeIntervalSince(z) < 900 { continue }
            if case .bereit = abgleich[q.id] {} else { abgleich[q.id] = .laeuft }
            let fehler = await abseits { _ = try await austausch.bereitstellen(index, q) }
            if case .fremdesHauptgeraet? = fehler as? Austauschfehler {
                anhalten(q.id)
                aendern(q.id) { $0.rolle = .uebernommen }
            } else if let fehler { abgleich[q.id] = .fehler(fehler.localizedDescription) }
            else { abgleich[q.id] = .bereit(Date(), geraet: Self.geraetename); gesendet[q.id] = Date() }
        }
    }

    /// Übernimmt die Quellen anderer Geräte. `true` = etwas fehlt noch.
    private func empfangsrunde(_ austausch: Indexaustausch) async -> Bool {
        let ausgeblendet: Set<String> = Self.laden("ausgeblendet") ?? []
        let register = register
        var offen = false
        var arbeit: [(id: String, bytes: Int64)] = []
        // 1. Alle bekannt machen — auch die, deren Index noch nicht da ist.
        for id in (try? await austausch.ordner.quellen()) ?? [] where !ausgeblendet.contains(id) && quelle(id)?.rolle != .hauptgeraet {
            let ergebnis = await Task.detached(priority: .utility) { () -> Result<(Indexmanifest, Int64)?, Error> in
                do { return .success(try await austausch.manifest(id).map { ($0, austausch.fehlend($0, register)) }) } catch { return .failure(error) }
            }.value
            switch ergebnis {
            case .success(let (m, bytes)?):
                if m.entfernt { if quelle(id) != nil { oertlichLoeschen(id) }; continue }
                eintragen(m)
                if bytes > 0 { empfang[id] = bytes }
                arbeit.append((id, bytes))
            case .success: break
            case .failure(let f):
                offen = offen || f as? Austauschfehler != .appVeraltet
                if quelle(id) != nil { abgleich[id] = .fehler(f.localizedDescription) }
                else if f as? Austauschfehler == .appVeraltet { hinweis = f.localizedDescription }
            }
        }
        // 2. Die Indexe holen, kleine zuerst.
        for (id, _) in arbeit.sorted(by: { $0.bytes < $1.bytes }) {
            if case .bereit = abgleich[id] {} else { abgleich[id] = .laeuft }
            let ergebnis = await Task.detached(priority: .utility) { () -> Result<(Indexaustausch.Uebernahme, Indexmanifest?), Error> in
                do { return .success(try await austausch.uebernehmen(id, in: register)) } catch { return .failure(error) }
            }.value
            empfang[id] = nil
            // Während des Ladens hier entfernt oder zum Hauptgerät gemacht?
            guard let q = quelle(id) else { register.loeschen(id); continue }
            guard q.rolle == .uebernommen else { continue }
            switch ergebnis {
            case .success((.entfernt, _)): oertlichLoeschen(id)
            case .success((let was, let m?)):
                eintragen(m)
                beschaedigt.remove(id)
                abgleich[id] = .bereit(Date(timeIntervalSince1970: m.erstellt), geraet: m.geraetename)
                statistikLaden(id)
                if was != .aktuell { indexfassung += 1 }
            case .success: break
            case .failure(let f):
                abgleich[id] = .fehler(f.localizedDescription)
                offen = true
            }
        }
        return offen
    }

    /// Nimmt eine Quelle aus dem Manifest ihres Hauptgeräts in die Liste auf.
    private func eintragen(_ m: Indexmanifest) {
        let id = m.quelle.id, alt = quelle(id)
        var q = m.quelle
        q.rolle = .uebernommen
        q.aktiv = alt?.aktiv ?? true
        q.konto = alt?.konto          // Anmeldung gilt nur hier
        guard q != alt else { return }
        if let i = quellen.firstIndex(where: { $0.id == id }) { quellen[i] = q } else { quellen.append(q) }
        quellenSichern()
    }

    // MARK: Stand der Indizierung melden und empfangen

    /// Meldet den Stand der eigenen Quellen. Wie `senden` nie vom Beobachter aus.
    private func standMelden() {
        guard let austausch, standaufgabe == nil else { return }
        standaufgabe = Task {
            for id in quellen.map(\.id) {
                // Jedes Mal frisch nachsehen: Die Freigabe kann inzwischen weg sein.
                guard let q = quelle(id), q.rolle == .hauptgeraet, q.abgleichErlaubt, let s = eigenerStand(q),
                      s.laeuft || gemeldet[id]?.gleicht(s) != true else { continue }
                if await abseits({ try await austausch.melden(s, q) }) == nil { gemeldet[id] = s }
            }
            standaufgabe = nil
        }
    }

    /// Holt, was die Hauptgeräte der übernommenen Quellen melden.
    private func standHolen() {
        guard let austausch else { return }
        guard standholer == nil else { standNochmal = true; return }
        standholer = Task {
            repeat {
                standNochmal = false
                for id in quellen.filter({ $0.rolle == .uebernommen }).map(\.id) {
                    let neu = await Task.detached(priority: .utility) { try? await austausch.laufstand(id) }.value
                    if let neu, quelle(id) != nil, laufstand[id] != neu { laufstand[id] = neu }
                }
            } while standNochmal
            standholer = nil
        }
    }

    private func eigenerStand(_ q: Quelle) -> Laufstand? {
        guard let s = statistik[q.id] else { return nil }
        let f = fortschritt[q.id]
        var stand = Laufstand(phase: .ruht, gefunden: s.gefunden, ausstehend: s.ausstehend, zeit: Date().timeIntervalSince1970)
        if laufend == q.id {
            stand.phase = f?.phase == .lesen ? .lesen : .suchen
            if stand.phase == .suchen { stand.gefunden = max(s.gefunden, f?.gefunden ?? 0) }
        } else if warteschlange.contains(q.id) { stand.phase = .wartet }
        else if f?.phase == .fehler || beschaedigt.contains(q.id) { stand.phase = .fehler }
        else if f?.phase == .angehalten { stand.phase = .angehalten }
        return stand
    }

    /// Führt Dateiarbeit abseits des Hauptfadens aus; nil = gelungen.
    private func abseits(_ arbeit: @escaping @Sendable () async throws -> Void) async -> Error? {
        await Task.detached(priority: .utility) { do { try await arbeit(); return nil } catch { return error } }.value
    }

    func abgleichstand(_ q: Quelle) -> Abgleichstand {
        if q.rolle == .hauptgeraet, !q.abgleichErlaubt { return .aus }
        if cloudBereit == false { return .keineCloud }
        return abgleich[q.id] ?? .laeuft
    }

    /// Dieses Gerät übernimmt das Indizieren einer Quelle.
    func hauptgeraetWerden(_ id: String) async {
        guard let cloud, var q = quelle(id), let index = index(id) else { return }
        if q.art != .onedriveKonto, !lesezeichen.hat(id) { hinweis = "Bitte zuerst den Ordner auf diesem Gerät zuordnen."; return }
        q.rolle = .hauptgeraet
        let neu = q
        let austausch = Indexaustausch(ordner: cloud, geraet: Self.geraet, geraetename: Self.geraetename, ablage: Self.arbeitsordner)
        if let f = await abseits({ try await austausch.hauptgeraetWerden(index, neu) }) { hinweis = f.localizedDescription; return }
        aendern(id) { $0.rolle = .hauptgeraet }
        indizieren(id)
    }

    // MARK: Microsoft-Konten

    func anmeldungAbschliessen(_ rueckruf: URL, pruefwort: String, zustand: String, art: MicrosoftOAuth.Kontoart) async throws -> Konto {
        let netz = Netzwerk()
        let code = try MicrosoftOAuth.code(aus: rueckruf, zustand: zustand)
        let token = try await MicrosoftOAuth.einloesen(code, app: MicrosoftEinstellung.app, pruefwort: pruefwort, art: art, netz: netz)
        let (id, name) = try await GraphQuelle.kontoname(netz, token: token.zugriff)
        try Kontotoken.ablegen(token, id)
        let k = Konto(id: id, name: name)
        konten.removeAll { $0.id == id }
        konten.append(k)
        Self.sichern("konten", konten)
        return k
    }

    func kontoZuordnen(_ quelle: String, _ konto: Konto) { aendern(quelle) { $0.konto = konto.id } }

    func abmelden(_ konto: String) {
        Schluesselbund.loeschen(konto)
        konten.removeAll { $0.id == konto }
        Self.sichern("konten", konten)
    }

    // MARK: Originale

    /// Lässt sich das Original auf diesem Gerät öffnen?
    func originalErreichbar(_ d: Dokument) -> Bool {
        guard let q = quelle(d.quelle) else { return false }
        return q.art == .onedriveKonto ? q.konto != nil && konten.contains { $0.id == q.konto } : lesezeichen.hat(q.id)
    }

    /// Stellt das Original bereit (lädt es bei Bedarf).
    func original(_ d: Dokument) async throws -> URL {
        guard let q = quelle(d.quelle) else { throw Quellenfehler.abgelehnt("Die Quelle gibt es nicht mehr") }
        if q.art != .onedriveKonto {
            let quelle = Ordnerquelle(wurzel: try lesezeichen.url(q.id), auslagern: false, wartezeit: 180)
            return try await quelle.bereitstellen(d).url
        }
        let ordner = Self.arbeitsordner.appendingPathComponent("original-\(d.quelle)-\(d.id)-\(Int(d.geaendert))")
        let ziel = ordner.appendingPathComponent(d.name)
        if FileManager.default.fileExists(atPath: ziel.path) { return ziel }
        let geladen = try await anbieter(q).bereitstellen(d)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: geladen.url, to: ziel)
        return ziel
    }

    /// Öffnet das Original ohne Umweg über die Vorschau: auf dem Mac im
    /// zuständigen Programm, auf iPhone und iPad im Vollbild.
    func oeffnen(_ t: Treffer) {
        let d = t.dokument
        guard originalErreichbar(d) else {
            if let u = URL(string: d.link), !d.link.isEmpty { oeffneLink(u); return }
            hinweis = "Dieses Gerät weiß noch nicht, wo der Ordner dieser Quelle liegt. Wähle ihn einmal unter „Quellen“ mit „Ordner zuordnen …“ aus."
            return
        }
        guard oeffnend == nil else { return }
        oeffnend = t.id
        Task {
            defer { oeffnend = nil }
            do {
                let u = try await original(d)
                #if os(macOS)
                _ = try await NSWorkspace.shared.open(u, configuration: NSWorkspace.OpenConfiguration())
                #else
                // Die Übersicht zeigt keine E-Books; im Teilen-Blatt steht „Bücher“.
                if Formatgruppe.zu(d.endung) == .ebuch { Teilen.zeigen(u) } else { gezeigt = u }
                #endif
            } catch { hinweis = "Die Datei lässt sich nicht öffnen: \(error.localizedDescription)" }
        }
    }

    private func oeffneLink(_ u: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(u)
        #else
        UIApplication.shared.open(u)
        #endif
    }

    // MARK: Speicher

    var indexbytes: Int64 { quellen.reduce(0) { $0 + Indexdatenbank.groesse(register.datei($1.id)) } }
    func temporaereBytes() async -> Int64 {
        let ordner = Self.arbeitsordner
        return await Task.detached {
            let e = FileManager.default.enumerator(at: ordner, includingPropertiesForKeys: [.fileSizeKey])
            var summe: Int64 = 0
            while let u = e?.nextObject() as? URL { summe += Int64((try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
            return summe
        }.value
    }

    func verdichten() async {
        let ids = quellen.filter { $0.rolle == .hauptgeraet && laufend != $0.id && register.vorhanden($0.id) }.map(\.id)
        for i in ids.compactMap(index) {
            if let f = await abseits({ try i.optimieren() }) { hinweis = f.localizedDescription }
            statistikLaden(i.quelle)
        }
    }
}

/// Lässt höchstens fünf Fortschrittsmeldungen je Sekunde durch.
final class Drossel: @unchecked Sendable {
    private let schloss = NSLock()
    private var zuletzt = Date.distantPast
    private var phase: Fortschritt.Phase?

    func durch(_ f: Fortschritt) -> Bool {
        schloss.lock(); defer { schloss.unlock() }
        guard f.phase != phase || Date().timeIntervalSince(zuletzt) > 0.2 else { return false }
        phase = f.phase
        zuletzt = Date()
        return true
    }
}
