import Foundation

// Baut eine Beispielmappe und schreibt sie nach argv[1].
// Geprüft wird sie anschließend in Python (Tests/tabelle-pruefen.py).

func tag(_ s: String) -> Kalendertag {
    let t = s.split(separator: "-").map { Int($0)! }
    return Kalendertag(jahr: t[0], monat: t[1], tag: t[2])!
}
func zeit(_ s: String) -> Date { tag(s).datum }

let anna = Person(name: "Anna Beispiel", beihilfeProzent: 50, kasse: "Debeka", beihilfestelle: "LBV Stuttgart")
let ben = Person(name: "Ben Beispiel", beihilfeProzent: 80, farbe: 2, kasse: "Debeka")

var liste: [Rechnung] = []
func neu(_ p: Person, _ arzt: String, _ stelle: String, _ leistung: String, _ datum: String,
         _ cent: Int, _ ziel: String, angenommen: Bool = false) -> Rechnung {
    var r = Rechnung(personID: p.id)
    r.aussteller = arzt; r.abrechnungsstelle = stelle; r.leistung = leistung
    r.rechnungsdatum = tag(datum); r.betragCent = cent; r.faelligAm = tag(ziel)
    r.faelligAngenommen = angenommen
    r.rechnungsnummer = "R-\(cent)"
    return r
}

var a = neu(anna, "Dr. med. Klaus Hartmann", "", "Innere Medizin · Untersuchung, Labor", "2026-11-03", 7793, "2026-12-03")
liste.append(a)   // überfällig
a = neu(anna, "Dr. med. Petra Wolf", "PVS Baden-Württemberg", "Dermatologie · Hautkrebs-Screening", "2026-12-01", 12450, "2026-12-20")
liste.append(a)   // bald fällig
a = neu(ben, "Zahnarztpraxis Dr. Sommer & Partner", "", "Zahnmedizin · Füllung, Röntgen <OPG>", "2026-10-12", 34210, "2026-11-11")
a.bezahltAm = zeit("2026-11-05"); a.kasseEingereichtAm = zeit("2026-11-06"); a.beihilfeEingereichtAm = zeit("2026-11-06")
liste.append(a)   // Erstattung offen
a = neu(anna, "Labor Dr. Klein MVZ", "", "Laboratoriumsmedizin", "2026-09-15", 4512, "2026-10-15", angenommen: true)
a.bezahltAm = zeit("2026-09-20"); a.kasseErstattetAm = zeit("2026-10-01"); a.kasseErstattetCent = 2256
a.beihilfeErstattetAm = zeit("2026-10-10"); a.beihilfeErstattetCent = 2000
a.notiz = "Beihilfe hat 2,56 € gekürzt\n(Steigerungsfaktor)"
liste.append(a)   // erledigt
a = neu(ben, "Kinderarztpraxis Am Park", "", "Kinderheilkunde · U-Untersuchung", "2025-12-20", 9800, "2026-01-19")
a.bezahltAm = zeit("2026-01-10"); a.kasseErstattetAm = zeit("2026-02-01"); a.kasseErstattetCent = 1960
a.beihilfeErstattetAm = zeit("2026-02-03"); a.beihilfeErstattetCent = 7840
liste.append(a)   // erledigt, Vorjahr

let e = Tabellenexport.arbeitsmappe(rechnungen: liste, personen: [anna, ben], auswahl: "Alle Rechnungen · Alle Personen",
                                    vorlauf: 7, heute: tag("2026-12-17"), erstellt: zeit("2026-12-17"))
try! e.daten.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
print("anzahl=\(e.anzahl) summe=\(e.summeCent)")
print(Tabellenexport.dateiname(teile: ["Offen", "Anna/Ben"], heute: tag("2026-12-17")))
// Leere Auswahl darf nicht abstürzen
let leer = Tabellenexport.arbeitsmappe(rechnungen: [], personen: [anna], auswahl: "Archiv", heute: tag("2026-12-17"))
try! leer.daten.write(to: URL(fileURLWithPath: CommandLine.arguments[1] + ".leer.xlsx"))
