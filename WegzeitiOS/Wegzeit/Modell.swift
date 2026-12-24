import CoreLocation
import Observation
import SwiftUI

/// Was gerade offen ist und wo der Regler steht.
@MainActor @Observable
final class Modell {
    let ablage = Ablage()
    private(set) var dateiname: String?
    private(set) var datei: GPXDatei?
    private(set) var verlauf: Verlauf?
    /// Zählt bei jedem neuen Track hoch – daran erkennt die Karte, dass sie
    /// neu zeichnen und den Ausschnitt anpassen muss.
    private(set) var ausgabe = 0
    /// Die Zeitzone am Start des Tracks. Bis sie nachgeschlagen ist (oder
    /// ohne Netz), gilt die des Geräts.
    private(set) var zone = TimeZone.current
    private(set) var laedt = false

    var stelle = 0.0
    var meldung: String?

    /// Welcher Track der Datei am Regler hängt; `nil` = alle zusammen.
    private(set) var trackNr: Int? = 0
    var pausenUeberspringen = UserDefaults.standard.bool(forKey: "pausenUeberspringen") {
        didSet {
            UserDefaults.standard.set(pausenUeberspringen, forKey: "pausenUeberspringen")
            pausenGeaendert()
        }
    }

    private var auftrag = 0

    var stand: Verlauf.Stand? { verlauf?.stand(an: stelle) }

    // MARK: Öffnen

    /// Beim Start und bei jeder Rückkehr in die App: erst das Zuletzt
    /// Geöffnete vom Gerät, dann iCloud suchen und dort weitermachen.
    func starten() async {
        zuletztOeffnen()
        umbenannt(await ablage.verbinden())
        zuletztOeffnen()
    }

    /// Holt Dateien in die App und zeigt die erste, die sich lesen lässt.
    func einlesen(_ adressen: [URL]) {
        auftrag += 1
        let meiner = auftrag
        laedt = true
        Task {
            var erste: String?
            var fehler: [String] = []
            let ordner = ablage.ordner
            for adresse in adressen {
                do {
                    let name = try await Task.detached(priority: .userInitiated) {
                        try Ablage.uebernehmen(adresse, in: ordner)
                    }.value
                    if erste == nil { erste = name }
                } catch {
                    fehler.append("\(adresse.lastPathComponent): \(error.localizedDescription)")
                }
            }
            // Inzwischen hat sich iCloud gefunden: Neues hinterherschicken.
            if ordner != ablage.ordner {
                let neu = await ablage.nachziehen()
                umbenannt(neu)
                erste = erste.map { neu[$0] ?? $0 }
            }
            ablage.neuLaden()
            if !fehler.isEmpty { meldung = fehler.joined(separator: "\n") }
            guard meiner == auftrag else { return }
            laedt = false
            if let erste { oeffnen(erste) } else { zuletztOeffnen() }
        }
    }

    /// Beim Umzug nach iCloud war der Name dort schon vergeben.
    private func umbenannt(_ namen: [String: String]) {
        if let alt = dateiname, let neu = namen[alt] { dateiname = neu }
        if let alt = UserDefaults.standard.string(forKey: "zuletzt"), let neu = namen[alt] {
            UserDefaults.standard.set(neu, forKey: "zuletzt")
        }
    }

    func oeffnen(_ name: String) {
        auftrag += 1
        let meiner = auftrag
        laedt = true
        let adresse = ablage.adresse(name)
        Task {
            let ergebnis = await Task.detached(priority: .userInitiated) {
                Result { try GPXLeser.lesen(Ablage.lesen(adresse)) }
            }.value
            // Inzwischen wurde etwas anderes geöffnet.
            guard meiner == auftrag else { return }
            laedt = false
            switch ergebnis {
            case .success(let neu):
                datei = neu
                dateiname = name
                UserDefaults.standard.set(name, forKey: "zuletzt")
                zone = .current
                waehlen(neu.alleZusammen == nil ? 0 : nil)
                if neu.abgebrochen {
                    meldung = "„\(name)“ ist nicht vollständig. Gezeigt wird der lesbare Teil."
                }
                await zoneSuchen(meiner)
            case .failure(let fehler):
                // Unter dem Lesen nach iCloud umgezogen: dort noch einmal.
                if adresse != ablage.adresse(name) { return oeffnen(name) }
                meldung = "„\(name)“: \(fehler.localizedDescription)"
            }
        }
    }

    private func zuletztOeffnen() {
        ablage.neuLaden()
        guard datei == nil, !laedt, let name = UserDefaults.standard.string(forKey: "zuletzt"),
              ablage.eintraege.contains(where: { $0.name == name }) else { return }
        oeffnen(name)
    }

    func loeschen(_ name: String) async {
        let adresse = ablage.adresse(name)
        do {
            try await Task.detached(priority: .userInitiated) { try Ablage.loeschen(adresse) }.value
        } catch {
            meldung = error.localizedDescription
            return
        }
        ablage.neuLaden()
        guard name == dateiname else { return }
        auftrag += 1
        datei = nil
        dateiname = nil
        verlauf = nil
        stelle = 0
        ausgabe += 1
    }

    // MARK: Track und Regler

    func waehlen(_ nr: Int?) {
        trackNr = nr
        verlauf = gewaehlt.map { Verlauf($0, pausenUeberspringen: pausenUeberspringen) }
        stelle = 0
        ausgabe += 1
    }

    var gewaehlt: Track? {
        guard let datei else { return nil }
        guard let trackNr else { return datei.alleZusammen }
        return datei.tracks.indices.contains(trackNr) ? datei.tracks[trackNr] : nil
    }

    func trackname(_ nr: Int) -> String {
        let name = datei?.tracks[nr].name ?? ""
        return name.isEmpty ? "Track \(nr + 1)" : name
    }

    /// Der Regler bekommt eine andere Länge; der Punkt bleibt, wo er ist.
    private func pausenGeaendert() {
        guard let alt = verlauf, let track = gewaehlt else { return }
        let zeit = alt.stand(an: stelle).ort.zeit
        let neu = Verlauf(track, pausenUeberspringen: pausenUeberspringen)
        verlauf = neu
        guard let zeit else { return }
        stelle = neu.stelle(zurZeit: zeit)
    }

    private func zoneSuchen(_ meiner: Int) async {
        guard let p = verlauf?.punkte.first, p.zeit != nil else { return }
        let ort = CLLocation(latitude: p.breite, longitude: p.laenge)
        guard let treffer = try? await CLGeocoder().reverseGeocodeLocation(ort).first?.timeZone,
              meiner == auftrag else { return }
        zone = treffer
    }
}
