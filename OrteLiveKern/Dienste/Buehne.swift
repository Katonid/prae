import Observation
import os
import SwiftUI

/// Vorgaben in den UserDefaults, gemeinsam für Oberfläche und Dienste.
enum Vorgabe {
    static let dauer = "show.dauer", inhalt = "show.inhalt", uhr = "show.uhr"
    static let ausgelassen = "show.ausgelassen", autostart = "show.autostart"
    static let wach = "geraet.wach"

    static func registriere() {
        UserDefaults.standard.register(defaults: [dauer: 20, inhalt: "alles", uhr: false, ausgelassen: "", autostart: false, wach: true])
    }
    static var weg: Set<String> {
        Set((UserDefaults.standard.string(forKey: ausgelassen) ?? "").split(separator: ",").map(String.init))
    }
    static func passt(_ k: Kamera, inhalt: String) -> Bool {
        k.showtauglich && (inhalt == "alles" || k.istFoto == (inhalt == "fotos"))
    }
}

/// Die große Ansicht, von Hand oder als Fotoshow. Das nächste Bild lädt
/// unsichtbar vor und wird erst übergeblendet, wenn es wirklich da ist.
@MainActor @Observable
final class Buehne {
    private(set) var offen = false
    private(set) var show = false { didSet { Wachhalter.show = show } }
    private(set) var pause = false
    private(set) var ebenen: [Quelle] = []
    private(set) var vorn: Quelle?
    private(set) var meldung = ""
    private(set) var wartet = false

    @ObservationIgnored private var liste: [Kamera] = []
    @ObservationIgnored private var pos = 0
    @ObservationIgnored private var vor: Quelle?
    @ObservationIgnored private var vorPos = 0
    @ObservationIgnored private var faellig = true
    @ObservationIgnored private var takt: Task<Void, Never>?
    @ObservationIgnored private var vorlauf: Task<Void, Never>?
    @ObservationIgnored private var frist: Task<Void, Never>?

    /// Ältere Fotos sind stehengeblieben und kommen nicht in die Show.
    static let hoechstalter: TimeInterval = 3 * 3600
    static let blende = 1.6
    private static let protokoll = Logger(subsystem: Ort.kennung, category: "Buehne")
    private var dauer: Double { max(5, UserDefaults.standard.double(forKey: Vorgabe.dauer)) }

    func zeige(_ kamera: Kamera, aus kameras: [Kamera]) {
        // Schon offen (Widget angetippt): überblenden. Werden alle Ebenen auf einmal
        // ersetzt, bleibt die Ansicht schwarz.
        if offen {
            takt?.cancel()
            if show { show = false; Vollbild.aus() }
            liste = kameras
            pause = false
            faellig = true
            wartet = true
            lade(kameras.firstIndex(of: kamera) ?? 0, 1)
            return
        }
        raeume()
        liste = kameras
        show = false
        pause = false
        offen = true
        lade(kameras.firstIndex(of: kamera) ?? 0, 1)
    }

    func starteShow(aus kameras: [Kamera], beginn: Kamera? = nil) {
        let inhalt = UserDefaults.standard.string(forKey: Vorgabe.inhalt) ?? "alles"
        let weg = Vorgabe.weg
        var auswahl = kameras.filter { Vorgabe.passt($0, inhalt: inhalt) && !weg.contains($0.id) }.shuffled()
        // Alles abgewählt: lieber alles zeigen als eine leere Show.
        if auswahl.isEmpty { auswahl = kameras.filter(\.showtauglich).shuffled() }
        guard !auswahl.isEmpty else { return }
        if let beginn, let i = auswahl.firstIndex(of: beginn) { auswahl.swapAt(0, i) }
        raeume()
        liste = auswahl
        show = true
        pause = false
        offen = true
        Vollbild.an { [weak self] in if self?.show == true { self?.beende() } }
        lade(0, 1)
    }

    func beende() {
        guard offen else { return }
        let warShow = show
        offen = false
        show = false
        raeume()
        if warShow { Vollbild.aus() }
    }

