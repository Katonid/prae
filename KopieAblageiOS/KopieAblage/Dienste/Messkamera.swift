#if targetEnvironment(macCatalyst)

/// Auf dem Mac gibt es kein ARKit und damit keine Messkamera. `ScanAnsicht`
/// und die Einstellungen fragen nur, ob sie da ist.
enum Messkamera {
    static let verfuegbar = false
    static let mitLidar = false
}

#else

import ARKit
import CoreImage
import RealityKit
import UIKit
import Vision

/// Die eigene Scan-Kamera: findet das Blatt im Live-Bild, MISST es über
/// ARKit (Raycast der vier Ecken auf den Tisch — mit LiDAR sofort, sonst
/// nach kurzem Bewegen) und löst von selbst aus, sobald Ecken und Maß
/// ruhig sind. Behalten wird das GANZE Foto in voller Auflösung; gerade
/// gezogen wird daraus — so lassen sich die Ecken später vollständig neu
/// setzen (bei Apples Scanner ginge das nicht: der gibt das Rohfoto nie
/// heraus).
@MainActor
@Observable
final class Messkamera {
    /// ARKit-Weltverfolgung — alle iPhones und iPads mit A9 oder neuer.
    static var verfuegbar: Bool { ARWorldTrackingConfiguration.isSupported }
    /// Mit LiDAR misst ARKit sofort und genauer.
    static var mitLidar: Bool { ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) }

    enum Zustand: Equatable {
        case einrichten       // Kamera/Verfolgung kommt in Gang
        case suchen           // kein Blatt im Bild
        case tischSuchen      // Blatt da, aber noch keine Fläche zum Messen
        case messen           // Messungen laufen ein
        case bereit           // Maß ruhig — gleich wird ausgelöst
        case dieselbeSeite    // gerade aufgenommen, nächstes Blatt hinlegen
    }

    // MARK: Für die Ansicht

    private(set) var zustand: Zustand = .einrichten
    /// Umriss des erkannten Blattes in Ansichtskoordinaten (Punkte).
    private(set) var umriss: [CGPoint] = []
    /// Bisher gemessen (kurz × lang, mm) — auch noch unruhig.
    private(set) var anzeigeMass: (kurz: Double, lang: Double)?
    private(set) var seiten: [Eingangsbild] = []
    private(set) var letzteVorschau: UIImage?
    /// Aufnahmen, die noch gerade gezogen werden.
    private(set) var inArbeit = 0
    /// Kurz weiß — die Aufnahme ist im Kasten.
    private(set) var blitz = false
    var automatisch = true

    // MARK: Intern

    @ObservationIgnored let ansicht: ARView
    @ObservationIgnored var ansichtsgroesse: CGSize = .zero
    @ObservationIgnored private var schleife: Task<Void, Never>?
    @ObservationIgnored private var liest = false
    @ObservationIgnored private var loest = false
    @ObservationIgnored private var reihe = Messreihe()
    /// Ecken der letzten Bilder (relativ zum KAMERABILD, oben links).
    @ObservationIgnored private var verlauf: [(zeit: Date, ecken: Viereck)] = []
    @ObservationIgnored private var zuletztGesehen = Date.distantPast
    @ObservationIgnored private var blattSeit: Date?
    @ObservationIgnored private var letzteAufnahme: Viereck?
    @ObservationIgnored private var gesperrtBis = Date.distantPast

    /// So lange müssen die Ecken still liegen, bevor ausgelöst wird.
    static let ruhezeit: TimeInterval = 0.7
    /// So weit dürfen sie dabei wandern (Anteil der Bildbreite).
    static let ruheweg = 0.015
    /// Ohne Messung wird nach dieser Zeit trotzdem ausgelöst — die Größe
    /// wird dann wie bisher aus der Schrift geschätzt.
    static let geduldOhneMessung: TimeInterval = 3.5

    init() {
        ansicht = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        ansicht.renderOptions = [.disableMotionBlur, .disableDepthOfField, .disableHDR,
                                 .disableGroundingShadows, .disablePersonOcclusion, .disableAREnvironmentLighting]
    }

    func starten() {
        let c = ARWorldTrackingConfiguration()
        c.planeDetection = [.horizontal, .vertical]
        c.isAutoFocusEnabled = true
        if let f = ARWorldTrackingConfiguration.recommendedVideoFormatForHighResolutionFrameCapturing {
            c.videoFormat = f
        }
        ansicht.session.run(c, options: [.resetTracking, .removeExistingAnchors])
        schleife?.cancel()
        schleife = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(110))
                await self?.takt()
            }
        }
    }

    func anhalten() {
        schleife?.cancel()
        schleife = nil
        ansicht.session.pause()
    }

    /// Wartet, bis alle Aufnahmen gerade gezogen sind.
    func fertigstellen() async -> [Eingangsbild] {
        while inArbeit > 0 { try? await Task.sleep(for: .milliseconds(80)) }
        return seiten
    }

    // MARK: Takt (rund neunmal je Sekunde)

    private func takt() async {
        guard !liest, !loest, let frame = ansicht.session.currentFrame else { return }
        liest = true
        defer { liest = false }

        if case .normal = frame.camera.trackingState {
            if zustand == .einrichten { zustand = .suchen }
        } else if zustand == .einrichten {
            return
        }

        let puffer = Puffer(p: frame.capturedImage)
        let gefunden = await Task.detached(priority: .userInitiated) { Messkamera.blatt(in: puffer) }.value
        let jetzt = Date()

        guard let ecken = gefunden else {
            if jetzt.timeIntervalSince(zuletztGesehen) > 0.5 {
                umriss = []
                verlauf = []
                blattSeit = nil
                reihe.leeren()
                anzeigeMass = nil
                letzteAufnahme = nil      // Blatt weg — das nächste ist neu
                zustand = .suchen
            }
            return
        }
        zuletztGesehen = jetzt
        if blattSeit == nil { blattSeit = jetzt }
        umriss = ansichtspunkte(ecken, frame: frame)

        // Ein deutlich anderes Viereck: neues Blatt oder verrutscht.
        if let vorher = verlauf.last?.ecken, Messkamera.weg(vorher, ecken) > 0.06 {
            reihe.leeren()
            blattSeit = jetzt
        }
        verlauf.append((jetzt, ecken))
        verlauf.removeAll { jetzt.timeIntervalSince($0.zeit) > 1.5 }

        // Messen: jede Ecke auf die Fläche darunter.
        var punkte: [Raumpunkt] = []
        for p in ecken.punkte {
            let anfrage = frame.raycastQuery(from: CGPoint(x: p.x, y: p.y), allowing: .estimatedPlane, alignment: .any)
            guard let treffer = ansicht.session.raycast(anfrage).first else { break }
            let t = treffer.worldTransform.columns.3
            punkte.append(Raumpunkt(x: Double(t.x), y: Double(t.y), z: Double(t.z)))
        }
        if let k = Vermessung.kanten(punkte) {
            reihe.hinzufuegen(a: k.a, b: k.b)
        }
        if let v = reihe.vorlaeufig { anzeigeMass = (v.kurz, v.lang) }

        // Dasselbe Blatt wie eben aufgenommen? Dann nicht noch einmal.
        if let alt = letzteAufnahme, Messkamera.weg(alt, ecken) < 0.08 {
            zustand = .dieselbeSeite
            return
        }
        letzteAufnahme = nil

        let ruhig = Messkamera.ruhig(verlauf, jetzt: jetzt)
        let gemessen = reihe.ergebnis != nil
        if gemessen {
            zustand = ruhig ? .bereit : .messen
        } else {
            zustand = reihe.anzahl > 0 ? .messen : .tischSuchen
        }

        let geduldAus = blattSeit.map { jetzt.timeIntervalSince($0) > Messkamera.geduldOhneMessung } ?? false
        if automatisch, ruhig, jetzt > gesperrtBis, gemessen || geduldAus {
            await ausloesen(manuell: false)
        }
    }

    // MARK: Auslösen

    func ausloesen(manuell: Bool) async {
        guard !loest else { return }
        loest = true
        defer { loest = false }

        let ausrichtung = bildausrichtung()
        let mass: (lang: Double, kurz: Double)? = reihe.ergebnis
            ?? (manuell && reihe.anzahl >= 3 ? reihe.vorlaeufig : nil)
        let liveEcken = verlauf.last?.ecken

        blitz = true
        Task { try? await Task.sleep(for: .milliseconds(140)); blitz = false }

        // Volle Auflösung (12 MP statt des Videobilds), sonst das aktuelle Bild.
        let hoch = await hochaufgeloest()
        guard let puffer = hoch ?? ansicht.session.currentFrame.map({ Puffer(p: $0.capturedImage) }) else { return }

        letzteAufnahme = liveEcken
        gesperrtBis = Date().addingTimeInterval(1.2)
        reihe.leeren()
        anzeigeMass = nil
        inArbeit += 1

        Task {
            let roh = await Task.detached(priority: .userInitiated) { Messkamera.bild(puffer, ausrichtung: ausrichtung) }.value
            if let roh, let seite = await Messkamera.seite(aus: roh, liveEcken: liveEcken,
                                                         ausrichtung: ausrichtung, mass: mass) {
                seiten.append(seite)
                letzteVorschau = seite.bild
            }
            inArbeit -= 1
        }
    }

    private func hochaufgeloest() async -> Puffer? {
        await withCheckedContinuation { (fortsetzung: CheckedContinuation<Puffer?, Never>) in
            ansicht.session.captureHighResolutionFrame { @Sendable frame, _ in
                fortsetzung.resume(returning: frame.map { Puffer(p: $0.capturedImage) })
            }
        }
    }

    /// Aus dem Rohfoto die Seite: Ecken am vollen Bild suchen (genauer als
    /// im Videobild), sonst die Live-Ecken; gerade ziehen; Größe dazu.
    private static func seite(aus roh: UIImage, liveEcken: Viereck?, ausrichtung: CGImagePropertyOrientation,
                              mass: (lang: Double, kurz: Double)?) async -> Eingangsbild? {
        let gedrehtLive = liveEcken.map { aufrecht($0, ausrichtung) }
        var ecken = await Bildwerk.ecken(in: roh)
        // Weicht die Erkennung am großen Bild stark vom Live-Bild ab (ein
        // anderes Rechteck im Hintergrund), gilt, was man gesehen hat.
        if let e = ecken, let l = gedrehtLive, weg(e, l) > 0.1 { ecken = await Bildwerk.verfeinert(l, in: roh) }
        if ecken == nil, let l = gedrehtLive { ecken = await Bildwerk.verfeinert(l, in: roh) }
        guard let e = ecken, e.flaeche > 0.04 else {
            return Eingangsbild(bild: roh)
        }
        let gerade = await Bildwerk.geradeGezogen(roh, ecken: e)
        var groesse: CGSize?
        if let m = mass {
            let a = Vermessung.ausgerichtet(lang: m.lang, kurz: m.kurz,
                                            bildHochkant: gerade.size.height >= gerade.size.width)
            groesse = CGSize(width: a.breite, height: a.hoehe)
        }
        return Eingangsbild(bild: gerade, quelle: roh, ecken: e, groesseMM: groesse, herkunft: .gemessen)
    }

    // MARK: Hilfen

    /// Wie das Kamerabild gedreht werden muss, damit es aufrecht steht
    /// (Rückkamera; der Sensor liegt quer).
    private func bildausrichtung() -> CGImagePropertyOrientation {
        switch oberflaechenausrichtung() {
        case .landscapeRight: return .up
        case .landscapeLeft: return .down
        case .portraitUpsideDown: return .left
        default: return .right
        }
    }

    private func oberflaechenausrichtung() -> UIInterfaceOrientation {
        ansicht.window?.windowScene?.effectiveGeometry.interfaceOrientation ?? .portrait
    }

    /// Ecken vom Kamerabild in die Ansicht (wie ARView das Bild füllt).
    private func ansichtspunkte(_ e: Viereck, frame: ARFrame) -> [CGPoint] {
        let g = ansichtsgroesse
        guard g.width > 0 else { return [] }
        let t = frame.displayTransform(for: oberflaechenausrichtung(), viewportSize: g)
        return e.punkte.map { p in
            let n = CGPoint(x: p.x, y: p.y).applying(t)
            return CGPoint(x: n.x * g.width, y: n.y * g.height)
        }
    }

    /// Ecken des Kamerabildes → Ecken des aufrecht gedrehten Fotos.
    /// `.right` heißt: 90° rechts herum — genau `Viereck.gedreht`.
    nonisolated static func aufrecht(_ v: Viereck, _ a: CGImagePropertyOrientation) -> Viereck {
        switch a {
        case .right: return v.gedreht
        case .down: return v.gedreht.gedreht
        case .left: return v.gedreht.gedreht.gedreht
        default: return v
        }
    }

    /// Größter Eckenweg zwischen zwei Vierecken (relativ).
    nonisolated static func weg(_ a: Viereck, _ b: Viereck) -> Double {
        zip(a.punkte, b.punkte).map { max(abs($0.x - $1.x), abs($0.y - $1.y)) }.max() ?? 1
    }

    /// Lagen die Ecken in der letzten Ruhezeit still?
    private static func ruhig(_ verlauf: [(zeit: Date, ecken: Viereck)], jetzt: Date) -> Bool {
        guard let erste = verlauf.first, jetzt.timeIntervalSince(erste.zeit) >= ruhezeit,
              let letzte = verlauf.last?.ecken else { return false }
        return verlauf.filter { jetzt.timeIntervalSince($0.zeit) <= ruhezeit }
            .allSatisfy { weg($0.ecken, letzte) <= ruheweg }
    }

    /// Das Blatt im Kamerabild (relativ, oben links) — Apples
    /// Dokumenterkennung, dieselbe wie im Scanner.
    nonisolated private static func blatt(in puffer: Puffer) -> Viereck? {
        let anfrage = VNDetectDocumentSegmentationRequest()
        let ausfuehrer = VNImageRequestHandler(cvPixelBuffer: puffer.p, orientation: .up, options: [:])
        guard (try? ausfuehrer.perform([anfrage])) != nil,
              let r = anfrage.results?.first, r.confidence > 0.5 else { return nil }
        func p(_ q: CGPoint) -> (Double, Double) { (Double(q.x), Double(q.y)) }
        let v = Viereck(visionObenLinks: p(r.topLeft), obenRechts: p(r.topRight),
                        untenRechts: p(r.bottomRight), untenLinks: p(r.bottomLeft))
        return v.istKonvex && v.flaeche > 0.04 ? v : nil
    }

    nonisolated private static let kontext = CIContext(options: [.useSoftwareRenderer: false])

    /// Kamerapuffer → aufrechtes Foto.
    nonisolated private static func bild(_ puffer: Puffer, ausrichtung: CGImagePropertyOrientation) -> UIImage? {
        let ci = CIImage(cvPixelBuffer: puffer.p).oriented(ausrichtung)
        guard let cg = kontext.createCGImage(ci, from: ci.extent) else { return nil }
        // Das volle Kamerabild (12 MP = 4032 px) bleibt ganz — verkleinert
        // wurde bis 1.0.6 auf 3000 px, das kostete Schärfe (Rückmeldung
        // des Nutzers).
        return Bildwerk.verkleinert(UIImage(cgImage: cg), kante: Scanseite.quellkante)
    }
}

/// Ein Kamerapuffer, der zwischen Fäden weitergereicht wird. Er wird nur
/// gelesen — deshalb unbedenklich.
struct Puffer: @unchecked Sendable {
    let p: CVPixelBuffer
}

#endif
