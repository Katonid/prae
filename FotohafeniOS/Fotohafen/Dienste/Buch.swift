import Foundation
import SQLite3

/// Eine Datei auf dem Weg zur DiskStation. Übersteht das Ende der App: Die
/// Übertragung läuft im System weiter, das Ergebnis kommt später.
struct Auftrag: Identifiable, Equatable {
    var id: String
    var bild: String
    var teil: String
    var ordner: String
    var name: String
    var groesse: Int64
    var geaendert: Double
    var versuche: Int
}

/// Merkt sich, was schon auf der DiskStation liegt und was unterwegs ist.
///
/// SQLite statt einer JSON-Datei: Bei 50.000 Bildern müsste eine Datei nach
/// jedem einzelnen Bild komplett neu geschrieben werden.
final class Buch: @unchecked Sendable {
    static let geteilt = Buch()

    struct Stand {
        var geaendert: Double
        var fertig: Bool
        var basis: String
        var ordner: String
        var fehler: String?
    }

    /// Hier liegen die vorbereiteten Übertragungen.
    let ausgang: URL
    private var db: OpaquePointer?
    private let schloss = NSRecursiveLock()
    private static let kopieren = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private init() {
        let platz = URL.applicationSupportDirectory
        var ordner = platz.appendingPathComponent("Ausgang", isDirectory: true)
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        var werte = URLResourceValues()
        werte.isExcludedFromBackup = true
        try? ordner.setResourceValues(werte)
        ausgang = ordner
        sqlite3_open(platz.appendingPathComponent("Merkliste.sqlite").path, &db)
        tun("PRAGMA journal_mode=WAL")
        tun("CREATE TABLE IF NOT EXISTS stand(bild TEXT PRIMARY KEY, geaendert REAL, fertig INT, basis TEXT, ordner TEXT, fehler TEXT)")
        tun("CREATE TABLE IF NOT EXISTS erledigt(bild TEXT, teil TEXT, groesse INT, zeit REAL, PRIMARY KEY(bild, teil))")
        tun("CREATE TABLE IF NOT EXISTS auftrag(id TEXT PRIMARY KEY, bild TEXT, teil TEXT, ordner TEXT, name TEXT, groesse INT, geaendert REAL, versuche INT)")
        tun("CREATE TABLE IF NOT EXISTS wunsch(bild TEXT PRIMARY KEY)")
        tun("CREATE TABLE IF NOT EXISTS bestand(pfad TEXT PRIMARY KEY, stamm TEXT, art INT, groesse INT, zeit REAL)")
        tun("CREATE INDEX IF NOT EXISTS bestand_groesse ON bestand(groesse)")
        tun("CREATE INDEX IF NOT EXISTS bestand_stamm ON bestand(stamm)")
        tun("CREATE TEMP TABLE bestand_neu(pfad TEXT PRIMARY KEY, stamm TEXT, art INT, groesse INT, zeit REAL)")
    }

