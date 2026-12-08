import Foundation

// WANN STEHT DIE BEDIENUNG — UND WOBEI? (ab 1.0.59)
//
// Befund des Nutzers 12/2026 mit Tempo-Zahlen, die alle klein sind („Bild
// von Platte: 8 ms", „Buch sichern: 31 ms", „Regal lesen: 78 ms"), und
// trotzdem: „Das ist nach wie vor jetzt mittlerweile sehr zeitaufwändig mit
// dieser App zu arbeiten, weil so viele Verzögerungen stattfinden."
//
// Die Tempo-Zeilen messen einzelne Arbeiten, die jemand vorher verdächtigt
// hat. Was die Bedienung wirklich anhält, ist der HAUPTFADEN — und der kann
// an einer Stelle hängen, an die niemand gedacht hat. Diese Wache fragt
// deshalb nicht „wie lange dauert X", sondern „wie lange kam der Hauptfaden
// nicht zu Wort": Alle 100 ms schickt ein Hintergrundfaden einen leeren
// Auftrag an den Hauptfaden und misst, wann er ankommt. Kommt er mehr als
// 0,2 s zu spät, stand die App so lange — für den Menschen davor ist das
// ein spürbares Haken. Gemerkt wird, wie oft, wie lange zusammen, der
// längste, und was zuletzt angefasst wurde (`Reisewerk.letzterGriff`).
// Abzulesen unter Einstellungen → Tempo („Hänger").
enum Haengerwache {
    static let schwelle: TimeInterval = 0.2
    private static let sperre = NSLock()
    nonisolated(unsafe) private static var laeuft = false
    nonisolated(unsafe) private static var anzahl = 0
    nonisolated(unsafe) private static var summe: TimeInterval = 0
    nonisolated(unsafe) private static var laengster: TimeInterval = 0
    nonisolated(unsafe) private static var beimLaengsten = ""
    /// Was zuletzt geschah — vom Hauptfaden gesetzt, nur dort gelesen.
    nonisolated(unsafe) static var notiz: @MainActor () -> String = { "" }

    static func starten() {
        sperre.lock()
        let schon = laeuft
        laeuft = true
        sperre.unlock()
        guard !schon else { return }
        let faden = Thread {
            while true {
                let los = Date()
                DispatchQueue.main.async {
                    let spaet = Date().timeIntervalSince(los)
                    guard spaet > schwelle else { return }
                    let was = MainActor.assumeIsolated { notiz() }
                    sperre.lock()
                    anzahl += 1
                    summe += spaet
                    if spaet > laengster {
                        laengster = spaet
                        beimLaengsten = was
                    }
                    let n = anzahl, s = summe, l = laengster, b = beimLaengsten
                    sperre.unlock()
                    var zusatz = "\(n)× über 0,2 s, zusammen " + String(format: "%.1f s", s)
                    if !b.isEmpty { zusatz += " · beim längsten: " + b }
                    Tempomesser.melde("Hänger (längster)", dauer: l, zusatz: zusatz)
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
        faden.name = "Haengerwache"
        faden.qualityOfService = .utility
        faden.start()
    }
}
