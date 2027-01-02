import Foundation

/// Jemand, mit dem Mails gewechselt wurden; kann mehrere Adressen haben.
struct Person: Identifiable, Hashable, Sendable {
    /// Gruppe oder (ohne Gruppe) die Adresse.
    var id: String
    var name: String
    var adressen: [String]
    var empfangen: Int
    var gesendet: Int
    var zuletzt: Date
    var favorit: Bool
    var gruppiert: Bool
    var anzeige: String { name.isEmpty ? adressen[0] : name }
    var beidseitig: Bool { empfangen > 0 && gesendet > 0 }
}

struct Mailzeile: Identifiable, Hashable, Sendable {
    var id: Int64
    var konto: String
    var ordner: String
    var nummer: Int
    var kennung: String
    var bezuege: String
    var datum: Date
    var betreff: String
    var von: Adresse
    var an: [Adresse]
    var kopie: [Adresse]
    var antwortAn: [Adresse]
    var vonMir: Bool
    /// nil = noch nicht vom Server geholt.
    var text: String?
    var aufbau: Mailaufbau
    /// Liegt NUR noch im Papierkorb, in keinem anderen Ordner.
    var imPapierkorb = false
    var titel: String { betreff.isEmpty ? "(ohne Betreff)" : betreff }
}

/// Örtlicher Bestand: Kopfzeilen aller Mails, Texte nur von Personen, deren
/// Verlauf geöffnet wurde. Alles hier ist vom Server wiederherstellbar —
/// außer Favoriten, Zusammenfassungen und Threads.
final class Postspeicher: @unchecked Sendable {
    private let schreiber: SQLite
    let leser: SQLite

    init(_ pfad: String) throws {
        schreiber = try SQLite(pfad)
        try schreiber.skript("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA foreign_keys=ON; PRAGMA recursive_triggers=ON;")
        try schreiber.skript("""
        CREATE TABLE IF NOT EXISTS ordner(id INTEGER PRIMARY KEY, konto TEXT NOT NULL, name TEXT NOT NULL, art TEXT NOT NULL,
            gueltigkeit INTEGER NOT NULL DEFAULT 0, naechste INTEGER NOT NULL DEFAULT 0, anzahl INTEGER NOT NULL DEFAULT -1, UNIQUE(konto, name));
        CREATE TABLE IF NOT EXISTS mail(id INTEGER PRIMARY KEY, ordner INTEGER NOT NULL REFERENCES ordner(id) ON DELETE CASCADE, nummer INTEGER NOT NULL,
            kennung TEXT NOT NULL, bezuege TEXT NOT NULL, datum REAL NOT NULL, betreff TEXT NOT NULL, von_name TEXT NOT NULL, von TEXT NOT NULL,
            an TEXT NOT NULL, kopie TEXT NOT NULL, antwort_an TEXT NOT NULL, von_mir INTEGER NOT NULL,
            text TEXT, aufbau TEXT, anhaenge INTEGER NOT NULL DEFAULT 0, UNIQUE(ordner, nummer));
        CREATE INDEX IF NOT EXISTS mail_kennung ON mail(kennung);
        CREATE INDEX IF NOT EXISTS mail_von ON mail(von);
        CREATE TABLE IF NOT EXISTS beteiligt(adresse TEXT NOT NULL, mail INTEGER NOT NULL REFERENCES mail(id) ON DELETE CASCADE, absender INTEGER NOT NULL,
            PRIMARY KEY(adresse, mail, absender)) WITHOUT ROWID;
        CREATE INDEX IF NOT EXISTS beteiligt_mail ON beteiligt(mail);
        CREATE TABLE IF NOT EXISTS adressname(adresse TEXT PRIMARY KEY, name TEXT NOT NULL, rang INTEGER NOT NULL, datum REAL NOT NULL);
        CREATE TABLE IF NOT EXISTS gruppe(adresse TEXT PRIMARY KEY, gruppe TEXT NOT NULL, name TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS gemeldet(kennung TEXT PRIMARY KEY) WITHOUT ROWID;
        CREATE TABLE IF NOT EXISTS thema(id TEXT PRIMARY KEY, daten TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS favorit(id TEXT PRIMARY KEY);
        CREATE VIRTUAL TABLE IF NOT EXISTS volltext USING fts5(betreff, text, anhang, leute, content='', contentless_delete=1, tokenize='unicode61 remove_diacritics 2');
        CREATE VIRTUAL TABLE IF NOT EXISTS woerter USING fts5vocab(volltext, 'row');
        CREATE TRIGGER IF NOT EXISTS mail_weg AFTER DELETE ON mail BEGIN DELETE FROM volltext WHERE rowid=old.id; END;
        PRAGMA user_version=1;
        """)
        leser = try SQLite(pfad, nurLesen: true)
    }

