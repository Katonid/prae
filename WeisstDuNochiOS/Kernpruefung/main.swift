import Foundation

var fehler = 0
func pruefe(_ was: String, _ ok: Bool) { print(ok ? "ok    " : "FEHLER", was); if !ok { fehler += 1 } }
func f(_ j: Int, _ m: Int, _ t: Int, _ id: String = "", _ geraet: String = "") -> Aufnahme {
    Aufnahme(id: id.isEmpty ? "\(j)-\(m)-\(t)" : id, tag: Kalendertag(j, m, t), uhrzeit: "12:00",
             istVideo: false, istLive: false, form: 1, geraet: geraet)
}

pruefe("Tagesnummer 1.1.1970", Kalendertag(1970, 1, 1).nr == 0)
pruefe("Tagesnummer 29.2.2024", Kalendertag(2024, 2, 29).nr == 19_782)
pruefe("Hin und zurück über 160 Jahre",
       (-20_000...40_000).allSatisfy { Kalendertag(1970, 1, 1).verschoben(um: $0).nr == $0 })
let spaet = Date(timeIntervalSince1970: 1_753_239_600)  // 23.7.2025, 03:00 UTC
pruefe("Zeitzone der Aufnahme zählt", Kalendertag(spaet, zone: TimeZone(identifier: "America/Vancouver")!).tag == 22)

let heute = Kalendertag(2026, 12, 30)
var b = Plan.blatt(fuer: heute, aus: [f(2020, 12, 30, "a"), f(2025, 12, 30), f(2020, 12, 30, "b"), f(2024, 12, 29), f(2026, 12, 30)])
pruefe("Genauer Tag: zwei Jahre, jüngstes zuerst", b.abstand == 0 && b.gruppen.map(\.jahre) == [1, 6])
pruefe("Zwei Aufnahmen in einem Jahr", b.gruppen[1].aufnahmen.count == 2)
b = Plan.blatt(fuer: heute, aus: [f(2022, 12, 31), f(2022, 1, 1), f(2023, 12, 20)])
pruefe("Leerer Tag: nur Früheres, nie der Tag von morgen", b.aufnahmen.map(\.tag) == [Kalendertag(2023, 12, 20)])
pruefe("Überschrift bei Abstand", b.gruppen[0].ueberschrift == "Vor 3 Jahren, 10 Tage früher")
b = Plan.blatt(fuer: Kalendertag(2027, 1, 1), aus: [f(2025, 12, 31)])
pruefe("Neujahr sieht Silvester", b.gruppen.first?.ueberschrift == "Vor einem Jahr, einen Tag früher")
pruefe("29. Februar erscheint am 28.", Plan.blatt(fuer: Kalendertag(2027, 2, 28), aus: [f(2024, 2, 29)]).aufnahmen.first?.abstand == 0)
pruefe("29. Februar im Schaltjahr am 29.", Plan.blatt(fuer: Kalendertag(2028, 2, 29), aus: [f(2024, 2, 29)]).aufnahmen.first?.abstand == 0)
pruefe("Laufendes Jahr ist keine Erinnerung", Plan.blatt(fuer: heute, aus: [f(2026, 12, 30), f(2026, 3, 1)]).aufnahmen.isEmpty)
pruefe("Nicht einmal ein Jahr her: noch nicht", Plan.blatt(fuer: heute, aus: [f(2025, 12, 31)]).aufnahmen.isEmpty)
pruefe("Leeres Album", Plan.blatt(fuer: heute, aus: []).aufnahmen.isEmpty)

// Kein Tagesblatt darf je etwas enthalten, dessen Jahrestag noch kommt.
let bunt = (0..<400).map { f(2015 + $0 % 11, 1 + $0 * 7 % 12, 1 + $0 * 13 % 28, "x\($0)") }
pruefe("Ein ganzes Jahr: nie ein Vorgriff", (0..<366).allSatisfy { n in
    let t = Kalendertag(2026, 1, 1).verschoben(um: n)
    return Plan.blatt(fuer: t, aus: bunt).aufnahmen.allSatisfy {
        $0.jahre >= 1 && $0.tag.jahrestag(in: $0.tag.jahr + $0.jahre).nr == t.nr - $0.abstand && $0.abstand >= 0
    }
})
pruefe("Zurück höchstens 10 Tage", Fenster.sichtbar(heute).count == 11 && Fenster.sichtbar(heute).last == Kalendertag(2026, 12, 20))
let spanne = Fenster.verteilt(heute)
pruefe("Ein Jahr im Voraus, heute zuerst", spanne.count == 377 && Set(spanne).count == 377 && spanne[0] == heute && spanne.last == Kalendertag(2027, 12, 31))
let album = bunt + [f(2026, 12, 30, "heute"), f(2024, 2, 29, "schalttag"), f(2026, 1, 1, "neujahr")]
pruefe("Jede Aufnahme des Albums liegt in der Cloud",
       Set(spanne.flatMap { Plan.blatt(fuer: $0, aus: album).aufnahmen.map(\.id) }) == Set(album.map(\.id)))

