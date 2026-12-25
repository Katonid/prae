import Foundation

/// Beschreibt, was von einer Quelle in der iCloud liegt. Wird IMMER als
/// Letztes geschrieben: Wer es liest, findet alle genannten Teile vor (oder
/// wartet, bis iCloud sie nachgereicht hat).
struct Indexmanifest: Codable, Equatable, Sendable {
    struct Teil: Codable, Equatable, Sendable {
        var datei: String
        var bytes: Int64
        var sha256: String
    }
    struct Paket: Codable, Equatable, Sendable { var teil: Teil; var von: Int64; var bis: Int64 }

    var format = 1
    var quelle: Quelle
    /// Eine Datenbank von Anfang bis Neuaufbau. Pakete passen nur dazu.
    var instanz: String
    var schema = Indexdatenbank.schema
    var basis: Teil?
    var basisStand: Int64
    var pakete: [Paket] = []
    var hauptgeraet: String
    var geraetename: String
    var erstellt: Double
    /// Die Freigabe wurde zurückgezogen: Andere Geräte löschen ihre Kopie.
    var entfernt = false
    /// Wann der Bestand zuletzt ganz durchgesehen wurde. Eigenes Feld, weil
    /// ein Durchgang ohne Änderung kein Paket ergibt. Fehlt bei App 1.0.3.
    var durchgesehen: Double?

    var bisStand: Int64 { pakete.last?.bis ?? basisStand }
    var bytes: Int64 { (basis?.bytes ?? 0) + pakete.reduce(0) { $0 + $1.teil.bytes } }
}

/// Wie weit das Hauptgerät gerade ist. Reist als eigene kleine Datei, damit
/// die anderen Geräte nicht auf das nächste Änderungspaket warten müssen.
/// Bewusst nur Zahlen — keine Datei- oder Quellennamen.
struct Laufstand: Codable, Equatable, Sendable {
    enum Phase: String, Codable, Sendable { case suchen, lesen, wartet, ruht, angehalten, fehler }
    var phase: Phase
    var gefunden: Int
    var ausstehend: Int
    var zeit: Double

    var laeuft: Bool { phase == .suchen || phase == .lesen }
    /// Kam lange nichts mehr, schläft das Hauptgerät oder hat kein Netz.
    func frisch(jetzt: Date = Date()) -> Bool { jetzt.timeIntervalSince1970 - zeit < 600 }
    func gleicht(_ s: Laufstand) -> Bool { phase == s.phase && gefunden == s.gefunden && ausstehend == s.ausstehend }
}

/// Der gemeinsame Ordner. In der App liegt er im iCloud-Behälter, im
/// Prüfstand ist es ein gewöhnlicher Ordner.
protocol Austauschordner: Sendable {
    func quellen() async throws -> [String]
    /// Stellt die Datei örtlich bereit; nil, wenn es sie (noch) nicht gibt.
    func holen(_ pfad: String) async throws -> URL?
    /// Legt eine fertige Datei in einem Zug ab (nie halb sichtbar).
    func ablegen(_ datei: URL, als pfad: String) async throws
    func dateien(_ quelle: String) async throws -> [String]
    func loeschen(_ pfad: String) async throws
}

struct EinfacherOrdner: Austauschordner {
    var wurzel: URL
    private var fm: FileManager { .default }

    func quellen() async throws -> [String] { (try? fm.contentsOfDirectory(atPath: wurzel.path)) ?? [] }
    func holen(_ pfad: String) async throws -> URL? {
        let u = wurzel.appendingPathComponent(pfad)
        return fm.fileExists(atPath: u.path) ? u : nil
    }
    func ablegen(_ datei: URL, als pfad: String) async throws {
        let ziel = wurzel.appendingPathComponent(pfad)
        try fm.createDirectory(at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.removeItem(at: ziel)
        try fm.copyItem(at: datei, to: ziel)
    }
    func dateien(_ quelle: String) async throws -> [String] {
        (try? fm.contentsOfDirectory(atPath: wurzel.appendingPathComponent(quelle).path)) ?? []
    }
    func loeschen(_ pfad: String) async throws { try? fm.removeItem(at: wurzel.appendingPathComponent(pfad)) }
}

enum Austauschfehler: Error, Equatable, LocalizedError {
    case fremdesHauptgeraet(String)
    case unvollstaendig
    case appVeraltet
    case beschaedigt

