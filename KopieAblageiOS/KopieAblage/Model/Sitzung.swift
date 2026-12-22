import Observation
import UIKit

/// Was in eine Sitzung hineinkommt: ein Scan, ein Foto oder eine
/// PDF-Seite.
struct Eingangsbild {
    /// Das Bild, wie es in die Vorschau kommt (bei Fotos mit Blatt schon
    /// gerade gezogen).
    var bild: UIImage
    /// Bei Fotos mit erkanntem Blatt: das ganze, ungeschnittene Foto und
    /// die erkannten Ecken darauf — zum Nachstellen oder Zurückschalten.
    var quelle: UIImage?
    var ecken: Viereck?
    /// Ein Foto ohne erkanntes Blatt (Urlaubsbild, Bildschirmfoto …).
    var foto = false
    /// Bekannte Größe in mm — dann wird nichts geschätzt. Gilt für das
    /// BLATT (bei `quelle` + `ecken` also für den Teil innerhalb der Ecken).
    var groesseMM: CGSize?
    /// Woher die bekannte Größe stammt.
    var herkunft: Groessenherkunft = .pdf
    /// Eigene Bildeinstellung statt des Standards (z. B. „Original" für
    /// ein schon verbessertes, abgelegtes Dokument — sonst würde doppelt
    /// gefiltert).
    var einstellung: Bildeinstellung?
}

/// Woher eine bekannte Größe stammt — steht als Grund in der Vorschau.
enum Groessenherkunft: String, Codable {
    /// Die Seite eines PDFs bringt ihre Größe mit.
    case pdf
    /// Mit der Kamera (ARKit) gemessen.
    case gemessen
    /// So, wie die Seite abgelegt wurde (Nachbearbeiten).
    case abgelegt
}

/// Eine gescannte Seite, solange sie bearbeitet wird.
@MainActor
@Observable
final class Scanseite: Identifiable {
    let id = UUID()
    /// Aufrecht, höchstens `arbeitskante` — daraus werden Druck und PDF gerechnet.
    private(set) var original: UIImage
    /// Kleiner (1400 px), für die Vorschau beim Verstellen der Regler.
    private(set) var klein: UIImage
    /// `klein` mit der aktuellen Einstellung — das zeigt die Vorschau beim
    /// Verstellen; danach dieselbe Einstellung auf `fein` (scharf genug für
    /// das große iPad, Lehre 1.0.6: 1400 px wirkten dort weich).
    var anzeige: UIImage
    private(set) var fein: UIImage

    /// Seit 1.0.7: 3400 px lange Kante (A4 ≈ 290 dpi) statt 3000, die
    /// Quelle bis 4200 px (das volle 12-MP-Kamerabild bleibt ganz).
    nonisolated static let arbeitskante: CGFloat = 3400
    nonisolated static let quellkante: CGFloat = 4200
    nonisolated static let feinkante: CGFloat = 2400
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
    /// Ein Foto ohne Blatt — Größe wie ein Abzug statt wie ein Dokument.
    private(set) var istFoto = false
    /// Das ungeschnittene Ausgangsbild (≤ 3000 px): der Scan, wie Apples
    /// Scanner ihn lieferte, das ganze Foto oder die PDF-Seite. Daraus
    /// wird beim Nachstellen der Ecken neu gerade gezogen — nie aus dem
    /// schon beschnittenen Bild, sonst ginge mit jedem Versuch Rand verloren.
    private(set) var quelle: UIImage
    /// Die Ecken des Blattes auf `quelle`. `.ganz` = nichts beschnitten.
    private(set) var ecken: Viereck = .ganz
    /// Von der Erkennung gefundene Ecken (für „Blatt gerade ziehen").
    private(set) var erkannteEcken: Viereck?
    /// Ein Foto, auf dem ein Blatt erkannt wurde (Umschalter im Reiter „Bild").
    private(set) var vonFoto = false
    /// Zeigt die Seite das gerade gezogene Blatt (statt des ganzen Fotos)?
    var istGeradeGezogen: Bool { !ecken.istGanz }
    /// Millimeter je Bildpunkt der Quelle — wenn die Größe bekannt ist
    /// (gemessen, PDF). Damit wird nach neuen Ecken die Größe anteilig
    /// gerechnet statt neu geschätzt.
    private(set) var mmJePx: Double?
    private(set) var herkunft: Groessenherkunft?
    /// Mit der Kamera gemessen (für die Anzeige in der Vorschau).
    private(set) var gemessen = false
    private var festeGroesse: CGSize?

