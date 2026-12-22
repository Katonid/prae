import Foundation
#if canImport(SQLite3)
import SQLite3
#else
import CSQLite
#endif

struct Datenbankfehler: Error, LocalizedError {
    var code: Int32
    var meldung: String
    var errorDescription: String? { "Datenbank: \(meldung) (\(code))" }
    /// Die Datei selbst ist kaputt — nur ein Neuaufbau hilft.
    var beschaedigt: Bool { let c = code & 0xFF; return c == SQLITE_CORRUPT || c == SQLITE_NOTADB }
    var unterbrochen: Bool { code & 0xFF == SQLITE_INTERRUPT }
}

enum Wert {
    case zahl(Int64), komma(Double), text(String), leer
}

protocol AlsWert { var alsWert: Wert { get } }
extension Int: AlsWert { var alsWert: Wert { .zahl(Int64(self)) } }
extension Int64: AlsWert { var alsWert: Wert { .zahl(self) } }
extension Double: AlsWert { var alsWert: Wert { .komma(self) } }
extension String: AlsWert { var alsWert: Wert { .text(self) } }
extension Bool: AlsWert { var alsWert: Wert { .zahl(self ? 1 : 0) } }
extension Optional: AlsWert where Wrapped: AlsWert {
    var alsWert: Wert { self?.alsWert ?? .leer }
}

/// Dünne Hülle um EINE SQLite-Verbindung. Alle Zugriffe laufen über ein
/// Schloss; für gleichzeitiges Suchen und Schreiben gibt es zwei Verbindungen
/// (siehe `Indexdatenbank`).
final class SQLite: @unchecked Sendable {
    private var db: OpaquePointer?
    private let schloss = NSRecursiveLock()
    private var vorrat: [String: OpaquePointer] = [:]

    init(_ pfad: String, nurLesen: Bool = false) throws {
        let schalter = (nurLesen ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
            | SQLITE_OPEN_FULLMUTEX
        let ergebnis = sqlite3_open_v2(pfad, &db, schalter, nil)
        guard ergebnis == SQLITE_OK else {
            let fehler = Datenbankfehler(code: ergebnis, meldung: "lässt sich nicht öffnen")
            sqlite3_close_v2(db)
            db = nil
            throw fehler
        }
        sqlite3_extended_result_codes(db, 1)
        sqlite3_busy_timeout(db, 15_000)
    }

    deinit { schliessen() }

    func schliessen() {
        schloss.lock(); defer { schloss.unlock() }
        for befehl in vorrat.values { sqlite3_finalize(befehl) }
        vorrat = [:]
        sqlite3_close_v2(db)
        db = nil
    }

    /// Bricht eine laufende Abfrage dieser Verbindung ab (von anderem Faden).
    func unterbrechen() { if let db { sqlite3_interrupt(db) } }

    private func fehler(_ code: Int32) -> Datenbankfehler {
        Datenbankfehler(code: code, meldung: db.map { String(cString: sqlite3_errmsg($0)) } ?? "geschlossen")
    }

    /// Mehrere Befehle ohne Werte.
    func skript(_ sql: String) throws {
        schloss.lock(); defer { schloss.unlock() }
        guard let db else { throw fehler(SQLITE_MISUSE) }
        let code = sqlite3_exec(db, sql, nil, nil, nil)
        guard code == SQLITE_OK else { throw fehler(code) }
    }

    struct Zeile {
        fileprivate let befehl: OpaquePointer
        func zahl(_ i: Int32) -> Int64 { sqlite3_column_int64(befehl, i) }
        func ganz(_ i: Int32) -> Int { Int(sqlite3_column_int64(befehl, i)) }
        func komma(_ i: Int32) -> Double { sqlite3_column_double(befehl, i) }
        func text(_ i: Int32) -> String {
            guard let zeiger = sqlite3_column_text(befehl, i) else { return "" }
            return String(cString: zeiger)
        }
        func istLeer(_ i: Int32) -> Bool { sqlite3_column_type(befehl, i) == SQLITE_NULL }
    }

    func jede(_ sql: String, _ werte: [AlsWert] = [], _ zeile: (Zeile) throws -> Void) throws {
        schloss.lock(); defer { schloss.unlock() }
        guard let db else { throw fehler(SQLITE_MISUSE) }
        // Aus dem Vorrat NEHMEN (nicht nur ansehen): Eine verschachtelte
        // Abfrage mit demselben Text bekommt so ihren eigenen Befehl.
        var befehl = vorrat.removeValue(forKey: sql)
        if befehl == nil {
            let code = sqlite3_prepare_v2(db, sql, -1, &befehl, nil)
            guard code == SQLITE_OK else { throw fehler(code) }
        }
        guard let befehl else { return }
        defer {
            sqlite3_reset(befehl)
            sqlite3_clear_bindings(befehl)
            if vorrat.count < 60, vorrat[sql] == nil { vorrat[sql] = befehl } else { sqlite3_finalize(befehl) }
        }
        let fluechtig = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, wert) in werte.enumerated() {
            let n = Int32(i + 1)
            switch wert.alsWert {
            case .zahl(let z): sqlite3_bind_int64(befehl, n, z)
            case .komma(let k): sqlite3_bind_double(befehl, n, k)
            case .text(let t):
                // Länge mitgeben: Ein Nullzeichen im Text schnitte ihn sonst ab.
                var kopie = t
                let code = kopie.withUTF8 { p -> Int32 in
                    p.withMemoryRebound(to: CChar.self) {
                        sqlite3_bind_text64(befehl, n, $0.baseAddress ?? UnsafePointer(bitPattern: 1)!,
                                            UInt64(p.count), fluechtig, UInt8(SQLITE_UTF8))
                    }
                }
                guard code == SQLITE_OK else { throw fehler(code) }
            case .leer: sqlite3_bind_null(befehl, n)
            }
        }
        while true {
            let code = sqlite3_step(befehl)
            if code == SQLITE_ROW { try zeile(Zeile(befehl: befehl)) }
            else if code == SQLITE_DONE { return }
            else { throw fehler(code) }
        }
    }

    func tu(_ sql: String, _ werte: AlsWert...) throws { try jede(sql, werte) { _ in } }

    func zahl(_ sql: String, _ werte: AlsWert...) throws -> Int64? {
        var ergebnis: Int64?
        try jede(sql, werte) { if ergebnis == nil, !$0.istLeer(0) { ergebnis = $0.zahl(0) } }
        return ergebnis
    }

    func text(_ sql: String, _ werte: AlsWert...) throws -> String? {
        var ergebnis: String?
        try jede(sql, werte) { if ergebnis == nil, !$0.istLeer(0) { ergebnis = $0.text(0) } }
        return ergebnis
    }

    var letzteId: Int64 { schloss.lock(); defer { schloss.unlock() }; return sqlite3_last_insert_rowid(db) }

    /// Alles oder nichts.
    @discardableResult
    func vorgang<T>(_ arbeit: () throws -> T) throws -> T {
        schloss.lock(); defer { schloss.unlock() }
        if sqlite3_get_autocommit(db) == 0 { return try arbeit() }
        try skript("BEGIN IMMEDIATE")
        do {
            let ergebnis = try arbeit()
            try skript("COMMIT")
            return ergebnis
        } catch {
            try? skript("ROLLBACK")
            throw error
        }
    }
}
