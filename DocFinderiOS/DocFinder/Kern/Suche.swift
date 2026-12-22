import Foundation

struct Suchfilter: Codable, Hashable, Sendable {
    enum Bereich: String, Codable, CaseIterable, Sendable { case alles, name, inhalt }
    var bereich = Bereich.alles
    /// Leer = alle Quellen.
    var quellen: Set<String> = []
    /// Ordner innerhalb der Quellen (relativer Pfad); leer = überall.
    var ordner = ""
    /// Formatgruppen (siehe `Formatgruppe`); leer = alle.
    var gruppen: Set<Formatgruppe> = []
    var geaendertVon: Date?
    var geaendertBis: Date?
    var erstelltVon: Date?
    var erstelltBis: Date?
    var mindestensBytes: Int64?
    var hoechstensBytes: Int64?
    var nurOCR = false

    /// Wie viele Einschränkungen gesetzt sind (Zahl am Filterknopf).
    var anzahl: Int {
        [bereich != .alles, !quellen.isEmpty, !ordner.isEmpty, !gruppen.isEmpty, geaendertVon != nil || geaendertBis != nil,
         erstelltVon != nil || erstelltBis != nil, mindestensBytes != nil || hoechstensBytes != nil, nurOCR]
            .filter { $0 }.count
    }
}

enum Sortierung: String, Codable, CaseIterable, Sendable { case relevanz, datum, name, ort }

struct Suchanfrage: Codable, Hashable, Sendable {
    var text = ""
    var vergleich = Wortvergleich.teilwort
    var unscharf = false
    var grossKlein = false
    var filter = Suchfilter()
    var sortierung = Sortierung.relevanz
}

/// Ein Treffer der ersten Stufe: nur Nummer und Rang, noch ohne Texte.
struct Rohtreffer: Sendable {
    var quelle: String
    var dok: Int64
    var punkte: Double
    var imNamen: Bool
    /// Seiten mit Fundstellen (Anzahl) und die ersten davon.
    var seitenzahl: Int
    var seiten: [Int64]
    fileprivate var geaendert = 0.0
    fileprivate var sortiertext = ""
}

struct Suchergebnis: Sendable {
    var treffer: [Rohtreffer] = []
    /// Wort kam in zu vielen Formen vor — das Ergebnis ist nicht vollständig.
    var unvollstaendig = false
}

/// Ein Stück Ausschnitt; `treffer` wird hervorgehoben.
struct Schnipsel: Hashable, Sendable { var text: String; var treffer: Bool }

struct Fundstelle: Identifiable, Hashable, Sendable {
    var id: String { "\(art)-\(nummer)-\(titel)" }
    var art: Int
    var nummer: Int
    var titel: String
    var ocr: Bool
    var schnipsel: [Schnipsel]
    var anzahl: Int
    var bezeichnung: String { Textstelle.bezeichnung(art: .init(rawValue: art) ?? .abschnitt, nummer: nummer, titel: titel) }
}

struct Treffer: Identifiable, Sendable {
    var id: String { dokument.schluessel }
    var dokument: Dokument
    var name: [Schnipsel]
    var fundstelle: Fundstelle?
    var seitenzahl: Int
}

/// Erkennt Suchmuster im Text — für Hervorhebung und Ausschnitte.
struct Markierer: Sendable {
    var muster: [Suchmuster]
    var vergleich: Wortvergleich
    var unscharf: Bool
    var grossKlein: Bool

    init(_ anfrage: Suchanfrage) {
        muster = Suchausdruck.lesen(anfrage.text)?.gesucht ?? []
        vergleich = anfrage.vergleich
        unscharf = anfrage.unscharf
        grossKlein = anfrage.grossKlein
    }

    static func passt(_ wort: String, _ gesucht: String, _ vergleich: Wortvergleich, unscharf: Bool) -> Bool {
        if wort == gesucht { return true }
        switch vergleich {
        case .ganzesWort: break
        case .wortanfang: if wort.hasPrefix(gesucht) { return true }
        case .teilwort: if gesucht.utf8.count < 3 ? wort.hasPrefix(gesucht) : wort.contains(gesucht) { return true }
        }
        return unscharf && Aehnlichkeit.aehnlich(Array(gesucht.utf8), Array(wort.utf8),
                                                 grenze: Aehnlichkeit.erlaubt(gesucht.utf8.count))
    }