    @discardableResult
    private func tun(_ sql: String, _ werte: [Any?] = []) -> [[Any?]] {
        schloss.lock(); defer { schloss.unlock() }
        var befehl: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &befehl, nil) == SQLITE_OK else {
            print("Merkliste:", String(cString: sqlite3_errmsg(db)))
            return []
        }
        defer { sqlite3_finalize(befehl) }
        for (i, wert) in werte.enumerated() {
            let stelle = Int32(i + 1)
            switch wert {
            case let w as String: sqlite3_bind_text(befehl, stelle, w, -1, Self.kopieren)
            case let w as Int64: sqlite3_bind_int64(befehl, stelle, w)
            case let w as Int: sqlite3_bind_int64(befehl, stelle, Int64(w))
            case let w as Double: sqlite3_bind_double(befehl, stelle, w)
            default: sqlite3_bind_null(befehl, stelle)
            }
        }
        var zeilen: [[Any?]] = []
        while sqlite3_step(befehl) == SQLITE_ROW {
            zeilen.append((0..<sqlite3_column_count(befehl)).map { spalte -> Any? in
                switch sqlite3_column_type(befehl, spalte) {
                case SQLITE_INTEGER: return sqlite3_column_int64(befehl, spalte)
                case SQLITE_FLOAT: return sqlite3_column_double(befehl, spalte)
                case SQLITE_TEXT: return String(cString: sqlite3_column_text(befehl, spalte))
                default: return nil
                }
            })
        }
        return zeilen
    }

    // MARK: Stand je Bild

    func staende() -> [String: Stand] {
        var alle: [String: Stand] = [:]
        for z in tun("SELECT bild, geaendert, fertig, basis, ordner, fehler FROM stand") {
            alle[z[0] as? String ?? ""] = lesen(Array(z.dropFirst()))
        }
        return alle
    }
    func stand(_ bild: String) -> Stand? {
        tun("SELECT geaendert, fertig, basis, ordner, fehler FROM stand WHERE bild=?", [bild]).first.map(lesen)
    }
    private func lesen(_ z: [Any?]) -> Stand {
        Stand(geaendert: z[0] as? Double ?? 0, fertig: (z[1] as? Int64 ?? 0) == 1,
              basis: z[2] as? String ?? "", ordner: z[3] as? String ?? "", fehler: z[4] as? String)
    }
    func setzen(_ bild: String, _ s: Stand) {
        tun("INSERT OR REPLACE INTO stand VALUES(?,?,?,?,?,?)", [bild, s.geaendert, s.fertig ? 1 : 0, s.basis, s.ordner, s.fehler])
    }
    func fehler(_ bild: String, _ text: String) {
        tun("INSERT OR IGNORE INTO stand VALUES(?,0,0,'','',NULL)", [bild])
        tun("UPDATE stand SET fertig=0, fehler=? WHERE bild=?", [text, bild])
    }
    func fehlerliste() -> [(bild: String, text: String)] {
        tun("SELECT bild, fehler FROM stand WHERE fehler IS NOT NULL LIMIT 200").map { ($0[0] as? String ?? "", $0[1] as? String ?? "") }
    }

    // MARK: Erledigte Dateien

    func erledigt(_ bild: String) -> [String: Int64] {
        var teile: [String: Int64] = [:]
        for z in tun("SELECT teil, groesse FROM erledigt WHERE bild=?", [bild]) { teile[z[0] as? String ?? ""] = z[1] as? Int64 }
        return teile
    }
    func erledigen(_ bild: String, teil: String, groesse: Int64) {
        tun("INSERT OR REPLACE INTO erledigt VALUES(?,?,?,?)", [bild, teil, groesse, Date().timeIntervalSince1970])
    }
    func letzteSicherung() -> Date? {
        (tun("SELECT MAX(zeit) FROM erledigt").first?.first as? Double).map(Date.init(timeIntervalSince1970:))
    }
    func allesNochmalAnsehen() { tun("UPDATE stand SET fertig=0") }
    /// Vergisst alles; der nächste Lauf vergleicht neu mit der DiskStation.
    func leeren() { tun("DELETE FROM stand"); tun("DELETE FROM erledigt") }

    // MARK: Aufträge

    func auftraege() -> [Auftrag] { tun("SELECT * FROM auftrag").map(lesenAuftrag) }
    func auftrag(_ id: String) -> Auftrag? { tun("SELECT * FROM auftrag WHERE id=?", [id]).first.map(lesenAuftrag) }
    private func lesenAuftrag(_ z: [Any?]) -> Auftrag {
        Auftrag(id: z[0] as? String ?? "", bild: z[1] as? String ?? "", teil: z[2] as? String ?? "",
                ordner: z[3] as? String ?? "", name: z[4] as? String ?? "", groesse: z[5] as? Int64 ?? 0,
                geaendert: z[6] as? Double ?? 0, versuche: Int(z[7] as? Int64 ?? 0))
    }
    func schreiben(_ a: Auftrag) {
        tun("INSERT OR REPLACE INTO auftrag VALUES(?,?,?,?,?,?,?,?)", [a.id, a.bild, a.teil, a.ordner, a.name, a.groesse, a.geaendert, a.versuche])
    }
    func streichen(_ a: Auftrag) {
        tun("DELETE FROM auftrag WHERE id=?", [a.id])
        try? FileManager.default.removeItem(at: datei(a.id))
    }
    func datei(_ id: String) -> URL { ausgang.appendingPathComponent(id) }

    // MARK: Was auf der DiskStation liegt

    /// Eingelesen wird neben dem alten Verzeichnis; erst das vollständige
    /// ersetzt es. Ein abgebrochener Durchgang darf nichts verschwinden lassen.
    func bestandBeginnen() { tun("DELETE FROM bestand_neu") }
    func bestandDazu(_ dateien: [Abgleich.Datei]) {
        schloss.lock(); defer { schloss.unlock() }
        tun("BEGIN")
        for d in dateien {
            tun("INSERT OR REPLACE INTO bestand_neu VALUES(?,?,?,?,?)", [d.pfad, d.stamm.lowercased(), d.art.rawValue, d.groesse, d.zeit])
        }
        tun("COMMIT")
    }
    func bestandUebernehmen() {
        schloss.lock(); defer { schloss.unlock() }
        tun("BEGIN")
        tun("DELETE FROM bestand")
        tun("INSERT INTO bestand SELECT * FROM bestand_neu")
        tun("COMMIT")
        tun("DELETE FROM bestand_neu")
    }
    func bestandSuchen(groesse: Int64, stamm: String) -> [Abgleich.Datei] {
        tun("SELECT pfad, art, groesse, zeit FROM bestand WHERE groesse=? OR stamm=? LIMIT 100", [groesse, stamm.lowercased()]).compactMap { z in
            guard let pfad = z[0] as? String, let art = Abgleich.Art(rawValue: Int(z[1] as? Int64 ?? -1)) else { return nil }
            return Abgleich.Datei(pfad: pfad, art: art, groesse: z[2] as? Int64 ?? 0, zeit: z[3] as? Double ?? 0)
        }
    }

    // MARK: Von Hand ausgewählt

    func wuenschen(_ bilder: [String]) { bilder.forEach { tun("INSERT OR IGNORE INTO wunsch VALUES(?)", [$0]) } }
    func wuensche() -> [String] { tun("SELECT bild FROM wunsch").compactMap { $0[0] as? String } }
    func wunschErfuellt(_ bild: String) { tun("DELETE FROM wunsch WHERE bild=?", [bild]) }
}