    // MARK: Ordner und Mails schreiben

    struct Ordnereintrag { var id: Int64; var gueltigkeit: Int; var naechste: Int; var anzahl: Int }

    func ordner(konto: String, _ o: IMAPOrdner) throws -> Ordnereintrag {
        try schreiber.tu("INSERT INTO ordner(konto, name, art) VALUES(?,?,?) ON CONFLICT(konto, name) DO UPDATE SET art=excluded.art", konto, o.roh, o.art.rawValue)
        var e: Ordnereintrag?
        try schreiber.jede("SELECT id, gueltigkeit, naechste, anzahl FROM ordner WHERE konto=? AND name=?", [konto, o.roh]) {
            e = Ordnereintrag(id: $0.zahl(0), gueltigkeit: $0.ganz(1), naechste: $0.ganz(2), anzahl: $0.ganz(3))
        }
        return e!
    }

    func ordnerLeeren(_ id: Int64) throws { try schreiber.tu("DELETE FROM mail WHERE ordner=?", id) }
    func ordnerstand(_ id: Int64, _ s: Ordnerstand) throws {
        try schreiber.tu("UPDATE ordner SET gueltigkeit=?, naechste=?, anzahl=? WHERE id=?", s.gueltigkeit, s.naechste, s.anzahl, id)
    }
    /// Die Nummern eines Ordners gelten nur zusammen mit seiner Gültigkeit.
    func gueltigkeit(_ id: Int64, _ g: Int) throws { try schreiber.tu("UPDATE ordner SET gueltigkeit=?, anzahl=-1 WHERE id=?", g, id) }

    /// Ordner, die es nicht mehr gibt oder die nicht mehr mitgelesen werden.
    func behalte(konto: String, ordner namen: Set<String>) throws {
        var weg: [Int64] = []
        try schreiber.jede("SELECT id, name FROM ordner WHERE konto=?", [konto]) { if !namen.contains($0.text(1)) { weg.append($0.zahl(0)) } }
        for id in weg { try schreiber.tu("DELETE FROM ordner WHERE id=?", id) }
    }
    func kontoEntfernen(_ konto: String) throws { try schreiber.tu("DELETE FROM ordner WHERE konto=?", konto) }

    func nummern(_ ordner: Int64) throws -> Set<Int> {
        var n = Set<Int>()
        try schreiber.jede("SELECT nummer FROM mail WHERE ordner=?", [ordner]) { n.insert($0.ganz(0)) }
        return n
    }

    func entfernen(_ ordner: Int64, _ nummern: Set<Int>) throws {
        try schreiber.vorgang { for n in nummern { try schreiber.tu("DELETE FROM mail WHERE ordner=? AND nummer=?", ordner, n) } }
    }

