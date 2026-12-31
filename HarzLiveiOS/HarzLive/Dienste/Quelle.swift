import AVFoundation
import Observation
import SwiftUI

/// Liefert das laufende Bild einer Kamera: Foto im Takt, Video, Dauerbild oder
/// den fremden Player. Muss mit `stopp()` beendet werden.
@MainActor @Observable
final class Quelle: Identifiable {
    enum Zustand { case laedt, da, ausgefallen }

    let id = UUID()
    let kamera: Kamera
    let klein: Bool
    private(set) var zustand = Zustand.laedt
    private(set) var bild: Bild?
    private(set) var bildnummer = 0
    private(set) var player: AVPlayer?
    private(set) var web: URL?
    /// Für die Bühne: eingeblendet oder noch im Vorlauf.
    var sichtbar = false

    /// Darf bei einem toten Stream der Player des Betreibers einspringen?
    @ObservationIgnored private let ersatz: Bool
    @ObservationIgnored var beiWechsel: ((Quelle) -> Void)?
    @ObservationIgnored private var lauf: Task<Void, Never>?

    init(_ kamera: Kamera, klein: Bool, ersatz: Bool = false) {
        self.kamera = kamera
        self.klein = klein
        self.ersatz = ersatz
    }

    var live: Bool { player != nil || (kamera.art == .dauerbild && bild != nil) }

    func start() {
        guard lauf == nil else { return }
        lauf = Task { [weak self] in await self?.laufe() }
    }

    func stopp() {
        lauf?.cancel()
        lauf = nil
        if let player { Self.raeumeAb(player) }
        player = nil
        web = nil
        if bild == nil { zustand = .laedt }
    }

    /// Abseits des Hauptfadens, siehe `Laufuhr`.
    private static func raeumeAb(_ p: AVPlayer) {
        DispatchQueue.global(qos: .utility).async {
            p.pause()
            p.replaceCurrentItem(with: nil)
        }
    }

    private func setze(_ neu: Zustand) {
        guard zustand != neu else { return }
        zustand = neu
        beiWechsel?(self)
    }

    private func laufe() async {
        switch kamera.art {
        case .foto: await fotos()
        case .video: await video()
        case .dauerbild: await dauerbild()
        case .web: zeigeWeb()
        }
    }

    private func zeigeWeb() {
        web = kamera.player
        setze(web == nil ? .ausgefallen : .da)
    }

    private func nimm(_ neu: Bild) {
        // Unveränderte Fotos nicht noch einmal überblenden.
        guard neu.daten != bild?.daten else { return }
        bild = neu
        bildnummer += 1
        setze(.da)
    }

    private func fotos() async {
        guard let gross = kamera.foto else { return }
        let adresse = klein ? kamera.klein ?? gross : gross
        var fehler = 0
        while !Task.isCancelled {
            do {
                let neu = try await Bildholer.hole(adresse, breite: klein ? 900 : 3840)
                guard !Task.isCancelled else { return }
                nimm(neu)
                fehler = 0
            } catch {
                guard !Task.isCancelled else { return }
                fehler += 1
                if bild == nil, fehler == 3 { setze(.ausgefallen) }
            }
            try? await Task.sleep(for: .seconds(bild == nil && fehler < 3 ? 2 : max(kamera.takt ?? 60, 10)))
        }
    }

    private func dauerbild() async {
        guard let adresse = kamera.mjpeg else { return }
        var fehler = 0
        while !Task.isCancelled {
            var kam = false
            for await daten in Dauerbild.bilder(adresse) {
                guard !Task.isCancelled else { return }
                let breite = klein ? 900 : 1920
                guard let neu = await Task.detached(operation: { try? Bildholer.entpacke(daten, breite: breite) }).value else { continue }
                guard !Task.isCancelled else { return }
                kam = true
                nimm(neu)
            }
            fehler = kam ? 0 : fehler + 1
            if fehler == 3 { setze(.ausgefallen) }
            try? await Task.sleep(for: .seconds(fehler < 3 ? 2 : 60))
        }
    }

    private func video() async {
        guard let adresse = kamera.stream else { return }
        var fehler = 0
        while !Task.isCancelled, fehler < 3 {
            let item = AVPlayerItem(url: adresse)
            if klein { item.preferredMaximumResolution = CGSize(width: 960, height: 540) }
            let p = AVPlayer(playerItem: item)
            let uhr = Laufuhr(p, item)
            p.play()
            player = p
            // „Bereit“ allein täuscht (Bad Harzburg): Es zählt, ob die Zeit läuft.
            var alt = 0, still = 0, gelaufen = 0
            while !Task.isCancelled, !uhr.gescheitert, still < (gelaufen > 0 ? 40 : 24) {
                try? await Task.sleep(for: .milliseconds(500))
                if uhr.schlaege > max(alt, 1) {
                    still = 0
                    gelaufen += 1
                    setze(.da)
                } else {
                    still += 1
                    // Nach dem Hintergrund hält iOS Videos an.
                    if uhr.steht { p.play() }
                }
                alt = uhr.schlaege
            }
            uhr.beende()
            guard !Task.isCancelled else { return }
            fehler = gelaufen > 120 ? 1 : fehler + 1
            Self.raeumeAb(p)
            player = nil
            try? await Task.sleep(for: .seconds(1))
        }
        guard !Task.isCancelled else { return }
        player = nil
        if ersatz, kamera.player != nil { zeigeWeb() } else { setze(.ausgefallen) }
    }
}

/// Beobachtet einen Player, ohne ihn je zu befragen: `currentTime()` und Ähnliches
/// warten auf eine Sperre in MediaToolbox. Antwortet der Ton des Macs nicht, steht
/// sonst die ganze App (gemessen 31.12.2026).
private final class Laufuhr: @unchecked Sendable {
    private let sperre = NSLock()
    private var zahl = 0, letzte = -1.0, fehlschlag = false, pause = false
    private weak var player: AVPlayer?
    private var zeit: Any?
    private var beobachter: [NSKeyValueObservation] = []

    init(_ p: AVPlayer, _ item: AVPlayerItem) {
        player = p
        p.isMuted = true
        p.allowsExternalPlayback = false
        // Stumm: keine Raumklang-Abfrage beim Tonausgang, keine Tonspur.
        item.allowedAudioSpatializationFormats = []
        let schlange = DispatchQueue(label: "harzlive.laufuhr")
        zeit = p.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 4), queue: schlange) { [weak self] t in
            self?.schlag(t.seconds)
        }
        beobachter = [
            item.observe(\.status, options: [.initial, .new]) { [weak self] i, _ in
                if i.status == .failed { self?.mit { $0.fehlschlag = true } }
            },
            item.observe(\.tracks, options: [.new]) { i, _ in
                for s in i.tracks where s.assetTrack?.mediaType == .audio { s.isEnabled = false }
            },
            p.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
                let steht = p.timeControlStatus == .paused
                self?.mit { $0.pause = steht }
            },
        ]
    }

    private func mit<T>(_ tun: (Laufuhr) -> T) -> T { sperre.withLock { tun(self) } }
    private func schlag(_ s: Double) {
        mit { u in
            if s.isFinite, s > u.letzte + 0.05 { u.zahl += 1 }
            u.letzte = s
        }
    }
    var schlaege: Int { mit(\.zahl) }
    var gescheitert: Bool { mit(\.fehlschlag) }
    var steht: Bool { mit(\.pause) }

    func beende() {
        beobachter = []
        if let zeit { player?.removeTimeObserver(zeit) }
        zeit = nil
    }
}