    /// Alle Trefferbereiche in Lesereihenfolge, ohne Überschneidungen.
    func bereiche(_ text: String, hoechstens: Int = .max) -> [Range<String.Index>] {
        guard !muster.isEmpty else { return [] }
        let woerter = Textfaltung.woerter(text)
        var ergebnis: [Range<String.Index>] = []
        var i = 0
        while i < woerter.count, ergebnis.count < hoechstens {
            var laenge = 0
            for m in muster where i + m.woerter.count <= woerter.count {
                let art: Wortvergleich = m.exakt ? .ganzesWort : vergleich
                var passt = true
                for (k, gesucht) in m.woerter.enumerated() where passt {
                    // In „2024/12“ darf nur das letzte Stück weitergehen.
                    let hier: Wortvergleich = m.woerter.count == 1 ? art
                        : k == m.woerter.count - 1 && art != .ganzesWort ? .wortanfang : .ganzesWort
                    passt = Self.passt(woerter[i + k].text, gesucht, hier, unscharf: unscharf && m.woerter.count == 1 && !m.exakt)
                }
                if passt, grossKlein {
                    let stueck = text[woerter[i].bereich.lowerBound..<woerter[i + m.woerter.count - 1].bereich.upperBound]
                    passt = String(stueck).precomposedStringWithCanonicalMapping
                        .contains(m.original.precomposedStringWithCanonicalMapping)
                }
                if passt { laenge = max(laenge, m.woerter.count) }
            }
            if laenge > 0 {
                ergebnis.append(woerter[i].bereich.lowerBound..<woerter[i + laenge - 1].bereich.upperBound)
                i += laenge
            } else { i += 1 }
        }
        return ergebnis
    }

    func zerlegt(_ text: String) -> [Schnipsel] { Self.zerlegen(text, text.startIndex..<text.endIndex, bereiche(text)) }

    private static func zerlegen(_ text: String, _ fenster: Range<String.Index>, _ bereiche: [Range<String.Index>]) -> [Schnipsel] {
        var ergebnis: [Schnipsel] = []
        var i = fenster.lowerBound
        for b in bereiche where b.lowerBound >= i && b.upperBound <= fenster.upperBound {
            if b.lowerBound > i { ergebnis.append(Schnipsel(text: String(text[i..<b.lowerBound]), treffer: false)) }
            ergebnis.append(Schnipsel(text: String(text[b]), treffer: true))
            i = b.upperBound
        }
        if i < fenster.upperBound { ergebnis.append(Schnipsel(text: String(text[i..<fenster.upperBound]), treffer: false)) }
        return ergebnis
    }

    /// Zeilenumbrüche und Leerraum-Ketten zu einem Leerzeichen.
    private static func glatt(_ text: String) -> String {
        var ergebnis = ""
        for z in text {
            if !z.isWhitespace { ergebnis.append(z) } else if ergebnis.last != " " { ergebnis.append(" ") }
        }
        return ergebnis
    }

    /// Ausschnitt um die dichteste Fundstelle, dazu die Zahl aller Fundstellen.
    func ausschnitt(_ text: String, umfeld: Int = 90) -> (schnipsel: [Schnipsel], anzahl: Int)? {
        let alle = bereiche(text)
        guard var bester = alle.first else { return nil }
        // Die Stelle mit den meisten weiteren Treffern gleich danach.
        var bestwert = 0
        for (i, b) in alle.prefix(400).enumerated() {
            let ende = text.index(b.lowerBound, offsetBy: umfeld, limitedBy: text.endIndex) ?? text.endIndex
            let wert = Set(alle[i...].prefix(12).prefix { $0.lowerBound < ende }.map { text[$0].lowercased() }).count
            if wert > bestwert { bestwert = wert; bester = b }
        }
        var von = text.index(bester.lowerBound, offsetBy: -umfeld / 2, limitedBy: text.startIndex) ?? text.startIndex
        var bis = text.index(bester.upperBound, offsetBy: umfeld * 2, limitedBy: text.endIndex) ?? text.endIndex
        if von > text.startIndex, let luecke = text[von..<bester.lowerBound].firstIndex(where: \.isWhitespace) {
            von = text.index(after: luecke)
        }
        if bis < text.endIndex, let luecke = text[bester.upperBound..<bis].lastIndex(where: \.isWhitespace) { bis = luecke }
        if von > bester.lowerBound { von = bester.lowerBound }
        var teile = Self.zerlegen(text, von..<bis, alle).map { Schnipsel(text: Self.glatt($0.text), treffer: $0.treffer) }
        if von > text.startIndex { teile.insert(Schnipsel(text: "… ", treffer: false), at: 0) }
        if bis < text.endIndex { teile.append(Schnipsel(text: " …", treffer: false)) }
        return (teile, alle.count)
    }
}