    var errorDescription: String? {
        switch self {
        case .fremdesHauptgeraet(let name): return "Diese Quelle wird inzwischen von „\(name)“ indiziert."
        case .unvollstaendig: return "Der Index ist in iCloud noch nicht vollständig angekommen."
        case .appVeraltet: return "Der Index stammt von einer neueren App-Fassung. Bitte DocFinder aktualisieren."
        case .beschaedigt: return "Die Kopie in iCloud ist beschädigt. Bitte auf dem Hauptgerät neu bereitstellen."
        }
    }
}

/// Überträgt fertige Indexe zwischen den Geräten.
///
/// Es wird NIE eine offene Datenbank abgeglichen. Nur ein Gerät schreibt
/// (das Hauptgerät), und zwar unveränderliche Dateien: eine verdichtete
/// Gesamtkopie (Basis) und danach kleine Änderungspakete. Die anderen prüfen
/// jede Datei an ihrer Prüfsumme und spielen sie in ihre EIGENE Datenbank ein.
struct Indexaustausch: Sendable {
    var ordner: any Austauschordner
    var geraet: String
    var geraetename: String
    var ablage: URL = FileManager.default.temporaryDirectory

    /// Danach lohnt eine neue Basis mehr als ein weiteres Paket.
    static let hoechstensPakete = 40
    static let paketanteil = 0.4

    static let standdatei = "stand.json"