    func aufnehmen(ordner: Int64, gesendet: Bool, eigene: Set<String>, _ mails: [(nummer: Int, kopf: Kopf, eingang: Date?)]) throws {
        try schreiber.vorgang {
            for (nummer, k, eingang) in mails {
                let von = k.adressen("from").first ?? k.adressen("sender").first ?? Adresse(name: k.text("from"), adresse: "")
                let an = k.adressen("to"), kopie = k.adressen("cc"), blind = k.adressen("bcc")
                let datum = Kopf.datum(k.roh("date")) ?? eingang ?? .distantPast
                var kennung = k.roh("message-id").trimmingCharacters(in: .whitespaces)
                if kennung.isEmpty { kennung = "ohne:\(von.adresse):\(datum.timeIntervalSince1970):\(k.text("subject"))" }
                try schreiber.tu("""
                INSERT OR REPLACE INTO mail(ordner, nummer, kennung, bezuege, datum, betreff, von_name, von, an, kopie, antwort_an, von_mir) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)
                """, ordner, nummer, kennung, k.roh("references").isEmpty ? k.roh("in-reply-to") : k.roh("references"), datum.timeIntervalSince1970,
                     k.text("subject"), von.name, von.adresse, Self.json(an), Self.json(kopie), Self.json(k.adressen("reply-to")),
                     gesendet || eigene.contains(von.adresse))
                let id = schreiber.letzteId
                if !von.adresse.isEmpty { try schreiber.tu("INSERT OR IGNORE INTO beteiligt VALUES(?,?,1)", von.adresse, id) }
                for a in an + kopie + blind { try schreiber.tu("INSERT OR IGNORE INTO beteiligt VALUES(?,?,0)", a.adresse, id) }
                try schreiber.tu("UPDATE mail SET (text, aufbau, anhaenge)=(SELECT text, aufbau, anhaenge FROM mail WHERE kennung=? AND text IS NOT NULL LIMIT 1) WHERE id=? AND EXISTS(SELECT 1 FROM mail WHERE kennung=? AND text IS NOT NULL)", kennung, id, kennung)
                try indizieren(id)
                // Wie jemand sich selbst nennt, zählt mehr als mein Adressbuch.
                for (a, rang) in [(von, 1)] + (an + kopie + blind).map({ ($0, 0) }) where !a.name.isEmpty && !a.adresse.isEmpty {
                    try schreiber.tu("""
                    INSERT INTO adressname VALUES(?,?,?,?) ON CONFLICT(adresse) DO UPDATE SET name=excluded.name, rang=excluded.rang, datum=excluded.datum
                    WHERE excluded.rang > rang OR (excluded.rang = rang AND excluded.datum > datum)
                    """, a.adresse, a.name, rang, datum.timeIntervalSince1970)
                }
            }
        }
    }

    /// Ordnet neu zu, was „von mir“ ist — nach geänderten Adressen und nach
    /// jedem Abgleich (Alias-Absender in Googles „Alle Nachrichten“).
    func eigeneZuordnen(_ eigene: Set<String>) throws {
        try schreiber.vorgang {
            let platz = Array(repeating: "?", count: max(eigene.count, 1)).joined(separator: ",")
            let liste: [AlsWert] = eigene.isEmpty ? [""] : Array(eigene)
            let neu = """
            (von IN (\(platz)) OR ordner IN (SELECT id FROM ordner WHERE art='gesendet')
             OR (ordner IN (SELECT id FROM ordner WHERE art='alle')
                 AND kennung IN (SELECT m.kennung FROM mail m JOIN ordner o ON o.id=m.ordner WHERE o.art='gesendet')))
            """
            try schreiber.jede("UPDATE mail SET von_mir=\(neu) WHERE von_mir<>\(neu)", liste + liste) { _ in }
        }
    }

    func textAblegen(_ id: Int64, text: String, aufbau: Mailaufbau) throws {
        try schreiber.vorgang {
            // Auch für weitere Kopien derselben Mail: Sonst hinge es bei der
            // Suche davon ab, welche Kopie ein Filter gerade erwischt.
            var kopien: [Int64] = []
            try schreiber.jede("SELECT id FROM mail WHERE kennung=(SELECT kennung FROM mail WHERE id=?)", [id]) { kopien.append($0.zahl(0)) }
            for k in kopien {
                try schreiber.tu("UPDATE mail SET text=?, aufbau=?, anhaenge=? WHERE id=?", text, Self.json(aufbau), aufbau.anhaenge.count, k)
                try indizieren(k)
            }
        }
    }

    /// Schreibt die Zeile des Volltextes aus dem gespeicherten Stand neu.
    private func indizieren(_ id: Int64) throws {
        var zeile: [String]?
        try schreiber.jede("SELECT betreff, COALESCE(text,''), COALESCE(aufbau,''), von_name, an, kopie, (SELECT group_concat(adresse, ' ') FROM beteiligt WHERE mail=mail.id) FROM mail WHERE id=?", [id]) { z in
            let namen = (Self.aus(z.text(4), [Adresse]()) + Self.aus(z.text(5), [Adresse]())).map(\.name)
            zeile = [z.text(0), z.text(1), Self.aus(z.text(2), Mailaufbau()).anhaenge.map(\.titel).joined(separator: " "), ([z.text(3)] + namen + [z.text(6)]).joined(separator: " ")]
        }
        guard let z = zeile else { return }
        try schreiber.tu("INSERT OR REPLACE INTO volltext(rowid, betreff, text, anhang, leute) VALUES(?,?,?,?,?)", id, z[0], z[1], z[2], z[3])
    }