func blatt(_ a: [Aufnahme]) -> Tagesblatt { Tagesblatt(tag: heute, aufnahmen: a) }
var v = Plan.vereint(eigenes: blatt([f(2020, 12, 30, "a")]), vorhanden: blatt([f(2021, 12, 30, "h", "handy"), f(2019, 12, 30, "weg", "mac")]), geraet: "mac", uebernimmt: true)
pruefe("Mac behält Fotos vom iPhone, entfernt eigene alte", v.aufnahmen.map(\.id) == ["a", "h"])
v = Plan.vereint(eigenes: blatt([f(2021, 12, 30, "h")]), vorhanden: blatt([f(2021, 12, 30, "h", "handy")]), geraet: "mac", uebernimmt: true)
pruefe("Mac übernimmt, was er auch kennt", v.aufnahmen.map(\.geraet) == ["mac"])
v = Plan.vereint(eigenes: blatt([f(2021, 12, 30, "h")]), vorhanden: blatt([f(2021, 12, 30, "h", "mac")]), geraet: "handy", uebernimmt: false)
pruefe("iPhone lässt dem Mac seine", v.aufnahmen.map(\.geraet) == ["mac"])
var ersatz = f(2020, 12, 20, "e", "mac"); ersatz.abstand = 10
v = Plan.vereint(eigenes: blatt([f(2021, 12, 30, "neu")]), vorhanden: blatt([ersatz]), geraet: "handy", uebernimmt: false)
pruefe("Genauer Treffer verdrängt den Ersatz", v.aufnahmen.map(\.id) == ["neu"])
let hin = try! JSONDecoder().decode(Tagesblatt.self, from: JSONEncoder().encode(v))
pruefe("JSON hin und zurück", hin == v)

// Wunsch des Nutzers (31.12.2026): An einem leeren Tag bleibt das Foto des Vortages.
var bleibtStehen = true
let duenn = [f(2019, 1, 5, "a"), f(2021, 2, 28, "b"), f(2020, 2, 29, "c"), f(2018, 7, 1, "d"), f(2022, 7, 1, "e"), f(2015, 12, 28, "g")]
for n in 0..<800 {
    let t = Kalendertag(2026, 12, 31).verschoben(um: n), b = Plan.blatt(fuer: t, aus: duenn), davor = Plan.blatt(fuer: t.verschoben(um: -1), aus: duenn)
    if b.abstand > 0, Set(b.aufnahmen.map(\.id)) != Set(davor.aufnahmen.map(\.id)) { bleibtStehen = false }
}
pruefe("Leerer Tag zeigt weiter die Fotos des Vortages", bleibtStehen)
let uebersicht = Jahresuebersicht(duenn)
pruefe("366 Tage im Jahr", Set(Jahrestag.alle).count == 366)
pruefe("Übersicht zählt je Tag, jüngste zuerst", uebersicht.tage[Jahrestag(monat: 7, tag: 1)]?.map(\.id) == ["e", "d"])
pruefe("Belegte und leere Tage ergeben das Jahr", uebersicht.fehlende.count == 366 - 5 && uebersicht.luecken.map(\.anzahl).reduce(0, +) == 366 - 5)
pruefe("Lücken zusammengefasst", uebersicht.luecken.first?.text == "1. Januar bis 4. Januar" && uebersicht.luecken.last?.text == "29. Dezember bis 31. Dezember")
pruefe("Ersatz über den Jahreswechsel", uebersicht.ersatz(fuer: Jahrestag(monat: 1, tag: 2)) == Jahrestag(monat: 12, tag: 28))
exit(fehler == 0 ? 0 : 1)
