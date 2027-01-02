import Foundation

/// Holt von einem Konto die Kopfzeilen aller Mails und hält sie aktuell.
struct Abgleich: Sendable {
    var konto: Konto
    var passwort: String
    var speicher: Postspeicher
    var eigene: Set<String>
    var mitPapierkorb = false
    /// Nur der Posteingang: im Hintergrund, wo iOS wenige Sekunden lässt.
    var nurEingang = false

    struct Fortschritt: Sendable { var ordner: String; var fertig: Int; var gesamt: Int }

    private static let felder = "INTERNALDATE BODY.PEEK[HEADER.FIELDS (FROM SENDER REPLY-TO TO CC BCC SUBJECT DATE MESSAGE-ID REFERENCES IN-REPLY-TO)]"
    private static let paket = 250

    /// Welche Ordner zählen. Gibt es „Alle Nachrichten“ (Google), steht dort
    /// schon alles; „Gesendet“ kommt dazu, um Alias-Absender zu erkennen.
    static func auswahl(_ alle: [IMAPOrdner], mitPapierkorb: Bool) -> [IMAPOrdner] {
        // Ein gelöschter Ordner liegt als Unterordner im Papierkorb.
        let koerbe = alle.filter { $0.art == .papierkorb }.map { $0.roh + $0.trenner }
        let alle = alle.map { o in var o = o; if o.art == .sonst, koerbe.contains(where: o.roh.hasPrefix) { o.art = .papierkorb }; return o }
        let hatAlle = alle.contains { $0.art == .alle }
        let rang: [IMAPOrdner.Art: Int] = [.eingang: 0, .gesendet: 1, .alle: 2, .sonst: 3, .papierkorb: 4]
        return alle.filter { o in
            switch o.art {
            case .spam, .entwuerfe: false
            case .papierkorb: mitPapierkorb
            case .eingang, .sonst: !hatAlle
            case .alle, .gesendet: true
            }
        }.sorted { (rang[$0.art] ?? 9, $0.name) < (rang[$1.art] ?? 9, $1.name) }
    }

    /// `meldung` kommt nach jedem Paket; bis dahin ist alles gespeichert.
    func lauf(meldung: @Sendable (Fortschritt) async -> Void) async throws {
        let v = try await IMAPVerbindung.anmelden(konto, passwort: passwort)
        defer { v.schliessen() }
        let ordner = Self.auswahl(try await v.ordner(), mitPapierkorb: mitPapierkorb).filter { !nurEingang || $0.art == .eingang || $0.art == .alle }
        // Eine leere Liste ist eine Störung, kein gelöschtes Postfach.
        guard !ordner.isEmpty else { throw Mailfehler.unverstanden("keine Ordner") }
        if !nurEingang { try speicher.behalte(konto: konto.id, ordner: Set(ordner.map(\.roh))) }
        for o in ordner {
            try Task.checkCancellation()
            let stand: Ordnerstand
            do { stand = try await v.oeffnen(o.roh) }
            // Einzelne gesperrte Ordner (Freigaben) halten den Rest nicht auf.
            catch Mailfehler.abgelehnt where o.art == .sonst { continue }
            let da = try speicher.ordner(konto: konto.id, o)
            if da.gueltigkeit != stand.gueltigkeit {
                // Der Server hat neu nummeriert: Alle alten Nummern sind wertlos.
                try speicher.ordnerLeeren(da.id)
                try speicher.gueltigkeit(da.id, stand.gueltigkeit)
            } else if stand.naechste > 0, da.naechste == stand.naechste, da.anzahl == stand.anzahl { continue }

            let dort = Set(stand.anzahl == 0 ? [] : try await v.alleNummern())
            if dort.isEmpty, stand.anzahl > 0 { throw Mailfehler.unverstanden("keine Nummern in \(o.name)") }
            let hier = try speicher.nummern(da.id)
            try speicher.entfernen(da.id, hier.subtracting(dort))
            // Neueste zuerst: Nach Sekunden ist schon etwas Brauchbares da.
            let fehlen = dort.subtracting(hier).sorted(by: >)
            var fertig = 0
            while fertig < fehlen.count {
                try Task.checkCancellation()
                let teil = Array(fehlen[fertig..<min(fertig + Self.paket, fehlen.count)])
                let antwort = try await v.holen(teil, Self.felder)
                try speicher.aufnehmen(ordner: da.id, gesendet: o.art == .gesendet, eigene: eigene, antwort.compactMap { n, f in
                    guard let k = f.first(where: { $0.key.hasPrefix("BODY[HEADER") })?.value.bytes else { return nil }
                    return (n, Kopf(k), f["INTERNALDATE"]?.string.flatMap(Kopf.datum))
                })
                fertig += teil.count
                await meldung(Fortschritt(ordner: o.name, fertig: fertig, gesamt: fehlen.count))
            }
            try speicher.ordnerstand(da.id, stand)
        }
        try speicher.eigeneZuordnen(eigene)
        await v.abmelden()
    }
}