    func schritt(_ richtung: Int) {
        guard offen else { return }
        takt?.cancel()
        let haengt = vor != nil && faellig
        faellig = true
        wartet = true
        if !haengt, richtung == 1, let vor {
            if vor.zustand == .da { blende() }
            return
        }
        lade((haengt ? vorPos : pos) + richtung, richtung)
    }

    func pausiere(_ an: Bool) {
        guard show else { return }
        pause = an
        guard vorn != nil else { return }   // das erste Bild soll trotzdem kommen
        if an { verwirf(); faellig = false; wartet = false }
        plane()
    }

    // MARK: Ablauf

    private func raeume() {
        for t in [takt, vorlauf, frist] { t?.cancel() }
        ebenen.forEach { $0.beiWechsel = nil; $0.stopp() }
        ebenen = []
        vorn = nil
        vor = nil
        meldung = ""
        pos = 0
        faellig = true
        wartet = true
    }

    private func verwirf() {
        frist?.cancel()
        guard let v = vor else { return }
        v.beiWechsel = nil
        v.stopp()
        ebenen.removeAll { $0.id == v.id }
        vor = nil
    }

    private func nach(_ sekunden: Double, _ tun: @escaping @MainActor () -> Void) -> Task<Void, Never> {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(sekunden))
            if !Task.isCancelled { tun() }
        }
    }

    private func lade(_ ziel: Int, _ richtung: Int, vergeblich: Int = 0) {
        verwirf()
        vorlauf?.cancel()
        let n = liste.count
        guard n > 0 else { return }
        if show, vergeblich >= n {
            meldung = "Zurzeit kommt kein Bild an. Neuer Versuch in 30 Sekunden."
            vorlauf = nach(30) { [weak self] in self?.lade(ziel, richtung) }
            return
        }
        vorPos = ((ziel % n) + n) % n
        let q = Quelle(liste[vorPos], klein: false, ersatz: !show)
        vor = q
        ebenen.append(q)
        let weiter: @MainActor () -> Void = { [weak self, weak q] in
            guard let self, let q, self.vor?.id == q.id else { return }
            Self.protokoll.notice("übersprungen: \(q.kamera.id, privacy: .public)")
            self.lade(ziel + richtung, richtung, vergeblich: vergeblich + 1)
        }
        q.beiWechsel = { [weak self] q in
            guard let self else { return }
            if self.vor?.id == q.id {
                let alt = q.bild?.aufnahme.map { Date().timeIntervalSince($0) > Self.hoechstalter } ?? false
                if self.show, q.zustand == .ausgefallen || alt { weiter(); return }
                self.frist?.cancel()
                // Von Hand gewählt: auch den Ausfall zeigen, mit Hinweis.
                if self.faellig { self.blende() }
            } else if self.vorn?.id == q.id {
                if q.zustand == .ausgefallen, self.show { self.schritt(1) } else { self.beschreibe() }
            }
        }
        if show { frist = nach(15, weiter) }
        q.start()
    }

    private func blende() {
        guard let q = vor else { return }
        let alt = vorn
        vor = nil
        vorn = q
        pos = vorPos
        faellig = false
        wartet = false
        let zeit = show ? Self.blende : 0.6
        withAnimation(.easeInOut(duration: zeit)) { q.sichtbar = true }
        beschreibe()
        Self.protokoll.notice("zeigt: \(q.kamera.id, privacy: .public)")
        if let alt {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(zeit + 0.2))
                alt.beiWechsel = nil
                alt.stopp()
                self?.ebenen.removeAll { $0.id == alt.id }
            }
        }
        plane()
    }

    private func beschreibe() {
        meldung = vorn?.zustand == .ausgefallen ? "Von dieser Kamera kommt gerade kein Bild." : ""
    }

    private func plane() {
        takt?.cancel()
        vorlauf?.cancel()
        guard show, !pause else { return }
        let d = dauer
        vorlauf = nach(max(Self.blende + 0.2, d - 10)) { [weak self] in
            guard let self, self.vor == nil else { return }
            self.lade(self.pos + 1, 1)
        }
        takt = nach(d) { [weak self] in
            guard let self else { return }
            self.faellig = true
            if self.vor?.zustand == .da { self.blende() }
        }
    }
}