/// Führt Anfragen gegen eine oder mehrere Quellen aus.
enum Suche {
    /// So viele Wortformen kommen höchstens in eine Anfrage.
    static let hoechstensFormen = 4000

    private struct Blatt { var seiten = 0; var erste: [Int64] = []; var imNamen = false }

    static func suchen(_ anfrage: Suchanfrage, in indexe: [Indexdatenbank]) async throws -> Suchergebnis {
        guard let ausdruck = Suchausdruck.lesen(anfrage.text) else { return Suchergebnis() }
        let gewaehlt = indexe.filter { anfrage.filter.quellen.isEmpty || anfrage.filter.quellen.contains($0.quelle) }
        var gesamt = Suchergebnis()
        try await withThrowingTaskGroup(of: Suchergebnis.self) { gruppe in
            for index in gewaehlt {
                gruppe.addTask {
                    try await withTaskCancellationHandler {
                        try Task.checkCancellation()
                        do { return try Self.suchen(ausdruck, anfrage, index) }
                        catch let f as Datenbankfehler where f.unterbrochen { throw CancellationError() }
                    } onCancel: { index.leser.unterbrechen() }
                }
            }
            for try await teil in gruppe {
                gesamt.treffer += teil.treffer
                gesamt.unvollstaendig = gesamt.unvollstaendig || teil.unvollstaendig
            }
        }
        sortieren(&gesamt.treffer, anfrage.sortierung)
        return gesamt
    }

    private static func sortieren(_ t: inout [Rohtreffer], _ art: Sortierung) {
        switch art {
        case .relevanz: t.sort { $0.punkte != $1.punkte ? $0.punkte > $1.punkte : $0.geaendert > $1.geaendert }
        case .datum: t.sort { $0.geaendert > $1.geaendert }
        case .name, .ort: t.sort { $0.sortiertext < $1.sortiertext }
        }
    }

