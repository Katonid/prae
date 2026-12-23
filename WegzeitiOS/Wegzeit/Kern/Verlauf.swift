import Foundation

/// Ein Track, aufgefädelt für den Schieberegler: Zu jeder Reglerstellung
/// gibt es genau einen Ort.
///
/// `achse` ist die Reglerstellung jedes Punktes – Sekunden seit dem Start,
/// oder Meter, wenn die Datei keine Uhrzeiten trägt.
struct Verlauf {
    /// Ab so vielen Sekunden ohne Punkt gilt eine Lücke als Pause.
    static let pausengrenze = 600.0

    let punkte: [Punkt]
    let achse: [Double]
    /// Zurückgelegte Meter bis zum Punkt.
    let strecke: [Double]
    let hatZeiten: Bool
    let hatPausen: Bool
    /// Beginnt an diesem Punkt ein neuer Abschnitt?
    private let neu: [Bool]

    /// Länge des Reglers.
    var laenge: Double { achse.last ?? 0 }
    var meter: Double { strecke.last ?? 0 }

    struct Stand {
        var ort: Punkt
        var strecke: Double
        /// m/s; `nil`, wo nicht aufgezeichnet wurde.
        var tempo: Double?
    }

    init(_ track: Track, pausenUeberspringen: Bool) {
        let mitZeit = track.hatZeiten
        var abschnitte = track.abschnitte
        if mitZeit {
            abschnitte = abschnitte.map(Self.zeitenErgaenzen).filter { !$0.isEmpty }
            // Rückwärts laufende Zeiten ließen den Regler rückwärts laufen.
            abschnitte.sort { $0[0].zeit! < $1[0].zeit! }
        }

        var punkte: [Punkt] = [], achse: [Double] = [], strecke: [Double] = [], neu: [Bool] = []
        var pausen = false
        for abschnitt in abschnitte {
            for (i, roh) in abschnitt.enumerated() {
                var p = roh
                guard let vorher = punkte.last else {
                    punkte.append(p); achse.append(0); strecke.append(0); neu.append(true)
                    continue
                }
                let weg = i == 0 ? 0 : vorher.abstand(zu: p)
                var schritt = weg
                if mitZeit {
                    p.zeit = max(p.zeit!, vorher.zeit!)
                    schritt = p.zeit! - vorher.zeit!
                    if schritt >= Self.pausengrenze {
                        pausen = true
                        if pausenUeberspringen { schritt = 0 }
                    }
                }
                punkte.append(p)
                achse.append(achse.last! + schritt)
                strecke.append(strecke.last! + weg)
                neu.append(i == 0)
            }
        }
        self.punkte = punkte
        self.achse = achse
        self.strecke = strecke
        self.neu = neu
        hatZeiten = mitZeit
        hatPausen = pausen
    }

    /// Der Stand an einer Reglerstellung, zwischen zwei Punkten gemittelt.
    /// Zwischen zwei ABSCHNITTEN bleibt der Punkt am Ende des ersten stehen:
    /// Wo nicht aufgezeichnet wurde, wird kein Weg behauptet.
    func stand(an stelle: Double) -> Stand {
        let i = max(0, ersterNach(stelle) - 1)
        var ort = punkte[i], weg = strecke[i]
        guard i + 1 < punkte.count, achse[i + 1] > achse[i] else {
            return Stand(ort: ort, strecke: weg, tempo: tempo(bei: i))
        }
        let b = punkte[i + 1]
        let f = min(1, max(0, (stelle - achse[i]) / (achse[i + 1] - achse[i])))
        if let a = ort.zeit, let e = b.zeit { ort.zeit = a + (e - a) * f }
        if neu[i + 1] {
            return Stand(ort: ort, strecke: weg, tempo: f == 0 ? tempo(bei: i) : nil)
        }
        var dl = b.laenge - ort.laenge
        if dl > 180 { dl -= 360 } else if dl < -180 { dl += 360 }  // Datumsgrenze
        ort.breite += (b.breite - ort.breite) * f
        ort.laenge += dl * f
        if ort.laenge > 180 { ort.laenge -= 360 } else if ort.laenge < -180 { ort.laenge += 360 }
        if let a = ort.hoehe, let e = b.hoehe { ort.hoehe = a + (e - a) * f }
        weg += (strecke[i + 1] - weg) * f
        return Stand(ort: ort, strecke: weg, tempo: tempo(bei: i))
    }