    init(bild: UIImage, einstellung: Bildeinstellung) {
        let q = Bildwerk.gepackt(Bildwerk.verkleinert(bild, kante: Scanseite.quellkante))
        let o = Bildwerk.gepackt(Bildwerk.verkleinert(q, kante: Scanseite.arbeitskante))
        let f = Bildwerk.verkleinert(o, kante: Scanseite.feinkante)
        let k = Bildwerk.verkleinert(f, kante: 1400)
        original = o
        quelle = q
        fein = f
        klein = k
        anzeige = k
        self.einstellung = einstellung
    }

    convenience init(eingang: Eingangsbild, einstellung: Bildeinstellung) {
        var e = einstellung
        // Ein echtes Foto bekommt keinen Dokumentfilter — der machte aus
        // dem Himmel weißes Papier.
        if eingang.foto { e = Bildeinstellung(stil: .original, schaerfe: 0) }
        if let eigene = eingang.einstellung { e = eigene }
        self.init(bild: eingang.bild, einstellung: e)
        istFoto = eingang.foto
        festeGroesse = eingang.groesseMM
        if let q = eingang.quelle, let e = eingang.ecken {
            quelle = Bildwerk.gepackt(Bildwerk.verkleinert(q, kante: Scanseite.quellkante))
            ecken = e
            erkannteEcken = e
            vonFoto = true
        }
        if let g = eingang.groesseMM {
            herkunft = eingang.herkunft
            if eingang.herkunft == .gemessen { gemessen = true }
            // Bildpunkte des Blattes auf der (verkleinerten) Quelle.
            let z = ecken.zielgroesse(breite: Double(quelle.size.width), hoehe: Double(quelle.size.height))
            let px = max(z.breite, z.hoehe)
            mmJePx = px > 0 ? Double(max(g.width, g.height)) / px : nil
        }
    }

    /// Zwischen gerade gezogenem Blatt und ganzem Foto wechseln.
    func fassungWechseln(bogen: Bogen) async {
        guard let erkannt = erkannteEcken else { return }
        await eckenSetzen(istGeradeGezogen ? .ganz : erkannt, bogen: bogen)
    }

    /// Ecken von Hand gesetzt: aus der Quelle neu gerade ziehen, Bild und
    /// Größe neu. Eine bekannte Größe (PDF-Seite) wird anteilig
    /// übernommen — ein beschnittener Rand macht die Seite kleiner, statt
    /// dass sie neu geschätzt wird.
    func eckenSetzen(_ neu: Viereck, bogen: Bogen) async {
        if !neu.istGanz, erkannteEcken == nil { erkannteEcken = neu }
        ecken = neu
        bereit = false
        let bild = await Bildwerk.geradeGezogen(quelle, ecken: neu)
        guard ecken == neu else { return }   // inzwischen wieder verstellt
        original = Bildwerk.gepackt(Bildwerk.verkleinert(bild, kante: Scanseite.arbeitskante))
        fein = Bildwerk.verkleinert(original, kante: Scanseite.feinkante)
        klein = Bildwerk.verkleinert(fein, kante: 1400)
        anzeige = klein
        schnelltext = []
        if let k = mmJePx {
            let z = neu.zielgroesse(breite: Double(quelle.size.width), hoehe: Double(quelle.size.height))
            festeGroesse = CGSize(width: z.breite * k, height: z.hoehe * k)
        }
        await anzeigeErneuern()
        await vorbereiten(bogen: bogen)
    }

    /// Höhe : Breite des Bildes.
    var seitenverhaeltnis: Double {
        Double(original.size.height) / max(Double(original.size.width), 1)
    }

    var massstab: Int { Seitenlage.prozent(lage, originalBreite: originalBreite) }