    func melden(_ stand: Laufstand, _ quelle: Quelle) async throws {
        precondition(quelle.abgleichErlaubt && quelle.rolle == .hauptgeraet, "Diese Quelle darf nicht übertragen werden")
        let u = ablage.appendingPathComponent("stand-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: u) }
        try JSONEncoder().encode(stand).write(to: u, options: .atomic)
        try await ordner.ablegen(u, als: "\(quelle.id)/\(Self.standdatei)")
    }

    func laufstand(_ quelle: String) async throws -> Laufstand? {
        guard let u = try await ordner.holen("\(quelle)/\(Self.standdatei)"), let d = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(Laufstand.self, from: d)
    }

    enum Bereitstellung: Equatable { case unveraendert, paket(Int64), basis(Int64) }
    enum Uebernahme: Equatable { case aktuell, aktualisiert, neu, entfernt, nichtVorhanden }

    func manifest(_ quelle: String) async throws -> Indexmanifest? {
        guard let u = try await ordner.holen("\(quelle)/manifest.json") else { return nil }
        guard let d = try? Data(contentsOf: u) else { throw Austauschfehler.unvollstaendig }
        // Erst nur die Fassung ansehen: Ein neueres Format ist kein Schaden.
        struct Kopf: Decodable { var format: Int }
        guard let k = try? JSONDecoder().decode(Kopf.self, from: d) else { throw Austauschfehler.unvollstaendig }
        guard k.format == 1 else { throw Austauschfehler.appVeraltet }
        return try JSONDecoder().decode(Indexmanifest.self, from: d)
    }

    private func schreiben(_ m: Indexmanifest) async throws {
        let u = ablage.appendingPathComponent("manifest-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: u) }
        try JSONEncoder().encode(m).write(to: u, options: .atomic)
        try await ordner.ablegen(u, als: "\(m.quelle.id)/manifest.json")
    }

    private func hochladen(_ roh: URL, _ quelle: String, _ vorn: String) async throws -> Indexmanifest.Teil {
        let gepackt = roh.appendingPathExtension("gz")
        defer { try? FileManager.default.removeItem(at: gepackt); try? FileManager.default.removeItem(at: roh) }
        try Gzip.packen(roh, nach: gepackt)
        // Jeder Name nur einmal: Was einmal liegt, wird nie überschrieben.
        let name = "\(vorn)-\(UUID().uuidString.prefix(8)).gz"
        let teil = Indexmanifest.Teil(datei: name, bytes: Indexdatenbank.groesse(gepackt), sha256: try Pruefsumme.von(gepackt))
        try await ordner.ablegen(gepackt, als: "\(quelle)/\(name)")
        return teil
    }

    // MARK: Hauptgerät

    @discardableResult
    func bereitstellen(_ index: Indexdatenbank, _ quelle: Quelle) async throws -> Bereitstellung {
        precondition(quelle.abgleichErlaubt && quelle.rolle == .hauptgeraet, "Diese Quelle darf nicht übertragen werden")
        let alt = try await manifest(quelle.id)
        if let alt, !alt.entfernt, alt.hauptgeraet != geraet { throw Austauschfehler.fremdesHauptgeraet(alt.geraetename) }

        var teilbar = quelle
        teilbar.konto = nil          // Kontokennung bleibt auf dem Gerät
        if var m = alt, !m.entfernt, m.instanz == index.instanz, m.schema == Indexdatenbank.schema,
           let basis = m.basis, m.bisStand <= index.stand {
            let seit = m.bisStand
            if try !index.hatAenderungen(seit: seit) {
                let durchgesehen = index.durchgesehen
                if m.quelle != teilbar || m.durchgesehen != durchgesehen {
                    m.quelle = teilbar
                    m.durchgesehen = durchgesehen
                    try await schreiben(m)
                }
                return .unveraendert
            }
            let paketbytes = m.bytes - basis.bytes
            let platz = Int64(Double(basis.bytes) * Self.paketanteil) + 1_048_576
            if m.pakete.count < Self.hoechstensPakete, paketbytes < platz {
                let roh = ablage.appendingPathComponent("paket-\(UUID().uuidString).db")
                let bis = try index.paketSchnueren(roh, seit: seit)
                let teil = try await hochladen(roh, quelle.id, "paket-\(bis)")
                m.pakete.append(.init(teil: teil, von: seit, bis: bis))
                m.quelle = teilbar
                m.erstellt = Date().timeIntervalSince1970
                m.durchgesehen = index.durchgesehen
                m.geraetename = geraetename
                try await schreiben(m)
                return .paket(teil.bytes)
            }
        }
        // Neue Basis: eine verdichtete, in sich stimmige Kopie.
        let roh = ablage.appendingPathComponent("basis-\(UUID().uuidString).db")
        try index.db.tu("VACUUM INTO ?", roh.path)
        let stand: Int64
        do {
            let kopie = try SQLite(roh.path, nurLesen: true)
            defer { kopie.schliessen() }
            stand = try kopie.zahl("SELECT CAST(wert AS INTEGER) FROM meta WHERE schluessel='stand'") ?? 0
        }
        let teil = try await hochladen(roh, quelle.id, "basis-\(stand)")
        let m = Indexmanifest(quelle: teilbar, instanz: index.instanz, basis: teil, basisStand: stand, hauptgeraet: geraet,
                              geraetename: geraetename, erstellt: Date().timeIntervalSince1970, durchgesehen: index.durchgesehen)
        try await schreiben(m)
        try await aufraeumen(m)
        return .basis(teil.bytes)
    }

    /// Macht eine Quelle bekannt, die noch nie an der Reihe war — mit leerem
    /// Index. Liegt schon etwas in der iCloud, wird hier gerade neu aufgebaut;
    /// dann behalten die anderen Geräte vorerst ihren alten, vollen Index.
    func ankuendigen(_ quelle: Quelle, in register: Indexregister) async throws {
        guard !register.vorhanden(quelle.id) else { return }
        if let m = try await manifest(quelle.id), !m.entfernt { return }
        try await bereitstellen(register.index(quelle.id), quelle)
    }

    /// Löscht Dateien, die das Manifest nicht (mehr) nennt.
    private func aufraeumen(_ m: Indexmanifest) async throws {
        let behalten = Set(["manifest.json"] + (m.entfernt ? [] : [Self.standdatei]) + [m.basis?.datei].compactMap { $0 } + m.pakete.map(\.teil.datei))
        for d in try await ordner.dateien(m.quelle.id) where !behalten.contains(d) { try? await ordner.loeschen("\(m.quelle.id)/\(d)") }
    }

    /// Zieht die Freigabe zurück: Inhalte weg, ein Hinweis bleibt liegen,
    /// damit auch ein lange ausgeschaltetes Gerät seine Kopie löscht.
    func zurueckziehen(_ quelle: Quelle) async throws {
        guard let alt = try await manifest(quelle.id), !alt.entfernt else { return }
        if alt.hauptgeraet != geraet { throw Austauschfehler.fremdesHauptgeraet(alt.geraetename) }
        var leer = quelle
        leer.name = ""; leer.ort = ""; leer.konto = nil; leer.unterordner = ""
        let m = Indexmanifest(quelle: leer, instanz: "", basis: nil, basisStand: 0, hauptgeraet: geraet, geraetename: "",
                              erstellt: Date().timeIntervalSince1970, entfernt: true)
        try await schreiben(m)
        try await aufraeumen(m)
    }

    /// Dieses Gerät wird Hauptgerät. Die neue Instanz sorgt dafür, dass
    /// Zwischenstände des alten Hauptgeräts nirgends dazugemischt werden.
    func hauptgeraetWerden(_ index: Indexdatenbank, _ quelle: Quelle) async throws {
        if var m = try await manifest(quelle.id), !m.entfernt {
            m.hauptgeraet = geraet
            m.geraetename = geraetename
            try await schreiben(m)
        }
        try index.merken("instanz", UUID().uuidString)
        if quelle.abgleichErlaubt { try await bereitstellen(index, quelle) }
    }

    // MARK: Andere Geräte

    private func geprueft(_ quelle: String, _ teil: Indexmanifest.Teil) async throws -> URL {
        guard let u = try await ordner.holen("\(quelle)/\(teil.datei)"), Indexdatenbank.groesse(u) == teil.bytes else {
            throw Austauschfehler.unvollstaendig
        }
        guard try Pruefsumme.von(u) == teil.sha256 else { throw Austauschfehler.beschaedigt }
        let roh = ablage.appendingPathComponent("eingang-\(UUID().uuidString).db")
        do { try Gzip.entpacken(u, nach: roh) }
        catch { try? FileManager.default.removeItem(at: roh); throw error }
        return roh
    }

    /// Wie viel für den Stand dieses Manifests noch zu laden ist.
    func fehlend(_ m: Indexmanifest, _ register: Indexregister) -> Int64 {
        if m.entfernt { return 0 }
        if register.vorhanden(m.quelle.id), let i = try? register.index(m.quelle.id), i.instanz == m.instanz {
            let stand = i.stand
            if stand == m.bisStand { return 0 }
            if m.pakete.contains(where: { $0.von == stand }) { return m.pakete.filter { $0.von >= stand }.reduce(0) { $0 + $1.teil.bytes } }
        }
        return m.bytes
    }

    /// Bringt die örtliche Kopie auf den Stand des Hauptgeräts. Scheitert
    /// etwas, bleibt der bisherige Index unberührt und durchsuchbar.
    func uebernehmen(_ quelle: String, in register: Indexregister) async throws -> (Uebernahme, Indexmanifest?) {
        guard let m = try await manifest(quelle) else { return (.nichtVorhanden, nil) }
        if m.entfernt { return (.entfernt, m) }
        guard m.schema <= Indexdatenbank.schema else { throw Austauschfehler.appVeraltet }
        guard let basis = m.basis else { throw Austauschfehler.unvollstaendig }

        var index = register.vorhanden(quelle) ? try? register.index(quelle) : nil
        var ergebnis = Uebernahme.aktuell
        let passend = index.map { i in
            i.instanz == m.instanz && (i.stand == m.bisStand || m.pakete.contains { $0.von == i.stand })
        } ?? false
        if !passend {
            let roh = try await geprueft(quelle, basis)
            defer { Indexdatenbank.loeschen(roh) }
            do {
                let probe = try SQLite(roh.path, nurLesen: true)
                defer { probe.schliessen() }
                guard Indexdatenbank.unversehrt(probe) else { throw Austauschfehler.beschaedigt }
            }
            index = try register.ersetzen(quelle, durch: roh)
            ergebnis = .neu
        }
        guard let index else { throw Austauschfehler.beschaedigt }
        for p in m.pakete where p.von >= index.stand {
            guard p.von == index.stand else { throw Austauschfehler.beschaedigt }
            let roh = try await geprueft(quelle, p.teil)
            defer { Indexdatenbank.loeschen(roh) }
            try index.paketEinspielen(roh, bisStand: p.bis)
            if ergebnis == .aktuell { ergebnis = .aktualisiert }
        }
        if let d = m.durchgesehen, d != index.durchgesehen { try index.merken("letzterAbgleich", String(d)) }
        return (ergebnis, m)
    }
}

extension Indexdatenbank {
    /// Ende des letzten vollständigen Durchgangs; nil = noch keiner.
    var durchgesehen: Double? { gemerkt("letzterAbgleich").flatMap(Double.init).flatMap { $0 > 0 ? $0 : nil } }

    func hatAenderungen(seit: Int64) throws -> Bool {
        try db.zahl("SELECT EXISTS(SELECT 1 FROM dokumente WHERE stand > ?) OR EXISTS(SELECT 1 FROM geloescht WHERE stand > ?)",
                    seit, seit) == 1
    }
}

/// Hält die offenen Datenbanken; tauscht und löscht sie geordnet.
final class Indexregister: @unchecked Sendable {
    let ordner: URL
    private let schloss = NSLock()
    private var offen: [String: Indexdatenbank] = [:]

    init(ordner: URL) { self.ordner = ordner }

    func datei(_ quelle: String) -> URL { ordner.appendingPathComponent("\(quelle).db") }
    func vorhanden(_ quelle: String) -> Bool { FileManager.default.fileExists(atPath: datei(quelle).path) }

    func index(_ quelle: String) throws -> Indexdatenbank {
        schloss.lock(); defer { schloss.unlock() }
        if let i = offen[quelle] { return i }
        let i = try Indexdatenbank(datei: datei(quelle), quelle: quelle)
        offen[quelle] = i
        return i
    }

    func ersetzen(_ quelle: String, durch neu: URL) throws -> Indexdatenbank {
        try loeschen(quelle) {
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: neu, to: datei(quelle))
        }
        return try index(quelle)
    }

    func loeschen(_ quelle: String) { try? loeschen(quelle) {} }

    private func loeschen(_ quelle: String, danach: () throws -> Void) throws {
        schloss.lock(); defer { schloss.unlock() }
        offen.removeValue(forKey: quelle)?.schliessen()
        Indexdatenbank.loeschen(datei(quelle))
        try danach()
    }
}
