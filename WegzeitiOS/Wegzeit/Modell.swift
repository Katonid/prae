import CoreLocation
import Observation
import SwiftUI

/// Was gerade offen ist und wo der Regler steht.
@MainActor @Observable
final class Modell {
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

    /// Holt Dateien in die App und zeigt die erste, die sich lesen lässt.
    func einlesen(_ adressen: [URL]) {
        var erste: String?
        var fehler: [String] = []
        for adresse in adressen {
            do {
                let name = try Ablage.uebernehmen(adresse)
                if erste == nil { erste = name }
            } catch {
                fehler.append("\(adresse.lastPathComponent): \(error.localizedDescription)")
            }
        }
        if !fehler.isEmpty { meldung = fehler.joined(separator: "\n") }
        if let erste { oeffnen(erste) }
    }

    func oeffnen(_ name: String) {
        auftrag += 1
        let meiner = auftrag
        laedt = true
        Task {
            let ergebnis = await Task.detached(priority: .userInitiated) {
                Result { try GPXLeser.lesen(Data(contentsOf: Ablage.adresse(name))) }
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
                meldung = "„\(name)“: \(fehler.localizedDescription)"
            }
        }
    }

    func zuletztOeffnen() {
        guard datei == nil, !laedt, let name = UserDefaults.standard.string(forKey: "zuletzt"),
              FileManager.default.fileExists(atPath: Ablage.adresse(name).path) else { return }
        oeffnen(name)
    }

    func loeschen(_ name: String) {
        do {
            try FileManager.default.removeItem(at: Ablage.adresse(name))
        } catch {
            meldung = error.localizedDescription
            return
        }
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

/// Eingelesene Dateien liegen als Kopie im Dokumente-Ordner der App, in der
/// Dateien-App sichtbar unter „Auf meinem iPhone › Wegzeit“.
enum Ablage {
    static let ordner = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    static func adresse(_ name: String) -> URL { ordner.appendingPathComponent(name) }

    /// Neueste zuerst.
    static func namen() -> [String] {
        let alle = (try? FileManager.default.contentsOfDirectory(
            at: ordner, includingPropertiesForKeys: [.contentModificationDateKey],
            options: .skipsHiddenFiles)) ?? []
        return alle.filter { $0.pathExtension.lowercased() == "gpx" }
            .map { ($0.lastPathComponent,
                    (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?
                        .contentModificationDate ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    /// Liest, prüft und kopiert. Gibt den Namen in der Ablage zurück.
    static func uebernehmen(_ quelle: URL) throws -> String {
        // Dateien aus fremden Ordnern sind ohne diese Freigabe nicht lesbar.
        let frei = quelle.startAccessingSecurityScopedResource()
        defer { if frei { quelle.stopAccessingSecurityScopedResource() } }

        // Schon unsere eigene (in der Dateien-App in unserem Ordner angetippt).
        let eltern = quelle.deletingLastPathComponent().resolvingSymlinksInPath().path
        if eltern == ordner.resolvingSymlinksInPath().path,
           quelle.pathExtension.lowercased() == "gpx" {
            return quelle.lastPathComponent
        }

        // Koordiniert, damit iCloud eine ausgelagerte Datei erst herunterlädt.
        var daten: Data?
        var lesefehler: Error?
        var koordination: NSError?
        NSFileCoordinator().coordinate(readingItemAt: quelle, error: &koordination) { url in
            do { daten = try Data(contentsOf: url) } catch { lesefehler = error }
        }
        // Was iOS uns in den Posteingang gelegt hat, ist nur eine Kopie.
        if eltern == ordner.appendingPathComponent("Inbox").resolvingSymlinksInPath().path {
            try? FileManager.default.removeItem(at: quelle)
        }
        if let fehler = koordination ?? lesefehler { throw fehler }
        guard let daten else { throw GPXFehler.unlesbar }
        _ = try GPXLeser.lesen(daten)  // nichts Unlesbares ablegen

        let stamm = quelle.deletingPathExtension().lastPathComponent
        var name = stamm + ".gpx"
        var nr = 2
        while FileManager.default.fileExists(atPath: adresse(name).path) {
            if (try? Data(contentsOf: adresse(name))) == daten { return name }  // schon da
            name = "\(stamm) \(nr).gpx"
            nr += 1
        }
        try daten.write(to: adresse(name), options: .atomic)
        return name
    }
}