/// Holt Texte und Anhänge eines Kontos. Hält die Verbindung offen und
/// arbeitet Anfragen nacheinander ab.
actor Textlader {
    private let konto: Konto
    private let passwort: String
    private var verbindung: IMAPVerbindung?
    private var besetzt = false
    private var wartende: [CheckedContinuation<Void, Never>] = []

    init(konto: Konto, passwort: String) { self.konto = konto; self.passwort = passwort }

    /// Ein Actor allein genügt nicht: An jedem `await` könnte sich eine
    /// zweite Anfrage in dasselbe IMAP-Gespräch drängen.
    private func allein<T: Sendable>(_ arbeit: (IMAPVerbindung) async throws -> T) async throws -> T {
        if besetzt { await withCheckedContinuation { wartende.append($0) } } else { besetzt = true }
        defer { if wartende.isEmpty { besetzt = false } else { wartende.removeFirst().resume() } }
        for versuch in 0... {
            try Task.checkCancellation()
            let frisch = verbindung == nil
            do {
                let v: IMAPVerbindung
                if let da = verbindung { v = da } else { v = try await .anmelden(konto, passwort: passwort); verbindung = v }
                return try await arbeit(v)
            } catch {
                if case Mailfehler.abgelehnt = error { throw error }
                verbindung?.schliessen(); verbindung = nil
                // Server trennen nach ein paar ruhigen Minuten: einmal neu.
                if frisch || versuch > 0 || error is CancellationError { throw error }
            }
        }
        throw Mailfehler.zeit
    }

    func schliessen() { verbindung?.schliessen(); verbindung = nil }

    private func waehlen(_ v: IMAPVerbindung, _ ordner: String) async throws { if v.offen != ordner { _ = try await v.oeffnen(ordner) } }

    /// Texte mehrerer Mails EINES Ordners, ohne die Anhänge zu laden.
    func texte(ordner: String, nummern: [Int]) async throws -> [Int: (String, Mailaufbau)] {
        try await allein { v in
            try await waehlen(v, ordner)
            var aufbau: [Int: Mailaufbau] = [:], texte: [Int: [String: String]] = [:]
            for (n, f) in try await v.holen(nummern, "BODYSTRUCTURE") { if let k = f["BODYSTRUCTURE"] { aufbau[n] = Mailaufbau(k) } }

            func laden(_ wahl: (Int, Mailaufbau) -> [Mailteil]) async throws {
                // Mails mit gleichem Aufbau gemeinsam anfordern.
                var nachPfad: [String: [Int: Mailteil]] = [:]
                for (n, a) in aufbau { for t in wahl(n, a) { nachPfad[t.pfad, default: [:]][n] = t } }
                for (pfad, mails) in nachPfad {
                    for (n, f) in try await v.holen(Array(mails.keys), "BODY.PEEK[\(pfad)]") {
                        guard let t = mails[n], let b = f["BODY[\(pfad)]"]?.bytes else { continue }
                        let s = Kodierung.text(Kodierung.auspacken(b, t.kodierung), zeichensatz: t.zeichensatz)
                        texte[n, default: [:]][pfad] = t.art == "text/html" ? HTMLText.text(s) : s.replacingOccurrences(of: "\r\n", with: "\n")
                    }
                }
            }
            func fertig(_ n: Int, _ teile: [Mailteil]) -> String {
                teile.compactMap { texte[n]?[$0.pfad] }.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
            try await laden { $1.lesbar }
            // Leerer Klartextteil, aber HTML mit Inhalt (kommt vor).
            try await laden { n, a in fertig(n, a.lesbar).isEmpty && a.original != a.lesbar ? a.original : [] }
            var aus: [Int: (String, Mailaufbau)] = [:]
            for (n, a) in aufbau {
                let t = fertig(n, a.lesbar)
                aus[n] = (String((t.isEmpty ? fertig(n, a.original) : t).prefix(400_000)), a)
            }
            return aus
        }
    }

    func teil(ordner: String, nummer: Int, _ t: Mailteil) async throws -> Data {
        try await allein { v in
            try await waehlen(v, ordner)
            let f = try await v.holen([nummer], "BODY.PEEK[\(t.pfad)]")
            guard let b = f[nummer]?["BODY[\(t.pfad)]"]?.bytes else { throw Mailfehler.abgelehnt("Die Mail liegt nicht mehr dort.") }
            return Data(Kodierung.auspacken(b, t.kodierung))
        }
    }

    /// Welche dieser Mails schon gelesen sind, auch auf anderen Geräten.
    func gelesen(ordner: String, nummern: [Int]) async throws -> Set<Int> {
        try await allein { v in
            try await waehlen(v, ordner)
            return Set(try await v.holen(nummern, "FLAGS").filter { $0.value["FLAGS"]?.liste?.contains { $0.string?.lowercased() == "\\seen" } == true }.keys)
        }
    }

    func zurueckholen(_ nummer: Int, aus korb: String, gueltigkeit: Int, nach ziel: String) async throws {
        try await allein { try await $0.zurueckholen(nummer, aus: korb, gueltigkeit: gueltigkeit, nach: ziel) }
    }

    func ablegen(_ mail: Data, in ordner: String) async throws { try await allein { try await $0.ablegen(mail, in: ordner) } }
}
