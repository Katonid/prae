import Foundation

/// Ein Dokument, wie es im Index steht.
struct Dokument: Identifiable, Hashable, Sendable {
    var id: Int64
    var quelle: String
    var pfad: String
    var name: String
    var endung: String
    var groesse: Int64
    var geaendert: Double
    var erstellt: Double
    var kennung: String
    var link: String
    var status: Dokumentstatus
    var fehler: String
    var ocrSeiten: Int
    var indexiert: Double
    /// Über alle Quellen eindeutig.
    var schluessel: String { "\(quelle)/\(id)" }
}

struct Indexstatistik: Equatable, Sendable {
    var gefunden = 0
    var fertig = 0
    var ausstehend = 0
    var fehlerhaft = 0
    var nichtUnterstuetzt = 0
    var ohneText = 0
    var ocrSeiten = 0
    var bytes: Int64 = 0
    var letzterAbgleich: Double = 0
}

struct Abgleichsergebnis: Equatable, Sendable {
    var neu = 0, geaendert = 0, bewegt = 0, entfernt = 0
    var summe: Int { neu + geaendert + bewegt + entfernt }
}

/// Die Volltextdatenbank EINER Quelle.
///
/// Aufbau: `dokumente` (Metadaten), `stellen` (Text je Seite/Blatt/Folie),
/// `volltext` (FTS5 ohne eigenen Inhalt, rowid = stellen.id), `woerter`
/// (alle vorkommenden Wörter — daraus entsteht die Teilwortsuche).
///
/// Die Nummer einer Stelle enthält das Dokument: `dok << 20 | lfd`, lfd 0 ist
/// der Dateiname. So findet die Suche das Dokument ohne Nachschlagen.
///
/// Jede Änderung erhöht `stand`; `geloescht` merkt sich Entferntes. Daraus
/// schnürt `Indexaustausch` die Änderungspakete für die anderen Geräte.
final class Indexdatenbank: @unchecked Sendable {
    static let schema = 1
    static let stellenbits: Int64 = 20

    let quelle: String
    let datei: URL
    /// Schreibende Verbindung (Indizierung) …
    let db: SQLite
    /// … und lesende (Suche) — dank WAL stören sie sich nicht.
    let leser: SQLite