    static func suchen(_ ausdruck: Suchausdruck, _ anfrage: Suchanfrage, _ index: Indexdatenbank) throws -> Suchergebnis {
        let db = index.leser
        var unvollstaendig = false
        var blaetter: [Suchmuster: [Int64: Blatt]] = [:]
        let alle = max(1, Double(try db.zahl("SELECT count(*) FROM dokumente") ?? 1))
        var punkte: [Int64: Double] = [:]
        var saemtliche: Set<Int64>?

        func blatt(_ m: Suchmuster) throws -> [Int64: Blatt] {
            if let fertig = blaetter[m] { return fertig }
            let (match, voll) = try ftsAnfrage(m, anfrage, db)
            if !voll { unvollstaendig = true }
            var ergebnis: [Int64: Blatt] = [:]
            let maske = Int64(1) << Indexdatenbank.stellenbits - 1
            let wo: String
            switch anfrage.filter.bereich {
            case .alles: wo = ""
            case .name: wo = " AND (rowid & \(maske)) = 0"
            case .inhalt: wo = " AND (rowid & \(maske)) <> 0"
            }
            let pruefer = anfrage.grossKlein
                ? Markierer(muster: [m], vergleich: anfrage.vergleich, unscharf: anfrage.unscharf, grossKlein: true) : nil
            if let match {
                try db.jede("SELECT rowid FROM volltext WHERE volltext MATCH ?" + wo, [match]) {
                    let zeile = $0.zahl(0)
                    if let pruefer {
                        let text = try db.text("SELECT text FROM stellen WHERE id=?", zeile) ?? ""
                        if pruefer.bereiche(text, hoechstens: 1).isEmpty { return }
                    }
                    let dok = zeile >> Indexdatenbank.stellenbits
                    if zeile & maske == 0 { ergebnis[dok, default: Blatt()].imNamen = true; return }
                    ergebnis[dok, default: Blatt()].seiten += 1
                    if ergebnis[dok]!.erste.count < 6 { ergebnis[dok]!.erste.append(zeile) }
                }
            }
            blaetter[m] = ergebnis
            return ergebnis
        }

        func menge(_ a: Suchausdruck) throws -> Set<Int64> {
            switch a {
            case .muster(let m): return Set(try blatt(m).keys)
            case .oder(let teile): return try teile.reduce(into: Set()) { $0.formUnion(try menge($1)) }
            case .nicht(let innen):
                if saemtliche == nil {
                    var s = Set<Int64>()
                    try db.jede("SELECT id FROM dokumente") { s.insert($0.zahl(0)) }
                    saemtliche = s
                }
                return saemtliche!.subtracting(try menge(innen))
            case .und(let teile):
                var ergebnis: Set<Int64>?
                for t in teile {
                    if case .nicht = t { continue }
                    let s = try menge(t)
                    ergebnis = ergebnis?.intersection(s) ?? s
                    if ergebnis!.isEmpty { return [] }
                }
                for case .nicht(let innen) in teile {
                    if ergebnis == nil { ergebnis = try menge(.nicht(innen)) } else { ergebnis!.subtract(try menge(innen)) }
                }
                return ergebnis ?? []
            }
        }

        let treffer = try menge(ausdruck)
        guard !treffer.isEmpty else { return Suchergebnis(unvollstaendig: unvollstaendig) }
        for m in Set(ausdruck.gesucht) {
            guard let b = blaetter[m] else { continue }
            let seltenheit = log(1 + alle / Double(b.count + 1)) + 0.1
            for (dok, x) in b where treffer.contains(dok) {
                punkte[dok, default: 0] += seltenheit * ((x.imNamen ? 3 : 0) + (x.seiten > 0 ? 1 + log(Double(x.seiten)) * 0.4 : 0))
            }
        }

        var ergebnis = Suchergebnis(unvollstaendig: unvollstaendig)
        ergebnis.treffer.reserveCapacity(treffer.count)
        let jetzt = Date().timeIntervalSince1970
        let (bedingung, werte) = filterbedingung(anfrage.filter)
        let sortiertext = anfrage.sortierung == .name ? "name" : anfrage.sortierung == .ort ? "pfad" : "''"
        func aufnehmen(_ z: SQLite.Zeile) {
            let dok = z.zahl(0)
            guard treffer.contains(dok) else { return }
            // Seiten, auf denen mehrere Suchwörter stehen, zuerst.
            var seiten: [Int64: Int] = [:]
            var zahl = 0, imNamen = false
            for b in blaetter.values {
                guard let x = b[dok] else { continue }
                zahl = max(zahl, x.seiten)
                imNamen = imNamen || x.imNamen
                for s in x.erste { seiten[s, default: 0] += 1 }
            }
            let geaendert = z.komma(1)
            // Neueres liegt bei Gleichstand vorn, drängt sich aber nicht vor.
            let frische = 0.3 / (1 + max(0, jetzt - geaendert) / (365 * 86400))
            ergebnis.treffer.append(Rohtreffer(
                quelle: index.quelle, dok: dok, punkte: (punkte[dok] ?? 0) + frische, imNamen: imNamen, seitenzahl: zahl,
                seiten: seiten.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map(\.key),
                geaendert: geaendert, sortiertext: Textfaltung.indextext(z.text(2))))
        }
        let spalten = "SELECT id, geaendert, \(sortiertext) FROM dokumente"
        if treffer.count < 5000 {
            for t in treffer { try db.jede(spalten + " WHERE id=?" + bedingung, [t] + werte, aufnehmen) }
        } else {
            try db.jede(spalten + " WHERE 1" + bedingung, werte, aufnehmen)
        }
        return ergebnis
    }

    private static func filterbedingung(_ f: Suchfilter) -> (String, [AlsWert]) {
        var sql = ""
        var werte: [AlsWert] = []
        func dazu(_ s: String, _ w: AlsWert) { sql += " AND " + s; werte.append(w) }
        if !f.ordner.isEmpty {
            // Vergleich ganzer Pfadteile: „Steuer“ trifft „Steuerberater“ nicht.
            sql += " AND substr(pfad, 1, ?) = ?"
            werte += [f.ordner.unicodeScalars.count + 1, f.ordner + "/"]
        }
        if !f.gruppen.isEmpty {
            let endungen = f.gruppen.flatMap(\.endungen)
            sql += " AND endung IN (" + endungen.map { _ in "?" }.joined(separator: ",") + ")"
            werte += endungen
        }
        if let d = f.geaendertVon { dazu("geaendert >= ?", d.timeIntervalSince1970) }
        if let d = f.geaendertBis { dazu("geaendert < ?", d.timeIntervalSince1970) }
        if let d = f.erstelltVon { dazu("erstellt >= ?", d.timeIntervalSince1970) }
        if let d = f.erstelltBis { dazu("erstellt < ?", d.timeIntervalSince1970) }
        if let b = f.mindestensBytes { dazu("groesse >= ?", b) }
        if let b = f.hoechstensBytes { dazu("groesse <= ?", b) }
        if f.nurOCR { sql += " AND ocr > 0" }
        return (sql, werte)
    }

