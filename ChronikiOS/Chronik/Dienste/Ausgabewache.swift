import UIKit

// DIE APP BLEIBT WACH, SOLANGE EIN PDF ENTSTEHT (ab 1.0.78).
//
// Befund des Nutzers 12/2026 mit 1.0.77, zweimal hintereinander: „Seite
// 132 von 392" und „Seite 177 von 392", beide Male bei rund 4490 MB
// freiem Speicher zu Beginn der Seite — „es hängt nicht an dieser
// einzelnen Seite, sondern offenbar an noch etwas anderem". Ein Speicher,
// der nicht sinkt, und eine Seite, die wechselt, passen nicht zu einem
// Fehler im Zeichnen. Sie passen zu iOS: Ein Buch mit fast 400 Seiten
// braucht Minuten. Sperrt sich der Bildschirm in der Zeit oder wechselt
// der Mensch kurz in eine andere App, hält iOS diese nach wenigen
// Sekunden an und beendet sie, sobald Speicher gebraucht wird — für den
// Menschen davor sieht das aus wie ein Absturz, und die Spur steht auf
// der zuletzt begonnenen Seite. **Aus den beiden Befunden geschlossen,
// nicht gemessen.**
//
// Deshalb, für die Dauer der Ausgabe:
// - keine automatische Bildschirmsperre (`isIdleTimerDisabled`),
// - um Hintergrundzeit gebeten (iOS gewährt etwa 30 Sekunden — genug für
//   einen kurzen Blick in eine andere App, nicht für das ganze Buch),
// - und der Wechsel in den Hintergrund wird in die Absturzspur
//   geschrieben. Steht dort beim nächsten Befund „im Hintergrund seit …",
//   ist die Frage beantwortet; steht es NICHT dort, liegt es woanders.
@MainActor
final class Ausgabewache {
    private var aufgabe: UIBackgroundTaskIdentifier = .invalid
    private var beobachter: [NSObjectProtocol] = []

    init() {
        UIApplication.shared.isIdleTimerDisabled = true
        aufgabe = UIApplication.shared.beginBackgroundTask(withName: "PDF schreiben") { [weak self] in
            Buchausgabe.spur("iOS beendet die Hintergrundzeit \u{2014} die App wird angehalten")
            MainActor.assumeIsolated { self?.aufgabeBeenden() }
        }
        let zentrale = NotificationCenter.default
        beobachter.append(zentrale.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { _ in
            Buchausgabe.imHintergrundSeit = Date()
            Buchausgabe.spur("App ist in den Hintergrund gewechselt")
        })
        beobachter.append(zentrale.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { _ in
            Buchausgabe.imHintergrundSeit = nil
        })
    }

    func beenden() {
        UIApplication.shared.isIdleTimerDisabled = false
        for eintrag in beobachter { NotificationCenter.default.removeObserver(eintrag) }
        beobachter = []
        Buchausgabe.imHintergrundSeit = nil
        aufgabeBeenden()
    }

    private func aufgabeBeenden() {
        guard aufgabe != .invalid else { return }
        UIApplication.shared.endBackgroundTask(aufgabe)
        aufgabe = .invalid
    }
}
