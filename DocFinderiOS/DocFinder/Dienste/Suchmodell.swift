import Foundation
import Observation

struct GespeicherteSuche: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var anfrage: Suchanfrage
}

/// Ein gemerktes Dokument — über den Pfad, damit es einen Neuaufbau des
/// Index übersteht.
struct Gemerkt: Codable, Identifiable, Hashable {
    var quelle: String
    var pfad: String
    var id: String { quelle + "/" + pfad }
}

/// Zustand der Suche: Eingabe, Treffer, Verlauf, gespeicherte Suchen.
@MainActor @Observable
final class Suchmodell {
    var anfrage = Suchanfrage() { didSet { if anfrage != oldValue { suchen() } } }
    private(set) var treffer: [Treffer] = []
    private(set) var gesamt = 0
    private(set) var laeuft = false
    private(set) var unvollstaendig = false
    private(set) var fehler: String?
    private(set) var verlauf: [String] = Zentrale.laden("verlauf") ?? []
    private(set) var gespeichert: [GespeicherteSuche] = Zentrale.laden("gespeichert") ?? []
    private(set) var gemerkt: [Gemerkt] = Zentrale.laden("gemerkt") ?? []

    @ObservationIgnored private weak var zentrale: Zentrale?
    @ObservationIgnored private var roh: [Rohtreffer] = []
    @ObservationIgnored private var aufgabe: Task<Void, Never>?
    nonisolated private static let seite = 60

    init(_ zentrale: Zentrale) { self.zentrale = zentrale }

    var leer: Bool { anfrage.text.allSatisfy(\.isWhitespace) }
    var weitere: Bool { treffer.count < roh.count }

    /// `sofort` überspringt die kurze Wartezeit beim Tippen.
    func suchen(sofort: Bool = false) {
        aufgabe?.cancel()
        guard !leer, let zentrale else {
            treffer = []; roh = []; gesamt = 0; laeuft = false; fehler = nil; unvollstaendig = false
            return
        }
        let anfrage = anfrage
        laeuft = true
        aufgabe = Task {
            if !sofort { try? await Task.sleep(for: .milliseconds(220)) }
            if Task.isCancelled { return }
            let indexe = zentrale.suchbereite
            let arbeit = Task.detached(priority: .userInitiated) {
                let e = try await Suche.suchen(anfrage, in: indexe)
                try Task.checkCancellation()
                return (e, try Suche.ausarbeiten(e.treffer.prefix(Self.seite), anfrage, in: indexe))
            }
            do {
                let (e, liste) = try await withTaskCancellationHandler { try await arbeit.value } onCancel: { arbeit.cancel() }
                if Task.isCancelled { return }
                roh = e.treffer; treffer = liste; gesamt = e.treffer.count; unvollstaendig = e.unvollstaendig; fehler = nil
            } catch {
                if Task.isCancelled { return }
                if !(error is CancellationError) { fehler = error.localizedDescription }
            }
            laeuft = false
        }
    }

    func mehrLaden() {
        guard weitere, !laeuft, let zentrale else { return }
        laeuft = true
        let stueck = roh[treffer.count..<min(roh.count, treffer.count + Self.seite)], anfrage = anfrage, indexe = zentrale.suchbereite
        aufgabe = Task {
            let liste = await Task.detached { (try? Suche.ausarbeiten(stueck, anfrage, in: indexe)) ?? [] }.value
            if Task.isCancelled { return }
            if liste.isEmpty { roh = Array(roh.prefix(treffer.count)) } else { treffer += liste }
            laeuft = false
        }
    }

    // MARK: Verlauf, gespeicherte Suchen, Merkliste

    func inVerlauf() {
        let t = anfrage.text.trimmingCharacters(in: .whitespaces)
        guard t.count > 1 else { return }
        verlauf.removeAll { $0.caseInsensitiveCompare(t) == .orderedSame }
        verlauf.insert(t, at: 0)
        verlauf = Array(verlauf.prefix(30))
        Zentrale.sichern("verlauf", verlauf)
    }
    func verlaufLoeschen() { verlauf = []; Zentrale.sichern("verlauf", verlauf) }

    func speichern(als name: String) {
        gespeichert.append(GespeicherteSuche(name: name, anfrage: anfrage))
        Zentrale.sichern("gespeichert", gespeichert)
    }
    func loeschen(_ s: GespeicherteSuche) {
        gespeichert.removeAll { $0.id == s.id }
        Zentrale.sichern("gespeichert", gespeichert)
    }

    func istGemerkt(_ d: Dokument) -> Bool { gemerkt.contains { $0.quelle == d.quelle && $0.pfad == d.pfad } }
    func merken(_ d: Dokument) {
        if istGemerkt(d) { gemerkt.removeAll { $0.quelle == d.quelle && $0.pfad == d.pfad } }
        else { gemerkt.insert(Gemerkt(quelle: d.quelle, pfad: d.pfad), at: 0) }
        Zentrale.sichern("gemerkt", gemerkt)
    }

    func gemerkteDokumente() async -> [Treffer] {
        guard let zentrale else { return [] }
        let nach = Dictionary(uniqueKeysWithValues: zentrale.suchbereite.map { ($0.quelle, $0) }), liste = gemerkt
        return await Task.detached {
            liste.compactMap { g in
                guard let i = nach[g.quelle], let id = try? i.leser.zahl("SELECT id FROM dokumente WHERE pfad=?", g.pfad),
                      let d = try? i.dokument(id) else { return nil }
                return Treffer(dokument: d, name: [Schnipsel(text: d.name, treffer: false)], fundstelle: nil, seitenzahl: 0)
            }
        }.value
    }
}