    /// Reglerstellung des nächsten bzw. vorigen aufgezeichneten Punktes.
    func naechster(nach stelle: Double) -> Double {
        let i = ersterNach(stelle)
        return i < achse.count ? achse[i] : laenge
    }

    func voriger(vor stelle: Double) -> Double {
        // Die erste Stelle, die nicht kleiner ist – eins davor.
        var a = 0, e = achse.count
        while a < e { let m = (a + e) / 2; if achse[m] < stelle { a = m + 1 } else { e = m } }
        return a > 0 ? achse[a - 1] : 0
    }

    /// Reglerstellung zu einer Uhrzeit.
    func stelle(zurZeit zeit: Double) -> Double {
        var a = 0, e = punkte.count
        while a < e { let m = (a + e) / 2; if punkte[m].zeit ?? 0 <= zeit { a = m + 1 } else { e = m } }
        guard a > 0 else { return 0 }
        guard a < punkte.count else { return laenge }
        return min(achse[a], achse[a - 1] + zeit - (punkte[a - 1].zeit ?? 0))
    }

    /// Index des ersten Punktes hinter `stelle` (binäre Suche).
    private func ersterNach(_ stelle: Double) -> Int {
        var a = 0, e = achse.count
        while a < e { let m = (a + e) / 2; if achse[m] <= stelle { a = m + 1 } else { e = m } }
        return a
    }

    /// Tempo über mindestens 10 Sekunden rund um den Punkt. Von einem
    /// Sekundenpunkt zum nächsten gemessen spränge es mit dem Messrauschen.
    private func tempo(bei i: Int) -> Double? {
        guard hatZeiten else { return nil }
        var a = i, e = i
        while punkte[e].zeit! - punkte[a].zeit! < 10 {
            let vor = e + 1 < punkte.count && !neu[e + 1]
            let zurueck = a > 0 && !neu[a]
            guard vor || zurueck else { break }
            if vor { e += 1 }
            if zurueck { a -= 1 }
        }
        let dauer = punkte[e].zeit! - punkte[a].zeit!
        return dauer > 0 ? (strecke[e] - strecke[a]) / dauer : nil
    }

    /// Fehlt einzelnen Punkten die Uhrzeit, wird sie zwischen den Nachbarn
    /// nach der Strecke verteilt; am Rand gilt die nächste bekannte. Ein
    /// Abschnitt ganz ohne Zeiten fällt weg – er hätte keine Stelle am Regler.
    private static func zeitenErgaenzen(_ alt: [Punkt]) -> [Punkt] {
        let bekannt = alt.indices.filter { alt[$0].zeit != nil }
        guard let erster = bekannt.first, let letzter = bekannt.last else { return [] }
        guard bekannt.count < alt.count else { return alt }
        var p = alt
        for i in 0..<erster { p[i].zeit = alt[erster].zeit }
        for i in (letzter + 1)..<max(letzter + 1, alt.count) { p[i].zeit = alt[letzter].zeit }
        for (a, e) in zip(bekannt, bekannt.dropFirst()) where e - a > 1 {
            var wege = [0.0]
            for i in a + 1...e { wege.append(wege.last! + alt[i - 1].abstand(zu: alt[i])) }
            for i in a + 1..<e {
                let f = wege.last! > 0 ? wege[i - a] / wege.last! : 0
                p[i].zeit = alt[a].zeit! + (alt[e].zeit! - alt[a].zeit!) * f
            }
        }
        return p
    }
}
