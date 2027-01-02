import Foundation
import Observation

/// Eine Mail im Verlauf, mit abgetrenntem Zitat.
struct Eintrag: Identifiable, Hashable, Sendable {
    var mail: Mailzeile
    var neu: String
    var zitat: String
    var id: Int64 { mail.id }

    init(_ m: Mailzeile) {
        mail = m
        (neu, zitat) = Zitat.trennen(m.text ?? "", betreff: m.betreff)
    }
}

@MainActor @Observable
final class Verlaufsmodell {
    enum Richtung: String, CaseIterable, Identifiable { case alle, erhalten, gesendet; var id: String { rawValue } }

    private(set) var alle: [Eintrag] = []
    private(set) var sichtbar: [Tag] = []
    private(set) var treffer = 0
    private(set) var geladen = false
    /// Texte, die noch vom Server kommen.
    private(set) var ausstehend = 0
    private(set) var fehler: String?
    var suche = "" { didSet { if suche != oldValue { filtern(warten: true) } } }
    var richtung = Richtung.alle { didSet { filtern() } }
    var konto: String? { didSet { filtern() } }
    var nurAnhang = false { didSet { filtern() } }
    var nurPapierkorb = false { didSet { filtern() } }
    var imPapierkorb: Int { alle.lazy.filter(\.mail.imPapierkorb).count }
    /// Nur die Mails dieses Threads.
    var thema: String? { didSet { if thema != oldValue { filtern() } } }
    private(set) var kennungen: Set<String> = []
    /// Threads, von denen hier mindestens eine Mail liegt.
    var themen: [Thema] { zentrale.themen.filter { !$0.kennungen.isDisjoint(with: kennungen) } }
    var inZitaten = false { didSet { filtern() } }
    var neuesteZuerst = UserDefaults.standard.bool(forKey: "neuesteZuerst") {
        didSet { UserDefaults.standard.set(neuesteZuerst, forKey: "neuesteZuerst"); filtern() }
    }

    struct Tag: Identifiable, Sendable { var id: Date; var mails: [Eintrag] }

    var gefiltert: Bool { richtung != .alle || konto != nil || nurAnhang || nurPapierkorb }
    var suchwoerter: [String] { Self.woerter(suche) }
    nonisolated static func woerter(_ s: String) -> [String] { s.split(whereSeparator: \.isWhitespace).map(String.init) }

    private let zentrale: Zentrale
    private var adressen: [String] = []
    private var filterauftrag: Task<Void, Never>?
    private var ladeauftrag: Task<Void, Never>?

    init(_ z: Zentrale) { zentrale = z }

    func zeigen(_ a: [String]) async {
        let a = a.sorted()
        if a != adressen {
            ladeauftrag?.cancel(); ladeauftrag = nil
            adressen = a; alle = []; sichtbar = []; treffer = 0; geladen = false; ausstehend = 0; fehler = nil; konto = nil; nurPapierkorb = false; thema = nil; kennungen = []
        }
        await lesen()
        if ladeauftrag == nil { texteHolen() }
    }

    func erneutVersuchen() { fehler = nil; texteHolen() }

    private func lesen() async {
        guard let speicher = zentrale.speicher else { return }
        let a = adressen, bekannt = Dictionary(alle.map { ($0.id, $0) }, uniquingKeysWith: { $1 })
        let neu = await Task.detached { () -> [Eintrag]? in
            // Unverändertes übernehmen, statt jedes Zitat neu zu suchen.
            (try? speicher.verlauf(a))?.map { m in bekannt[m.id].flatMap { $0.mail == m ? $0 : nil } ?? Eintrag(m) }
        }.value
        guard a == adressen, let neu else { return }
        alle = neu
        kennungen = Set(neu.map(\.mail.kennung))
        geladen = true
        await anwenden()
    }

    /// Holt fehlende Texte, die neuesten zuerst.
    private func texteHolen() {
        guard let speicher = zentrale.speicher else { return }
        let fehlen = alle.filter { $0.mail.text == nil }.map(\.mail).reversed()
        ausstehend = fehlen.count
        guard !fehlen.isEmpty else { return }
        ladeauftrag = Task {
            var gescheitert: String?
            for (ort, mails) in Dictionary(grouping: fehlen, by: { [$0.konto, $0.ordner] }) {
                do {
                    let lader = try zentrale.lader(ort[0])
                    var i = 0
                    while i < mails.count {
                        let teil = Array(mails[i..<min(i + 30, mails.count)])
                        let texte = try await lader.texte(ordner: ort[1], nummern: teil.map(\.nummer))
                        if Task.isCancelled { return }
                        var neu: [Int64: Eintrag] = [:]
                        for m in teil {
                            guard let (t, a) = texte[m.nummer] else { continue }
                            try speicher.textAblegen(m.id, text: t, aufbau: a)
                            var n = m; n.text = t; n.aufbau = a
                            neu[m.id] = Eintrag(n)
                        }
                        alle = alle.map { neu[$0.id] ?? $0 }
                        ausstehend -= teil.count
                        i += teil.count
                        await anwenden()
                    }
                } catch {
                    if Task.isCancelled { return }
                    gescheitert = error.localizedDescription
                }
            }
            if Task.isCancelled { return }
            fehler = gescheitert
            ausstehend = 0
            ladeauftrag = nil
        }
    }

    /// Nach jeder Änderung an den Threads, auch von einem anderen Gerät.
    func themenGeaendert() {
        if let thema, !themen.contains(where: { $0.id == thema }) { self.thema = nil } else { filtern() }
    }

    private func filtern(warten: Bool = false) {
        filterauftrag?.cancel()
        filterauftrag = Task {
            if warten { try? await Task.sleep(for: .milliseconds(200)) }
            if !Task.isCancelled { await anwenden() }
        }
    }

    private func anwenden() async {
        let nur = thema, drin = nur.flatMap { id in zentrale.themen.first { $0.id == id }?.kennungen }
        let (alle, w, r, k, anhang, korb, zitate, neueste) = (alle, suchwoerter, richtung, konto, nurAnhang, nurPapierkorb, inZitaten, neuesteZuerst)
        let (tage, n) = await Task.detached { () -> ([Tag], Int) in
            let passend = alle.filter { e in
                if r != .alle, (r == .gesendet) != e.mail.vonMir { return false }
                if let k, e.mail.konto != k { return false }
                if let drin, !drin.contains(e.mail.kennung) { return false }
                if korb, !e.mail.imPapierkorb { return false }
                if anhang, e.mail.aufbau.anhaenge.isEmpty { return false }
                return w.allSatisfy { wort in
                    e.mail.betreff.localizedStandardContains(wort) || e.neu.localizedStandardContains(wort)
                        || e.mail.aufbau.anhaenge.contains { $0.titel.localizedStandardContains(wort) }
                        || (zitate && e.zitat.localizedStandardContains(wort))
                }
            }
            var tage: [Tag] = []
            for e in neueste ? passend.reversed() : passend {
                let t = Calendar.current.startOfDay(for: e.mail.datum)
                if tage.last?.id == t { tage[tage.count - 1].mails.append(e) } else { tage.append(Tag(id: t, mails: [e])) }
            }
            return (tage, passend.count)
        }.value
        // Inzwischen könnte sich der Filter geändert haben.
        guard nur == thema, w == suchwoerter, r == richtung, k == konto, anhang == nurAnhang, korb == nurPapierkorb, zitate == inZitaten, neueste == neuesteZuerst else { return }
        sichtbar = tage
        treffer = n
    }
}