    /// Übersetzt ein Muster in die Sprache von FTS5.
    ///
    /// FTS5 findet von sich aus nur ganze Wörter und Wortanfänge. Für die
    /// Teilwortsuche werden erst in `woerter` alle Wörter gesucht, die das
    /// Gesuchte ENTHALTEN, und dann nach genau diesen gefragt — vollständig
    /// und ohne einen vielfach größeren Trigramm-Index.
    private static func ftsAnfrage(_ m: Suchmuster, _ a: Suchanfrage, _ db: SQLite) throws -> (String?, Bool) {
        let folge = "\"" + m.woerter.joined(separator: " ") + "\""
        if m.exakt { return (folge, true) }
        let grundform = a.vergleich == .ganzesWort ? folge : folge + "*"
        guard m.woerter.count == 1, let wort = m.woerter.first else { return (grundform, true) }
        var formen: [String] = []
        var voll = true
        if a.vergleich == .teilwort, wort.utf8.count >= 3 {
            try db.jede("SELECT wort FROM woerter WHERE instr(wort, ?) > 1 LIMIT ?", [wort, hoechstensFormen + 1]) {
                formen.append($0.text(0))
            }
            if formen.count > hoechstensFormen { voll = false; formen.removeLast() }
        }
        let grenze = Aehnlichkeit.erlaubt(wort.utf8.count)
        if a.unscharf, grenze > 0 {
            let gesucht = Array(wort.utf8)
            try db.jede("SELECT wort FROM woerter WHERE length(wort) BETWEEN ? AND ?",
                        [gesucht.count - grenze, gesucht.count + grenze]) {
                let w = $0.text(0)
                if formen.count < hoechstensFormen, w != wort, Aehnlichkeit.aehnlich(gesucht, Array(w.utf8), grenze: grenze) {
                    formen.append(w)
                }
            }
        }
        return (([grundform] + formen.map { "\"\($0)\"" }).joined(separator: " OR "), voll)
    }

    // MARK: Zweite Stufe — Texte für die sichtbaren Treffer

    static func ausarbeiten(_ roh: ArraySlice<Rohtreffer>, _ anfrage: Suchanfrage, in indexe: [Indexdatenbank]) throws -> [Treffer] {
        let nach = Dictionary(uniqueKeysWithValues: indexe.map { ($0.quelle, $0) })
        let markierer = Markierer(anfrage)
        return try roh.compactMap { r in
            guard let index = nach[r.quelle], let d = try index.dokument(r.dok) else { return nil }
            var stelle: Fundstelle?
            for seite in r.seiten.prefix(3) where stelle == nil {
                try index.leser.jede("SELECT art, nummer, titel, text, ocr FROM stellen WHERE id=?", [seite]) {
                    guard let (s, n) = markierer.ausschnitt($0.text(3)) else { return }
                    stelle = Fundstelle(art: $0.ganz(0), nummer: $0.ganz(1), titel: $0.text(2), ocr: $0.zahl(4) != 0,
                                        schnipsel: s, anzahl: n)
                }
            }
            return Treffer(dokument: d, name: markierer.zerlegt(d.name), fundstelle: stelle, seitenzahl: r.seitenzahl)
        }
    }

    /// Alle Fundstellen eines Dokuments (für die Vorschau).
    static func fundstellen(_ d: Dokument, _ anfrage: Suchanfrage, in index: Indexdatenbank) throws -> [Fundstelle] {
        let markierer = Markierer(anfrage)
        guard !markierer.muster.isEmpty else { return [] }
        return try index.stellen(d.id).compactMap { s in
            markierer.ausschnitt(s.text).map {
                Fundstelle(art: s.art.rawValue, nummer: s.nummer, titel: s.titel, ocr: s.ocr, schnipsel: $0.schnipsel, anzahl: $0.anzahl)
            }
        }
    }
}

extension Markierer {
    init(muster: [Suchmuster], vergleich: Wortvergleich, unscharf: Bool, grossKlein: Bool) {
        self.muster = muster
        self.vergleich = vergleich
        self.unscharf = unscharf
        self.grossKlein = grossKlein
    }
}