    struct Ausstehend: Sendable { var id: Int64; var ordner: String; var nummer: Int }
    /// Mails, von denen noch keine Kopie mit Text da ist, neueste zuerst.
    func ohneText(_ konto: String) throws -> [Ausstehend] {
        var aus: [Ausstehend] = []
        try leser.jede("""
        SELECT m.id, o.name, m.nummer FROM mail m JOIN ordner o ON o.id=m.ordner
        WHERE o.konto=? AND m.text IS NULL AND NOT EXISTS(SELECT 1 FROM mail x WHERE x.kennung=m.kennung AND x.text IS NOT NULL) ORDER BY m.datum DESC
        """, [konto]) { aus.append(Ausstehend(id: $0.zahl(0), ordner: $0.text(1), nummer: $0.ganz(2))) }
        return aus
    }

    private static func json<T: Encodable>(_ w: T) -> String { (try? JSONEncoder().encode(w)).map { String(decoding: $0, as: UTF8.self) } ?? "" }
    private static func aus<T: Decodable>(_ s: String, _ leer: T) -> T { s.isEmpty || s == "[]" ? leer : (try? JSONDecoder().decode(T.self, from: Data(s.utf8))) ?? leer }

    // MARK: Lesen

    var anzahl: Int { Int((try? leser.zahl("SELECT COUNT(*) FROM mail")) ?? 0) }

    /// Alle, von denen etwas kam oder an die etwas ging — ohne mich selbst.
    func personen(eigene: Set<String>) throws -> [Person] {
        var gruppen: [String: (String, String)] = [:], favoriten = Set<String>()
        try leser.jede("SELECT adresse, gruppe, name FROM gruppe") { gruppen[$0.text(0)] = ($0.text(1), $0.text(2)) }
        try leser.jede("SELECT id FROM favorit") { favoriten.insert($0.text(0)) }
        var aus: [String: Person] = [:]
        // Dieselbe Mail liegt oft in mehreren Ordnern: nach Kennung zählen.
        try leser.jede("""
        SELECT b.adresse, COUNT(DISTINCT CASE WHEN b.absender=1 THEN m.kennung END), COUNT(DISTINCT CASE WHEN b.absender=0 THEN m.kennung END),
               MAX(m.datum), COALESCE(n.name, '')
        FROM beteiligt b JOIN mail m ON m.id=b.mail LEFT JOIN adressname n ON n.adresse=b.adresse
        WHERE b.absender <> m.von_mir GROUP BY b.adresse
        """) { z in
            let adresse = z.text(0)
            if eigene.contains(adresse) { return }
            let g = gruppen[adresse], id = g?.0 ?? adresse
            let zuletzt = Date(timeIntervalSince1970: z.komma(3))
            if var p = aus[id] {
                p.adressen.append(adresse); p.empfangen += z.ganz(1); p.gesendet += z.ganz(2); p.zuletzt = max(p.zuletzt, zuletzt)
                aus[id] = p
            } else {
                aus[id] = Person(id: id, name: g?.1 ?? z.text(4), adressen: [adresse], empfangen: z.ganz(1), gesendet: z.ganz(2),
                                 zuletzt: zuletzt, favorit: favoriten.contains(id), gruppiert: g != nil)
            }
        }
        return Array(aus.values)
    }

    /// Der Schriftwechsel, älteste zuerst, jede Mail nur einmal.
    func verlauf(_ adressen: [String]) throws -> [Mailzeile] {
        guard !adressen.isEmpty else { return [] }
        let platz = Array(repeating: "?", count: adressen.count).joined(separator: ",")
        var aus: [Mailzeile] = []
        try leser.jede("""
        SELECT \(Self.spalten)
        FROM mail m JOIN ordner o ON o.id=m.ordner
        WHERE m.id IN (SELECT b.mail FROM beteiligt b JOIN mail x ON x.id=b.mail WHERE b.adresse IN (\(platz)) AND b.absender <> x.von_mir)
        GROUP BY m.kennung ORDER BY m.datum, m.id
        """, adressen) { z in
            aus.append(Self.mailzeile(z))
        }
        return aus
    }