    /// Schätzt die Größe und legt die Seite in Originalgröße auf den Bogen.
    func vorbereiten(bogen: Bogen) async {
        if let g = festeGroesse {
            let b = Double(g.width), h = Double(g.height)
            let s: Schaetzung
            switch herkunft ?? .pdf {
            case .gemessen:
                // Gemessen auf ein paar mm — rastet auf ein nahes Format.
                s = Formatschaetzung.gemessen(breite: b, hoehe: h)
            case .pdf, .abgelegt:
                let f = Papierformat.passend(breite: b, hoehe: h) ?? .eigen
                s = Schaetzung(format: f, breite: b, hoehe: h,
                               grund: herkunft == .abgelegt ? "Größe wie abgelegt." : "Größe aus der PDF-Datei.",
                               sicher: true)
            }
            schaetzung = s
            format = s.format
            originalBreite = s.breite
            originalHoehe = s.hoehe
            lage = Seitenlage.anfang(breite: originalBreite, hoehe: originalHoehe, auf: bogen).lage
            bereit = true
            // Text trotzdem lesen — für den Namensvorschlag.
            if schnelltext.isEmpty { schnelltext = await Texterkennung.erkennen(klein, genau: false) }
            return
        }
        let zeilen = await Texterkennung.erkennen(klein, genau: false)
        schnelltext = zeilen
        var s = Formatschaetzung.schaetzen(breite: Double(klein.size.width), hoehe: Double(klein.size.height),
                                          zeilenhoehen: zeilen.map(\.hoehe))
        if istFoto || (vonFoto && !istGeradeGezogen && zeilen.count < Formatschaetzung.mindestZeilen) {
            // Ein Foto hat keine „Originalgröße" — es wird so groß wie ein
            // Abzug 10 × 15 (hochkant oder quer, nicht verzerrt).
            let g = Papierformat.foto10x15.groesse(seitenverhaeltnis: seitenverhaeltnis)!
            s = Schaetzung(format: .foto10x15, breite: g.breite, hoehe: g.hoehe,
                           grund: "Foto – wie ein Abzug 10 × 15 gesetzt. Größe frei wählbar.", sicher: true)
        }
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
        let warGleich = quelle === original
        original = Bildwerk.gepackt(Bildwerk.gedreht(original))
        quelle = warGleich ? original : Bildwerk.gepackt(Bildwerk.gedreht(quelle))
        ecken = ecken.gedreht
        erkannteEcken = erkannteEcken?.gedreht
        festeGroesse = festeGroesse.map { CGSize(width: $0.height, height: $0.width) }
        klein = Bildwerk.gedreht(klein)
        fein = Bildwerk.gedreht(fein)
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
        guard e == einstellung else { return }
        anzeige = fertig
        // Kurz Ruhe am Regler → dieselbe Einstellung in scharf.
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled, e == einstellung else { return }
        let f = fein
        let scharf = await Task.detached(priority: .userInitiated) { Bildwerk.anwenden(e, auf: f) }.value
        if e == einstellung, f === fein { anzeige = scharf }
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

    /// Das Datum des Schreibens, aus dem schnell gelesenen Text aller
    /// Seiten (`Belegdatum`) — oder `nil`.
    var belegdatum: Date? {
        let zeilen = seiten.enumerated().flatMap { i, s in
            s.schnelltext.map { Belegdatum.Zeile(text: $0.text, oben: 1 - ($0.y + $0.hoehe), seite: i) }
        }
        return Belegdatum.finden(zeilen, heute: Date())
    }
    /// Wird ein abgelegtes Dokument nachbearbeitet, steht es hier — beim
    /// Ablegen kann es ersetzt werden.
    var ersetzt: Ablagedokument?
    /// Die Kennung des nachbearbeiteten Dokuments — beim Ersetzen bleibt
    /// sie, damit die Originalfotos dazugehören.
    var ersetztKennung: String?
    /// Wohin zuletzt abgelegt wurde (damit die Dokumentansicht das neue
    /// PDF zeigt).
    var abgelegt: URL?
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
        await hinzufuegen(eingang: bilder.map { Eingangsbild(bild: $0) })
    }

    func hinzufuegen(eingang: [Eingangsbild]) async {
        guard !eingang.isEmpty else { return }
        let standard = Einstellungen.bild
        let neu = eingang.map { Scanseite(eingang: $0, einstellung: standard) }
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

    /// Seite an die Stelle `ziel` (beim Ziehen in der Übersicht: an den
    /// Platz der Seite, über der sie gerade schwebt).
    func bewegen(_ s: Scanseite, an ziel: Int) {
        guard let i = seiten.firstIndex(where: { $0.id == s.id }) else { return }
        let z = min(max(ziel, 0), seiten.count - 1)
        guard z != i else { return }
        let seite = seiten.remove(at: i)
        seiten.insert(seite, at: z)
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
