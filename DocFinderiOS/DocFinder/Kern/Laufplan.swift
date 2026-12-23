import Foundation
import Observation

/// Welche Quelle ist wann dran? Es läuft immer nur eine: Mehrere
/// gleichzeitig brächten nichts als Gedränge auf Platte, Netz und Prozessor.
@MainActor @Observable
final class Laufplan {
    private(set) var wartend: [String] = []
    private(set) var laufend: String?

    /// Die vom Benutzer festgelegte Folge — sie entscheidet, wer als Nächstes kommt.
    @ObservationIgnored var reihenfolge: () -> [String] = { [] }
    @ObservationIgnored var arbeit: (String) async -> Void = { _ in }
    @ObservationIgnored var beschaeftigt: (Bool) -> Void = { _ in }
    @ObservationIgnored private var aufgabe: Task<Void, Never>?

    /// Die laufende Quelle wurde unterbrochen und beendet nur noch ihre Datei.
    var wechselt: Bool { laufend.map(wartend.contains) ?? false }

    @discardableResult
    func einreihen(_ id: String) -> Bool {
        guard laufend != id, !wartend.contains(id) else { return false }
        wartend.append(id)
        weiter()
        return true
    }

    /// Unterbricht, was gerade läuft, und stellt es wieder an. Der Aufrufer
    /// setzt `id` vorher an die Spitze der Reihenfolge.
    func vorziehen(_ id: String) {
        if laufend != id, !wartend.contains(id) { wartend.append(id) }
        if let alt = laufend, alt != id {
            if !wartend.contains(alt) { wartend.append(alt) }
            aufgabe?.cancel()
        }
        weiter()
    }

    func anhalten(_ id: String) {
        wartend.removeAll { $0 == id }
        if laufend == id { aufgabe?.cancel() }
    }
    func allesAnhalten() { wartend = []; aufgabe?.cancel() }

    /// Wartet, bis ein angehaltener Lauf wirklich zu Ende ist.
    func auslaufen(_ id: String) async { if laufend == id { await aufgabe?.value } }

    private func naechste() -> String {
        let id = reihenfolge().first(where: wartend.contains) ?? wartend[0]
        wartend.removeAll { $0 == id }
        return id
    }

    private func weiter() {
        guard aufgabe == nil, !wartend.isEmpty else { return }
        aufgabe = Task {
            beschaeftigt(true)
            while !wartend.isEmpty, !Task.isCancelled {
                let id = naechste()
                laufend = id
                await arbeit(id)
                laufend = nil
            }
            beschaeftigt(false)
            aufgabe = nil
            weiter()
        }
    }
}