    /// Spalten zu `mailzeile`; MAX(…) bestimmt, aus welcher Kopie alle
    /// anderen stammen: eine außerhalb des Papierkorbs vor einer darin, dann
    /// eine mit Text. Nur EIN MAX, sonst ist die Wahl der Zeile unbestimmt.
    static let spalten = """
    m.id, o.konto, o.name, m.nummer, m.kennung, m.bezuege, m.datum, m.betreff, m.von_name, m.von, m.an, m.kopie, m.antwort_an, m.von_mir,
    m.text, m.aufbau, o.art='papierkorb', MAX((o.art<>'papierkorb') * 2 + (m.text IS NOT NULL))
    """
    static func mailzeile(_ z: SQLite.Zeile) -> Mailzeile {
        Mailzeile(id: z.zahl(0), konto: z.text(1), ordner: z.text(2), nummer: z.ganz(3), kennung: z.text(4), bezuege: z.text(5),
                                 datum: Date(timeIntervalSince1970: z.komma(6)), betreff: z.text(7), von: Adresse(name: z.text(8), adresse: z.text(9)),
                                 an: Self.aus(z.text(10), []), kopie: Self.aus(z.text(11), []), antwortAn: Self.aus(z.text(12), []), vonMir: z.zahl(13) == 1,
                                 text: z.istLeer(14) ? nil : z.text(14), aufbau: Self.aus(z.text(15), Mailaufbau()), imPapierkorb: z.zahl(16) == 1)
    }

    func gesendetOrdner(_ konto: String) throws -> String? {
        try leser.text("SELECT name FROM ordner WHERE konto=? AND art='gesendet' ORDER BY id LIMIT 1", konto)
    }

    /// Wohin eine gelöschte Mail zurückkommt. Ihren alten Ordner verrät der
    /// Server nicht: Erhaltenes in den Posteingang, Eigenes zu „Gesendet“.
    func rueckweg(_ m: Mailzeile) throws -> (gueltigkeit: Int, ziel: String)? {
        guard let g = try leser.text("SELECT CAST(gueltigkeit AS TEXT) FROM ordner WHERE konto=? AND name=?", m.konto, m.ordner).flatMap({ Int($0) }) else { return nil }
        // Google: Verschicktes gehört in „Alle Nachrichten“.
        let ziel = m.vonMir ? try leser.text("SELECT name FROM ordner WHERE konto=? AND art IN ('alle','gesendet') ORDER BY art LIMIT 1", m.konto) : nil
        return (g, ziel ?? "INBOX")
    }

    // MARK: Personen ordnen

    /// Über diese Mails ist entschieden, gemeldet oder nicht.
    func erledigt(_ kennungen: [String]) throws {
        try schreiber.vorgang { for k in kennungen { try schreiber.tu("INSERT OR IGNORE INTO gemeldet VALUES(?)", k) } }
    }

    func themaSichern(_ t: Thema) throws { try schreiber.tu("INSERT OR REPLACE INTO thema VALUES(?,?)", t.id, Self.json(t)) }

    func favorit(_ id: String, _ an: Bool) throws {
        if an { try schreiber.tu("INSERT OR IGNORE INTO favorit VALUES(?)", id) } else { try schreiber.tu("DELETE FROM favorit WHERE id=?", id) }
    }

    /// Führt zwei Einträge zu einer Person zusammen.
    func zusammenfassen(_ a: Person, _ b: Person) throws {
        let id = a.gruppiert ? a.id : "gruppe:\(UUID().uuidString)"
        try schreiber.vorgang {
            for adresse in a.adressen + b.adressen { try schreiber.tu("INSERT OR REPLACE INTO gruppe VALUES(?,?,?)", adresse, id, a.anzeige) }
            try favorit(a.id, false); try favorit(b.id, false)
            if a.favorit || b.favorit { try favorit(id, true) }
        }
    }
    func trennen(_ p: Person) throws {
        try schreiber.vorgang { try schreiber.tu("DELETE FROM gruppe WHERE gruppe=?", p.id); try favorit(p.id, false) }
    }
}
