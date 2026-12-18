import Observation
import UIKit

/// Eine gescannte Seite, solange sie bearbeitet wird.
@MainActor
@Observable
final class Scanseite: Identifiable {
    let id = UUID()
    /// Aufrecht, höchstens 3000 px — daraus werden Druck und PDF gerechnet.
    private(set) var original: UIImage
    /// Kleiner (1400 px), für die Vorschau beim Verstellen der Regler.
    private(set) var klein: UIImage
    /// `klein` mit der aktuellen Einstellung — das zeigt die Vorschau.
    var anzeige: UIImage
    var einstellung: Bildeinstellung

    /// Echte Größe in mm (geschätzt oder eingestellt) — so groß wird die
    /// Seite im abgelegten PDF.
    var originalBreite: Double = 210
    var originalHoehe: Double = 297
    var format: Papierformat = .a4
    var schaetzung: Schaetzung?
    /// Wo die Seite auf dem Druckbogen liegt.
    var lage = Lage(x: 0, y: 0, breite: 210, hoehe: 297)
    /// Schnell gelesener Text (für Größe und Namensvorschlag).
    var schnelltext: [Textzeile] = []
    /// Größe geschätzt und Lage gesetzt?
    var bereit = false

    init(bild: UIImage, einstellung: Bildeinstellung) {
        let o = Bildwerk.verkleinert(bild, kante: 3000)
        let k = Bildwerk.verkleinert(o, kante: 1400)
        original = o
        klein = k
        anzeige = k
        self.einstellung = einstellung
    }

    /// Höhe : Breite des Bildes.
    var seitenverhaeltnis: Double {
        Double(original.size.height) / max(Double(original.size.width), 1)
    }

    var massstab: Int { Seitenlage.prozent(lage, originalBreite: originalBreite) }

    /// Schätzt die Größe und legt die Seite in Originalgröße auf den Bogen.
    func vorbereiten(bogen: Bogen) async {
        let zeilen = await Texterkennung.erkennen(klein, genau: false)
        schnelltext = zeilen
        let s = Formatschaetzung.schaetzen(breite: Double(klein.size.width), hoehe: Double(klein.size.height),
                                          zeilenhoehen: zeilen.map(\.hoehe))
        schaetzung = s
        format = s.format
        originalBreite = s.breite
        originalHoehe = s.hoehe
        lage = Seitenlage.anfang(breite: s.breite, hoehe: s.hoehe, auf: bogen).lage
        bereit = true
    }

    /// Ein anderes Format von Hand: Größe neu, Lage wieder in Originalgröße.
    func formatSetzen(_ f: Papierformat, bogen: Bogen) {
        format = f
        if let g = f.groesse(seitenverhaeltnis: seitenverhaeltnis) {
            originalBreite = g.breite
            originalHoehe = g.hoehe
        }
        originalgroesse(bogen: bogen)
    }

    /// Breite der echten Größe von Hand (mm) — die Höhe folgt dem Bild.
    func originalBreiteSetzen(_ mm: Double, bogen: Bogen) {
        format = .eigen
        originalBreite = min(max(mm, 20), 600)
        originalHoehe = originalBreite * seitenverhaeltnis
        originalgroesse(bogen: bogen)
    }

    func originalgroesse(bogen: Bogen) {
        lage = Seitenlage.anfang(breite: originalBreite, hoehe: originalHoehe, auf: bogen).lage
    }

    /// Dreht Bild und Größe um 90° im Uhrzeigersinn.
    func drehen(bogen: Bogen) {
        original = Bildwerk.gedreht(original)
        klein = Bildwerk.gedreht(klein)
        anzeige = Bildwerk.gedreht(anzeige)
        let b = originalBreite
        originalBreite = originalHoehe
        originalHoehe = b
        schnelltext = []
        originalgroesse(bogen: bogen)
    }

    /// Rechnet die Vorschau mit der aktuellen Einstellung neu.
    func anzeigeErneuern() async {
        let e = einstellung
        let k = klein
        let fertig = await Task.detached(priority: .userInitiated) { Bildwerk.anwenden(e, auf: k) }.value
        // Inzwischen weiter verstellt? Dann kommt gleich die nächste Runde.
        if e == einstellung { anzeige = fertig }
    }

    /// Das Bild in voller Größe mit der Einstellung — für Druck und PDF.
    func fertigesBild() async -> UIImage {
        let e = einstellung
        let o = original
        return await Task.detached(priority: .userInitiated) { Bildwerk.anwenden(e, auf: o) }.value
    }
}

/// Alles, was zwischen Scannen und Drucken/Ablegen gebraucht wird.
@MainActor
@Observable
final class Sitzung: Identifiable {
    let id = UUID()
    let angelegt = Date()
    var seiten: [Scanseite] = []
    var auswahl: UUID?
    var bogen: Bogen = Einstellungen.bogen

    var aktuelle: Scanseite? {
        seiten.first { $0.id == auswahl } ?? seiten.first
    }

    var aktuellerIndex: Int? {
        guard let a = aktuelle else { return nil }
        return seiten.firstIndex { $0.id == a.id }
    }

    var alleBereit: Bool { seiten.allSatisfy(\.bereit) }

    /// Neue Seiten anfügen und vorbereiten (Größe schätzen, Vorschau).
    func hinzufuegen(_ bilder: [UIImage]) async {
        let standard = Einstellungen.bild
        let neu = bilder.map { Scanseite(bild: $0, einstellung: standard) }
        seiten += neu
        if auswahl == nil || seiten.count == neu.count { auswahl = neu.first?.id }
        for s in neu {
            await s.anzeigeErneuern()
            await s.vorbereiten(bogen: bogen)
        }
    }

    func entfernen(_ s: Scanseite) {
        let i = seiten.firstIndex { $0.id == s.id }
        seiten.removeAll { $0.id == s.id }
        if auswahl == s.id, let i {
            auswahl = seiten.isEmpty ? nil : seiten[min(i, seiten.count - 1)].id
        }
    }

    func verschieben(_ s: Scanseite, um schritt: Int) {
        guard let i = seiten.firstIndex(where: { $0.id == s.id }) else { return }
        let ziel = i + schritt
        guard seiten.indices.contains(ziel) else { return }
        seiten.swapAt(i, ziel)
    }

    /// Anderer Bogen: Jede Seite kommt wieder in Originalgröße darauf.
    func bogenSetzen(_ b: Bogen) {
        bogen = b
        for s in seiten where s.bereit { s.originalgroesse(bogen: b) }
    }

    /// Namensvorschlag aus der ersten Seite mit brauchbarem Text.
    var namensvorschlag: String {
        for s in seiten {
            if let n = Textwerkzeuge.namensvorschlag(s.schnelltext) { return n }
        }
        return "Scan"
    }
}

/// Was sich die App auf DIESEM Gerät merkt.
enum Einstellungen {
    private static let d = UserDefaults.standard

    static var bild: Bildeinstellung {
        get {
            guard let daten = d.data(forKey: "standardBild"),
                  let e = try? JSONDecoder().decode(Bildeinstellung.self, from: daten) else { return .standard }
            return e
        }
        set { d.set(try? JSONEncoder().encode(newValue), forKey: "standardBild") }
    }

    static var bogen: Bogen {
        get { d.string(forKey: "bogen").flatMap(Bogen.init(rawValue:)) ?? .a4 }
        set { d.set(newValue.rawValue, forKey: "bogen") }
    }
}