    init(datei: URL, quelle: String) throws {
        self.datei = datei
        self.quelle = quelle
        try FileManager.default.createDirectory(at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
        db = try SQLite(datei.path)
        try db.skript("""
            PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA temp_store=FILE;
            PRAGMA cache_size=-16000; PRAGMA journal_size_limit=33554432; PRAGMA secure_delete=ON;
            """)
        try Self.anlegen(db)
        leser = try SQLite(datei.path, nurLesen: true)
        try leser.skript("PRAGMA cache_size=-16000; PRAGMA temp_store=FILE;")
        try faltungNachziehen()
    }

    func schliessen() { leser.schliessen(); db.schliessen() }

    static func anlegen(_ db: SQLite) throws {
        if let vorhanden = try? db.zahl("SELECT wert FROM meta WHERE schluessel='schema'") {
            guard vorhanden == schema else {
                throw Datenbankfehler(code: 1, meldung: "Der Index stammt von einer anderen App-Fassung (\(vorhanden))")
            }
            return
        }
        try db.vorgang {
            try db.skript("""
                CREATE TABLE IF NOT EXISTS meta(schluessel TEXT PRIMARY KEY, wert) WITHOUT ROWID;
                CREATE TABLE dokumente(
                    id INTEGER PRIMARY KEY AUTOINCREMENT, pfad TEXT NOT NULL, name TEXT NOT NULL, endung TEXT NOT NULL,
                    groesse INTEGER NOT NULL, geaendert REAL NOT NULL, erstellt REAL NOT NULL,
                    kennung TEXT NOT NULL, fassung TEXT NOT NULL, eltern TEXT NOT NULL DEFAULT '', link TEXT NOT NULL,
                    status INTEGER NOT NULL, fehler TEXT NOT NULL DEFAULT '', erneut INTEGER NOT NULL DEFAULT 0,
                    versuche INTEGER NOT NULL DEFAULT 0, vorrang INTEGER NOT NULL DEFAULT 0,
                    indexiert REAL NOT NULL DEFAULT 0, ocr INTEGER NOT NULL DEFAULT 0, stand INTEGER NOT NULL);
                CREATE INDEX dok_pfad ON dokumente(pfad);
                CREATE INDEX dok_kennung ON dokumente(kennung);
                CREATE INDEX dok_status ON dokumente(status, vorrang, id);
                CREATE INDEX dok_stand ON dokumente(stand);
                CREATE TABLE stellen(id INTEGER PRIMARY KEY, art INTEGER NOT NULL, nummer INTEGER NOT NULL,
                    titel TEXT NOT NULL, text TEXT NOT NULL, ocr INTEGER NOT NULL DEFAULT 0);
                CREATE VIRTUAL TABLE volltext USING fts5(text, content='', tokenize='ascii');
                CREATE TABLE woerter(wort TEXT PRIMARY KEY) WITHOUT ROWID;
                CREATE TABLE geloescht(dok INTEGER PRIMARY KEY, stand INTEGER NOT NULL);
                CREATE TABLE ordner(id TEXT PRIMARY KEY, eltern TEXT NOT NULL, name TEXT NOT NULL) WITHOUT ROWID;
                """)
            try db.tu("INSERT INTO meta VALUES('schema', ?), ('faltung', ?), ('instanz', ?), ('stand', 0)",
                      schema, Textfaltung.fassung, UUID().uuidString)
        }
    }

    /// Hat sich die Faltung geändert, wird der Volltext aus den gespeicherten
    /// Texten neu aufgebaut — die Originale braucht es dafür nicht.
    private func faltungNachziehen() throws {
        guard try db.zahl("SELECT wert FROM meta WHERE schluessel='faltung'") != Int64(Textfaltung.fassung) else { return }
        try volltextNeuAufbauen()
    }

    func volltextNeuAufbauen() throws {
        try db.vorgang {
            try db.skript("""
                DROP TABLE volltext; CREATE VIRTUAL TABLE volltext USING fts5(text, content='', tokenize='ascii');
                DELETE FROM woerter;
                """)
            try db.jede("SELECT id, text FROM stellen") { try eintragen(id: $0.zahl(0), text: $0.text(1)) }
            try merken("faltung", String(Textfaltung.fassung))
        }
    }

    // MARK: Merkzettel

    func gemerkt(_ schluessel: String) -> String? {
        try? db.text("SELECT wert FROM meta WHERE schluessel=?", schluessel)
    }

    func merken(_ schluessel: String, _ wert: String) throws {
        try db.tu("INSERT OR REPLACE INTO meta VALUES(?, ?)", schluessel, wert)
    }

    var instanz: String { gemerkt("instanz") ?? "" }
    var stand: Int64 { (try? db.zahl("SELECT CAST(wert AS INTEGER) FROM meta WHERE schluessel='stand'")) ?? 0 }

    private func neuerStand() throws -> Int64 {
        try db.tu("UPDATE meta SET wert = CAST(wert AS INTEGER) + 1 WHERE schluessel='stand'")
        return stand
    }

    // MARK: Volltext

    private func eintragen(id: Int64, text: String) throws {
        let gefaltet = Textfaltung.indextext(text)
        try db.tu("INSERT INTO volltext(rowid, text) VALUES(?, ?)", id, gefaltet)
        for wort in Set(gefaltet.split(separator: " ")) {
            try db.tu("INSERT OR IGNORE INTO woerter VALUES(?)", String(wort))
        }
    }

    private func austragen(dok: Int64, abLfd: Int64 = 0) throws {
        let von = dok << Self.stellenbits | abLfd, bis = (dok + 1) << Self.stellenbits
        try db.jede("SELECT id, text FROM stellen WHERE id >= ? AND id < ?", [von, bis]) {
            try db.tu("INSERT INTO volltext(volltext, rowid, text) VALUES('delete', ?, ?)",
                      $0.zahl(0), Textfaltung.indextext($0.text(1)))
        }
        try db.tu("DELETE FROM stellen WHERE id >= ? AND id < ?", von, bis)
    }

    private func stelleSpeichern(dok: Int64, lfd: Int64, _ s: Textstelle) throws {
        let id = dok << Self.stellenbits | lfd
        try db.tu("INSERT INTO stellen VALUES(?, ?, ?, ?, ?, ?)", id, s.art.rawValue, s.nummer, s.titel, s.text, s.ocr)
        try eintragen(id: id, text: s.text)
    }

    private func nameEintragen(dok: Int64, name: String) throws {
        let id = dok << Self.stellenbits
        if let alt = try db.text("SELECT text FROM stellen WHERE id=?", id) {
            if alt == name { return }
            try db.tu("INSERT INTO volltext(volltext, rowid, text) VALUES('delete', ?, ?)", id, Textfaltung.indextext(alt))
            try db.tu("DELETE FROM stellen WHERE id=?", id)
        }
        try stelleSpeichern(dok: dok, lfd: 0, Textstelle(art: .name, nummer: 0, text: name))
    }

    // MARK: Abgleich mit dem Bestand

    /// Reihenfolge: erst was schnell geht, Bilder (Texterkennung) zuletzt.
    static func vorrang(_ endung: String) -> Int {
        if endung == "pdf" { return 1 }
        return Formate.bilder.contains(endung) ? 2 : 0
    }

    private func neuesDokument(_ f: Fund, eltern: String = "", stand: Int64) throws {
        let status: Dokumentstatus = Formate.lesbar(f.endung) ? .ausstehend : .nichtUnterstuetzt
        try db.tu("""
            INSERT INTO dokumente(pfad, name, endung, groesse, geaendert, erstellt, kennung, fassung, eltern, link,
                                  status, fehler, vorrang, stand) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)
            """, f.pfad, f.name, f.endung, f.groesse, f.geaendert, f.erstellt, f.kennung, f.fassung, eltern, f.link,
            status.rawValue, status == .nichtUnterstuetzt ? Self.formatHinweis(f.endung) : "", Self.vorrang(f.endung), stand)
        try nameEintragen(dok: db.letzteId, name: f.name)
    }

    private static func formatHinweis(_ endung: String) -> String {
        endung.isEmpty ? "Datei ohne Endung – nur der Name ist durchsuchbar"
                       : "Format „\(endung)“ wird nicht gelesen – nur der Name ist durchsuchbar"
    }

    /// Übernimmt Metadaten; `inhaltNeu` stellt das Dokument wieder in die Schlange.
    private func aktualisieren(_ id: Int64, _ f: Fund, eltern: String = "", inhaltNeu: Bool, stand: Int64) throws {
        try db.tu("""
            UPDATE dokumente SET pfad=?, name=?, endung=?, groesse=?, geaendert=?, erstellt=?, kennung=?, fassung=?,
                eltern=?, link=?, stand=? WHERE id=?
            """, f.pfad, f.name, f.endung, f.groesse, f.geaendert, f.erstellt, f.kennung, f.fassung, eltern, f.link, stand, id)
        if inhaltNeu {
            let lesbar = Formate.lesbar(f.endung)
            try db.tu("UPDATE dokumente SET status=?, fehler=?, versuche=0, erneut=0, vorrang=? WHERE id=?",
                      (lesbar ? Dokumentstatus.ausstehend : .nichtUnterstuetzt).rawValue,
                      lesbar ? "" : Self.formatHinweis(f.endung), Self.vorrang(f.endung), id)
            if !lesbar { try austragen(dok: id, abLfd: 1) }
        }
        try nameEintragen(dok: id, name: f.name)
    }

    private func entfernen(_ id: Int64, stand: Int64) throws {
        try austragen(dok: id)
        try db.tu("DELETE FROM dokumente WHERE id=?", id)
        try db.tu("INSERT OR REPLACE INTO geloescht VALUES(?, ?)", id, stand)
    }

    private struct Alt {
        var id: Int64, pfad: String, endung: String, name: String
        var groesse: Int64, geaendert: Double, kennung: String, fassung: String

        func gleicherInhalt(_ f: Fund) -> Bool {
            if !fassung.isEmpty, !f.fassung.isEmpty { return fassung == f.fassung }
            return groesse == f.groesse && abs(geaendert - f.geaendert) < 1
        }
    }

    /// Vergleicht den VOLLSTÄNDIGEN Bestand mit dem Index.
    ///
    /// `gesperrt`: Ordner, die sich nicht lesen ließen — was darunter liegt,
    /// gilt nicht als gelöscht. Umbenannte und verschobene Dateien werden an
    /// Kennung bzw. Größe + Datum erkannt und behalten ihren Text.
    @discardableResult
    func bestandUebernehmen(_ funde: [Fund], gesperrt: [String] = [], eltern: [String: String] = [:]) throws -> Abgleichsergebnis {
        var ergebnis = Abgleichsergebnis()
        try db.vorgang {
            var alte: [String: Alt] = [:]
            var doppelt: [Alt] = []
            try db.jede("SELECT id, pfad, endung, name, groesse, geaendert, kennung, fassung FROM dokumente") {
                let a = Alt(id: $0.zahl(0), pfad: $0.text(1), endung: $0.text(2), name: $0.text(3), groesse: $0.zahl(4),
                            geaendert: $0.komma(5), kennung: $0.text(6), fassung: $0.text(7))
                if let vorher = alte.updateValue(a, forKey: a.pfad) { doppelt.append(vorher) }
            }
            let stand = try neuerStand()

            var neue: [Fund] = []
            for f in funde {
                guard let a = alte.removeValue(forKey: f.pfad) else { neue.append(f); continue }
                let e = eltern[f.kennung] ?? ""
                if !a.gleicherInhalt(f) {
                    try aktualisieren(a.id, f, eltern: e, inhaltNeu: true, stand: stand)
                    ergebnis.geaendert += 1
                } else if a.kennung != f.kennung || a.fassung != f.fassung {
                    try db.tu("UPDATE dokumente SET kennung=?, fassung=?, eltern=?, link=? WHERE id=?",
                              f.kennung, f.fassung, e, f.link, a.id)
                }
            }

            // Was übrig ist, ist weg — oder umgezogen.
            let vermisst = alte.values.filter { a in !gesperrt.contains { Pfad.liegt(a.pfad, in: $0) } } + doppelt
            var nachKennung: [String: Alt] = [:]
            var nachMerkmal: [String: [Alt]] = [:]
            func merkmal(_ groesse: Int64, _ geaendert: Double, _ endung: String) -> String {
                "\(groesse)|\(Int64(geaendert.rounded()))|\(endung)"
            }
            for a in vermisst {
                if !a.kennung.isEmpty { nachKennung[a.kennung] = a }
                if a.groesse > 0 { nachMerkmal[merkmal(a.groesse, a.geaendert, a.endung), default: []].append(a) }
            }
            var verbraucht = Set<Int64>()
            for f in neue {
                var treffer: Alt?
                if !f.kennung.isEmpty, let a = nachKennung[f.kennung], !verbraucht.contains(a.id),
                   a.gleicherInhalt(f) || a.endung == f.endung {
                    treffer = a
                } else if f.groesse > 0 {
                    let gruppe = (nachMerkmal[merkmal(f.groesse, f.geaendert, f.endung)] ?? [])
                        .filter { !verbraucht.contains($0.id) }
                    // Eindeutig, oder wenigstens derselbe Name an anderem Ort.
                    treffer = gruppe.count == 1 ? gruppe[0] : gruppe.first { $0.name == f.name }
                }
                if let a = treffer {
                    verbraucht.insert(a.id)
                    try aktualisieren(a.id, f, eltern: eltern[f.kennung] ?? "", inhaltNeu: !a.gleicherInhalt(f), stand: stand)
                    ergebnis.bewegt += 1
                } else {
                    try neuesDokument(f, eltern: eltern[f.kennung] ?? "", stand: stand)
                    ergebnis.neu += 1
                }
            }
            for a in vermisst where !verbraucht.contains(a.id) {
                try entfernen(a.id, stand: stand)
                ergebnis.entfernt += 1
            }
            try merken("letzterAbgleich", String(Date().timeIntervalSince1970))
        }
        return ergebnis
    }

    /// Einzelne Änderungen (Delta-Abfrage), zugeordnet über die Kennung.
    @discardableResult
    func aenderungenUebernehmen(_ funde: [Fund], geloescht: [String], eltern: [String: String] = [:]) throws -> Abgleichsergebnis {
        var ergebnis = Abgleichsergebnis()
        try db.vorgang {
            let stand = try neuerStand()
            for kennung in geloescht {
                if let id = try db.zahl("SELECT id FROM dokumente WHERE kennung=?", kennung) {
                    try entfernen(id, stand: stand)
                    ergebnis.entfernt += 1
                }
            }
            for f in funde {
                let e = eltern[f.kennung] ?? ""
                var alt: Alt?
                try db.jede("SELECT id, pfad, groesse, geaendert, fassung FROM dokumente WHERE kennung=?", [f.kennung]) {
                    alt = Alt(id: $0.zahl(0), pfad: $0.text(1), endung: "", name: "", groesse: $0.zahl(2),
                              geaendert: $0.komma(3), kennung: f.kennung, fassung: $0.text(4))
                }
                guard let a = alt else {
                    try neuesDokument(f, eltern: e, stand: stand)
                    ergebnis.neu += 1
                    continue
                }
                let gleich = a.gleicherInhalt(f)
                if gleich && a.pfad == f.pfad { continue }
                try aktualisieren(a.id, f, eltern: e, inhaltNeu: !gleich, stand: stand)
                if gleich { ergebnis.bewegt += 1 } else { ergebnis.geaendert += 1 }
            }
            try merken("letzterAbgleich", String(Date().timeIntervalSince1970))
        }
        return ergebnis
    }

    /// Nach dem Umbenennen eines Ordners: Pfade aller Dokumente aus dem
    /// Ordnerbaum neu bilden (nur Anbieter mit Ordner-Kennungen).
    func pfadeNeuBilden(_ pfad: (_ eltern: String) -> String?) throws {
        try db.vorgang {
            var aendern: [(Int64, String)] = []
            try db.jede("SELECT id, eltern, name, pfad FROM dokumente") {
                guard let ordner = pfad($0.text(1)) else { return }
                let neu = ordner.isEmpty ? $0.text(2) : ordner + "/" + $0.text(2)
                if neu != $0.text(3) { aendern.append(($0.zahl(0), neu)) }
            }
            guard !aendern.isEmpty else { return }
            let stand = try neuerStand()
            for (id, neu) in aendern { try db.tu("UPDATE dokumente SET pfad=?, stand=? WHERE id=?", neu, stand, id) }
        }
    }

    // MARK: Verarbeitung

    /// Zu Beginn eines Laufs: Was an der Verbindung lag, noch einmal versuchen;
    /// was die App mehrfach mitgerissen hat, aussortieren.
    func laufVorbereiten() throws {
        try db.vorgang {
            try db.tu("UPDATE dokumente SET status=0, versuche=0, erneut=0 WHERE status=2 AND erneut=1")
            // Formate, die erst eine neuere Fassung der App lesen kann. Der
            // Vergleich mit dem Hinweis lässt andere Ablehnungen in Ruhe.
            for endung in try alleEndungen() where Formate.lesbar(endung) {
                try db.tu("UPDATE dokumente SET status=0, fehler='', versuche=0, erneut=0, vorrang=? WHERE status=3 AND endung=? AND fehler=?",
                          Self.vorrang(endung), endung, Self.formatHinweis(endung))
            }
            let stand = try neuerStand()
            try db.tu("""
                UPDATE dokumente SET status=2, fehler='Beim Lesen wurde die App wiederholt beendet', stand=?
                WHERE status=0 AND versuche >= 3
                """, stand)
        }
    }

    func naechste(_ anzahl: Int, ausser: Set<Int64> = []) throws -> [Dokument] {
        var ergebnis: [Dokument] = []
        try db.jede("SELECT \(Self.spalten) FROM dokumente WHERE status=0 ORDER BY vorrang, id LIMIT ?",
                    [anzahl + ausser.count]) {
            let d = self.dokument($0)
            if !ausser.contains(d.id), ergebnis.count < anzahl { ergebnis.append(d) }
        }
        return ergebnis
    }

    func begonnen(_ id: Int64) throws { try db.tu("UPDATE dokumente SET versuche=versuche+1 WHERE id=?", id) }
    /// Angehalten, nicht gescheitert: Der Versuch zählt nicht.
    func zurueckgestellt(_ id: Int64) throws { try db.tu("UPDATE dokumente SET versuche=max(versuche-1, 0) WHERE id=?", id) }

    /// Schreibt den gelesenen Text. `erwartet` schützt davor, dass eine
    /// inzwischen geänderte Fassung als erledigt gilt.
    func speichern(_ d: Dokument, _ auszug: Auszug) throws {
        try db.vorgang {
            guard let geaendert = try db.jetztGeaendert(d.id), abs(geaendert - d.geaendert) < 0.001 else { return }
            try austragen(dok: d.id, abLfd: 1)
            var lfd: Int64 = 1
            for s in auszug.stellen where !s.text.allSatisfy(\.isWhitespace) && lfd < 1 << Self.stellenbits {
                try stelleSpeichern(dok: d.id, lfd: lfd, s)
                lfd += 1
            }
            try db.tu("UPDATE dokumente SET status=?, fehler=?, versuche=0, indexiert=?, ocr=?, stand=? WHERE id=?",
                      (lfd > 1 ? Dokumentstatus.fertig : .ohneText).rawValue, auszug.hinweis ?? "",
                      Date().timeIntervalSince1970, auszug.ocrSeiten, try neuerStand(), d.id)
        }
    }

    func gescheitert(_ d: Dokument, _ status: Dokumentstatus, _ grund: String, erneut: Bool = false) throws {
        try db.vorgang {
            // Alter Text einer nicht mehr lesbaren Datei wäre eine falsche Auskunft.
            if !erneut { try austragen(dok: d.id, abLfd: 1) }
            try db.tu("UPDATE dokumente SET status=?, fehler=?, erneut=?, indexiert=?, stand=? WHERE id=?",
                      status.rawValue, grund, erneut, Date().timeIntervalSince1970, try neuerStand(), d.id)
        }
    }

    func nochmalVersuchen(_ ids: [Int64]) throws {
        try db.vorgang {
            for id in ids { try db.tu("UPDATE dokumente SET status=0, versuche=0, erneut=0 WHERE id=?", id) }
        }
    }

    /// Alles neu lesen (die alten Texte bleiben bis dahin suchbar).
    func allesNeuLesen() throws {
        try db.vorgang {
            for endung in try alleEndungen() where Formate.lesbar(endung) {
                try db.tu("UPDATE dokumente SET status=0, versuche=0, erneut=0, fehler='' WHERE endung=?", endung)
            }
        }
    }

    private func alleEndungen() throws -> [String] {
        var e: [String] = []
        try db.jede("SELECT DISTINCT endung FROM dokumente") { e.append($0.text(0)) }
        return e
    }

    /// Räumt auf: Volltext verdichten, verwaiste Wörter entfernen.
    func optimieren() throws {
        try volltextNeuAufbauen()
        try db.skript("INSERT INTO volltext(volltext) VALUES('optimize'); VACUUM; PRAGMA wal_checkpoint(TRUNCATE);")
    }

    /// Schnelle Prüfung auf Schäden.
    static func unversehrt(_ db: SQLite) -> Bool {
        (try? db.text("PRAGMA quick_check(1)")) == "ok"
    }

    // MARK: Lesen

    static let spalten = "id, pfad, name, endung, groesse, geaendert, erstellt, kennung, link, status, fehler, ocr, indexiert"

    func dokument(_ z: SQLite.Zeile) -> Dokument {
        Dokument(id: z.zahl(0), quelle: quelle, pfad: z.text(1), name: z.text(2), endung: z.text(3), groesse: z.zahl(4),
                 geaendert: z.komma(5), erstellt: z.komma(6), kennung: z.text(7), link: z.text(8),
                 status: Dokumentstatus(rawValue: z.ganz(9)) ?? .fehler, fehler: z.text(10), ocrSeiten: z.ganz(11),
                 indexiert: z.komma(12))
    }

    func dokument(_ id: Int64) throws -> Dokument? {
        var d: Dokument?
        try leser.jede("SELECT \(Self.spalten) FROM dokumente WHERE id=?", [id]) { d = self.dokument($0) }
        return d
    }

    /// Alles, was nicht gelesen werden konnte — für die Fehlerliste.
    func problemfaelle(_ status: [Dokumentstatus], hoechstens: Int = 1000) throws -> [Dokument] {
        var ergebnis: [Dokument] = []
        let liste = status.map { String($0.rawValue) }.joined(separator: ",")
        try leser.jede("SELECT \(Self.spalten) FROM dokumente WHERE status IN (\(liste)) ORDER BY pfad LIMIT ?", [hoechstens]) {
            ergebnis.append(self.dokument($0))
        }
        return ergebnis
    }

    /// Alle Textstellen eines Dokuments (ohne den Namen).
    func stellen(_ dok: Int64) throws -> [Textstelle] {
        var ergebnis: [Textstelle] = []
        try leser.jede("SELECT art, nummer, titel, text, ocr FROM stellen WHERE id > ? AND id < ? ORDER BY id",
                       [dok << Self.stellenbits, (dok + 1) << Self.stellenbits]) {
            ergebnis.append(Textstelle(art: .init(rawValue: $0.ganz(0)) ?? .abschnitt, nummer: $0.ganz(1),
                                       titel: $0.text(2), text: $0.text(3), ocr: $0.zahl(4) != 0))
        }
        return ergebnis
    }

    func statistik() throws -> Indexstatistik {
        var s = Indexstatistik()
        try leser.jede("SELECT status, count(*), sum(ocr) FROM dokumente GROUP BY status") {
            let n = $0.ganz(1)
            s.gefunden += n
            s.ocrSeiten += $0.ganz(2)
            switch Dokumentstatus(rawValue: $0.ganz(0)) {
            case .fertig: s.fertig += n
            case .ohneText: s.fertig += n; s.ohneText += n
            case .ausstehend: s.ausstehend += n
            case .nichtUnterstuetzt: s.nichtUnterstuetzt += n
            default: s.fehlerhaft += n
            }
        }
        s.letzterAbgleich = Double(try leser.text("SELECT wert FROM meta WHERE schluessel='letzterAbgleich'") ?? "") ?? 0
        s.bytes = Self.groesse(datei)
        return s
    }

    static func groesse(_ datei: URL) -> Int64 {
        ["", "-wal", "-shm"].reduce(0) {
            $0 + (((try? FileManager.default.attributesOfItem(atPath: datei.path + $1))?[.size] as? NSNumber)?.int64Value ?? 0)
        }
    }

    static func loeschen(_ datei: URL) {
        for anhang in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: datei.path + anhang) }
    }

    // MARK: Pakete anderer Geräte einspielen

    /// Übernimmt ein Änderungspaket (angehängt als `paket`) in einem Zug.
    func paketEinspielen(_ paketdatei: URL, bisStand: Int64) throws {
        try db.tu("ATTACH ? AS paket", paketdatei.path)
        defer { try? db.tu("DETACH paket") }
        try db.vorgang {
            var weg: [Int64] = []
            try db.jede("SELECT dok FROM paket.geloescht UNION SELECT id FROM paket.dokumente") { weg.append($0.zahl(0)) }
            for id in weg {
                try austragen(dok: id)
                try db.tu("DELETE FROM dokumente WHERE id=?", id)
            }
            try db.tu("INSERT INTO dokumente SELECT * FROM paket.dokumente")
            try db.jede("SELECT id, art, nummer, titel, text, ocr FROM paket.stellen") {
                let (id, text) = ($0.zahl(0), $0.text(4))
                try db.tu("INSERT INTO stellen VALUES(?,?,?,?,?,?)", id, $0.zahl(1), $0.zahl(2), $0.text(3), text, $0.zahl(5))
                try eintragen(id: id, text: text)
            }
            try db.tu("INSERT OR REPLACE INTO geloescht SELECT * FROM paket.geloescht")
            try db.tu("DELETE FROM ordner")
            try db.tu("INSERT INTO ordner SELECT * FROM paket.ordner")
            try merken("stand", String(bisStand))
            try merken("letzterAbgleich", try db.text("SELECT wert FROM paket.meta WHERE schluessel='letzterAbgleich'") ?? "0")
            try merken("deltaLink", try db.text("SELECT wert FROM paket.meta WHERE schluessel='deltaLink'") ?? "")
        }
    }

    /// Schreibt alles, was nach `seit` geändert wurde, in eine kleine Datei.
    /// Rückgabe: der Stand, bis zu dem das Paket reicht.
    func paketSchnueren(_ ziel: URL, seit: Int64) throws -> Int64 {
        try? FileManager.default.removeItem(at: ziel)
        try db.tu("ATTACH ? AS paket", ziel.path)
        defer { try? db.tu("DETACH paket") }
        return try db.vorgang {
            try db.skript("""
                CREATE TABLE paket.dokumente AS SELECT * FROM main.dokumente WHERE stand > \(seit);
                CREATE TABLE paket.stellen AS SELECT s.* FROM main.stellen s WHERE (s.id >> \(Self.stellenbits)) IN
                    (SELECT id FROM paket.dokumente);
                CREATE TABLE paket.geloescht AS SELECT * FROM main.geloescht WHERE stand > \(seit);
                CREATE TABLE paket.ordner AS SELECT * FROM main.ordner;
                CREATE TABLE paket.meta AS SELECT * FROM main.meta;
                """)
            return stand
        }
    }
}

private extension SQLite {
    func jetztGeaendert(_ id: Int64) throws -> Double? {
        var d: Double?
        try jede("SELECT geaendert FROM dokumente WHERE id=?", [id]) { d = $0.komma(0) }
        return d
    }
}

/// Pfade innerhalb einer Quelle.
enum Pfad {
    static func liegt(_ pfad: String, in ordner: String) -> Bool {
        ordner.isEmpty || pfad == ordner || pfad.hasPrefix(ordner + "/")
    }
    static func ordner(_ pfad: String) -> String { (pfad as NSString).deletingLastPathComponent }
}
