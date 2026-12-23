import Foundation

struct Fortschritt: Equatable, Sendable {
    enum Phase: String, Sendable { case suchen, lesen, fertig, angehalten, fehler }
    var phase = Phase.suchen
    /// Beim Durchsehen: bisher gefundene Dateien.
    var gefunden = 0
    /// Zu lesende Dateien dieses Laufs.
    var gesamt = 0
    var erledigt = 0
    var aktuell: [String] = []
    var beginn = Date()
    var ocrSeiten = 0
    var fehler = 0
    var meldung: String?

    var anteil: Double? { gesamt > 0 ? min(1, Double(erledigt) / Double(gesamt)) : nil }

    /// Erst schätzen, wenn genug gelesen ist, dass die Zahl etwas taugt.
    func restzeit(jetzt: Date = Date()) -> TimeInterval? {
        guard phase == .lesen, erledigt >= 25, gesamt > erledigt else { return nil }
        let vergangen = jetzt.timeIntervalSince(beginn)
        guard vergangen > 20 else { return nil }
        return vergangen / Double(erledigt) * Double(gesamt - erledigt)
    }
}

/// Ein Indizierungslauf: Bestand abgleichen, dann alles Ausstehende lesen.
///
/// Der Fortschritt steht NUR in der Datenbank (Status je Dokument). Deshalb
/// braucht es für „Fortsetzen“ nichts weiter als einen neuen Lauf — auch
/// nach einem Absturz oder Neustart.
enum Indexierer {
    /// So viele Verbindungsfehler hintereinander beenden den Lauf.
    static let geduld = 5

    private enum Ausgang: Sendable {
        case gelesen(Auszug), abgelehnt(Dokumentstatus, String, erneut: Bool), verbindung(String), anmeldung(Quellenfehler), angehalten
    }

    @discardableResult
    static func lauf(_ index: Indexdatenbank, _ anbieter: any Quellenanbieter, gleichzeitig: Int = 2, nurLesen: Bool = false,
                     meldung: @escaping @Sendable (Fortschritt) -> Void = { _ in }) async -> Fortschritt {
        var f = Fortschritt()
        meldung(f)
        do {
            if !nurLesen {
                try await anbieter.abgleichen(mit: index) { n in
                    var g = Fortschritt()
                    g.gefunden = n
                    meldung(g)
                }
            }
            try index.laufVorbereiten()
            f.phase = .lesen
            f.gesamt = try index.statistik().ausstehend
            f.beginn = Date()
            meldung(f)
            try await lesen(index, anbieter, gleichzeitig, &f, meldung)
            try index.db.skript("PRAGMA wal_checkpoint(TRUNCATE)")
            if f.phase == .lesen { f.phase = Task.isCancelled ? .angehalten : .fertig }
        } catch is CancellationError {
            f.phase = .angehalten
        } catch {
            f.phase = Task.isCancelled ? .angehalten : .fehler
            f.meldung = error.localizedDescription
        }
        f.aktuell = []
        meldung(f)
        return f
    }

    private static func lesen(_ index: Indexdatenbank, _ anbieter: any Quellenanbieter, _ gleichzeitig: Int,
                              _ f: inout Fortschritt, _ meldung: @Sendable (Fortschritt) -> Void) async throws {
        var laufend: [Int64: Dokument] = [:]
        var gesehen = Set<Int64>()
        var wartend: [Dokument] = []
        var fehlschlaege = 0

        try await withThrowingTaskGroup(of: (Dokument, Ausgang).self) { gruppe in
            func nachlegen() throws {
                while laufend.count < max(1, gleichzeitig), fehlschlaege < geduld, !Task.isCancelled {
                    if wartend.isEmpty {
                        // Was in diesem Lauf schon dran war, kommt nicht noch einmal.
                        wartend = try index.naechste(50, ausser: gesehen)
                        if wartend.isEmpty { return }
                        gesehen.formUnion(wartend.map(\.id))
                    }
                    let d = wartend.removeFirst()
                    try index.begonnen(d.id)
                    laufend[d.id] = d
                    gruppe.addTask { (d, await einzeln(d, anbieter)) }
                }
            }
            try nachlegen()
            f.aktuell = laufend.values.map(\.name).sorted()
            meldung(f)
            while let (d, ausgang) = try await gruppe.next() {
                laufend[d.id] = nil
                switch ausgang {
                case .gelesen(let a):
                    try index.speichern(d, a)
                    f.ocrSeiten += a.ocrSeiten
                    f.erledigt += 1
                    fehlschlaege = 0
                case .abgelehnt(let status, let grund, let erneut):
                    try index.gescheitert(d, status, grund, erneut: erneut)
                    f.erledigt += 1
                    f.fehler += 1
                    fehlschlaege = 0
                case .verbindung(let grund):
                    fehlschlaege += 1
                    f.fehler += 1
                    f.erledigt += 1
                    if fehlschlaege >= geduld {
                        // Es liegt nicht an der Datei: Rest bleibt ausstehend.
                        f.phase = .fehler
                        f.meldung = grund
                        try index.zurueckgestellt(d.id)
                    } else { try index.gescheitert(d, .fehler, grund, erneut: true) }
                case .anmeldung(let fehler):
                    fehlschlaege = geduld
                    f.phase = .fehler
                    f.meldung = fehler.localizedDescription
                    try index.zurueckgestellt(d.id)
                case .angehalten: try index.zurueckgestellt(d.id)
                }
                try nachlegen()
                f.aktuell = laufend.values.map(\.name).sorted()
                meldung(f)
            }
        }
    }

    private static func einzeln(_ d: Dokument, _ anbieter: any Quellenanbieter) async -> (Ausgang) {
        do {
            try Task.checkCancellation()
            if d.groesse > Formate.hoechstgroesse { throw Auszugsfehler.zuGross }
            let datei = try await anbieter.bereitstellen(d)
            defer { datei.freigeben() }
            #if canImport(ObjectiveC)
            return .gelesen(try autoreleasepool { try Formate.lesen(datei.url, endung: d.endung) })
            #else
            return .gelesen(try Formate.lesen(datei.url, endung: d.endung))
            #endif
        } catch let e as Auszugsfehler {
            switch e {
            case .verschluesselt: return .abgelehnt(.verschluesselt, "Mit einem Kennwort geschützt", erneut: false)
            case .kopierschutz:
                return .abgelehnt(.verschluesselt, "E-Book mit Kopierschutz – nur der Name ist durchsuchbar", erneut: false)
            case .nichtUnterstuetzt(let g): return .abgelehnt(.nichtUnterstuetzt, g, erneut: false)
            case .beschaedigt(let g): return .abgelehnt(.fehler, g.isEmpty ? "Die Datei ist beschädigt" : g, erneut: false)
            case .zuGross: return .abgelehnt(.nichtUnterstuetzt, "Zu groß zum Lesen – nur der Name ist durchsuchbar", erneut: false)
            }
        } catch let e as Quellenfehler {
            switch e {
            case .nichtErreichbar(let g): return .verbindung(g)
            case .anmeldungNoetig, .adminFreigabe: return .anmeldung(e)
            case .abgelehnt(let g): return .abgelehnt(.fehler, g, erneut: true)
            }
        } catch is CancellationError { return .angehalten }
        catch { return Task.isCancelled ? .angehalten : .abgelehnt(.fehler, error.localizedDescription, erneut: true) }
    }
}
