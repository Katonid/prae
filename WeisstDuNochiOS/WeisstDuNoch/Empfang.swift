import CloudKit
import SwiftUI
import WidgetKit

/// Zeigt die abgeholten Tage. Der Verteiler benutzt sie auch als Vorschau.
@MainActor @Observable
final class Empfang {
    enum Zustand: Equatable { case laedt, bereit, keineEinladung, fehler(String) }

    let ablage: Ablage
    private let vorschau: (any Quelle)?
    private(set) var zustand = Zustand.laedt
    private(set) var person: Person?
    private(set) var blaetter: [Kalendertag: Tagesblatt] = [:]
    private(set) var heute = Kalendertag(.now)
    private(set) var tag = Kalendertag(.now)
    /// Zählt mit jedem angekommenen Foto, damit wartende Kacheln neu nachsehen.
    private(set) var stand = 0
    @ObservationIgnored private var arbeit: Task<Void, Never>?

    init(vorschau: (id: String, wolke: any Quelle)? = nil) {
        self.vorschau = vorschau?.wolke
        ablage = Ablage(vorschau.map { "Vorschau-" + $0.id } ?? "Empfang")
        lies()
    }

    var kannZurueck: Bool { tag.nr > heute.nr - Fenster.zurueck }
    var istHeute: Bool { tag == heute }
    func gehe(um tage: Int) {
        let neu = tag.verschoben(um: tage)
        if neu.nr <= heute.nr, neu.nr >= heute.nr - Fenster.zurueck { tag = neu }
    }
    func geheZuHeute() { tag = heute }

    private func lies() {
        let neu = Kalendertag(.now)
        if neu != heute { heute = neu; tag = neu }
        person = ablage.lies(Person.self, Namen.person)
        // Nur was das Fenster erlaubt, auch wenn noch anderes auf dem Gerät läge.
        blaetter = Dictionary(uniqueKeysWithValues: Fenster.sichtbar(heute).compactMap { t in ablage.blatt(t).map { (t, $0) } })
        stand += 1
    }

    /// Beim Start, bei jeder Rückkehr in die App und um Mitternacht.
    func aktualisiere() {
        lies()
        guard arbeit == nil else { return }
        arbeit = Task {
            defer { arbeit = nil }
            do {
                let holer: Abholer
                if let vorschau {
                    holer = Abholer(wolke: vorschau, ablage: ablage)
                } else if let e = try await Abholer.empfang() {
                    holer = e
                } else {
                    // Freigabe beendet oder nie angenommen: nichts zurücklassen.
                    ablage.leere()
                    lies()
                    zustand = .keineEinladung
                    return
                }
                try await holer.hole { await self.lies() }
                lies()
                zustand = .bereit
                WidgetCenter.shared.reloadAllTimelines()
            } catch is CancellationError {
            } catch { zustand = .fehler(Fehlertext.von(error)) }
        }
    }
}
