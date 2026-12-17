// Prüft den Rechnungsleser an nachgebauten Arztrechnungen — ohne iPhone.
//
// Aufruf (Linux oder Mac, Swift 6):   sh BelegmappeiOS/Tests/pruefen.sh
//
// Die Texte sind so geschrieben, wie die Texterkennung sie zeilenweise
// liefert: Spalten einer Tabellenzeile stehen in EINER Zeile, durch
// Leerzeichen getrennt; Kopf, Anschrift und Fußzeile je für sich.

import Foundation

var fehler = 0
var geprueft = 0

func erwarte<T: Equatable>(_ name: String, _ ist: T?, _ soll: T?, _ fall: String) {
    geprueft += 1
    if ist != soll {
        fehler += 1
        print("✗ \(fall) – \(name): erwartet \(soll.map { "\($0)" } ?? "nil"), gelesen \(ist.map { "\($0)" } ?? "nil")")
    }
}

let heute = Kalendertag(jahr: 2026, monat: 12, tag: 17)!
func tag(_ t: Int, _ m: Int, _ j: Int) -> Kalendertag { Kalendertag(jahr: j, monat: m, tag: t)! }

// MARK: 1. Internist, Rechnung direkt von der Praxis

let internist = """
Dr. med. Andreas Huber · Facharzt für Innere Medizin · Leopoldstr. 12 · 80802 München
Herrn
Thomas Beispiel
Musterweg 5
81375 München
Dr. med. Andreas Huber
Facharzt für Innere Medizin
Telefon 089 123456
München, den 03.12.2026
Rechnung Nr. 2026-1187
Patient: Thomas Beispiel, geb. 14.05.1975
Diagnose: Hypertonie, Verdacht auf Fettleber
Datum GOÄ Leistung Faktor Betrag
12.11.2026 1 Beratung, auch telefonisch 2,3 10,72
12.11.2026 7 Vollständige körperliche Untersuchung 2,3 21,45
12.11.2026 410 Ultraschalluntersuchung eines Organs 2,3 26,81
12.11.2026 250 Blutentnahme 1,8 4,20
19.11.2026 651 EKG in Ruhe 1,8 14,75
Rechnungsbetrag 77,93 €
Bitte überweisen Sie den Betrag innerhalb von 30 Tagen nach Erhalt der Rechnung.
Bankverbindung: Stadtsparkasse München IBAN DE89 3704 0044 0532 0130 00 BIC COBADEFFXXX
"""

var v = Rechnungsleser.lesen(internist, heute: heute)
erwarte("Aussteller", v.aussteller, "Dr. med. Andreas Huber", "Internist")
erwarte("Abrechnungsstelle", v.abrechnungsstelle, nil, "Internist")
erwarte("Datum", v.rechnungsdatum, tag(3, 12, 2026), "Internist")
erwarte("Nummer", v.rechnungsnummer, "2026-1187", "Internist")
erwarte("Betrag", v.betragCent, 7793, "Internist")
erwarte("Frist", v.zahlungsfristTage, 30, "Internist")
erwarte("Fällig", v.faelligAm, tag(2, 1, 2027), "Internist")
erwarte("angenommen", v.faelligAngenommen, false, "Internist")
erwarte("IBAN", v.iban, "DE89 3704 0044 0532 0130 00", "Internist")
erwarte("BIC", v.bic, "COBADEFFXXX", "Internist")
erwarte("Patient", v.patient, "Thomas Beispiel", "Internist")
erwarte("Behandlung", v.behandlung, "12.11.2026 – 19.11.2026", "Internist")
erwarte("Leistung", v.leistung, "Innere Medizin: Beratung, Untersuchung, Labor, Ultraschall", "Internist")

// MARK: 2. Über eine privatärztliche Verrechnungsstelle

let pvs = """
PVS bayern GmbH · Arnulfstraße 31 · 80636 München
Frau
Sabine Beispiel
Musterweg 5
81375 München
Rechnungsdatum Rechnungsnummer Kundennummer
28.11.2026 R-55120934 774512
Liquidation für ärztliche Leistungen
Leistungserbringer: Dr. med. Petra Wolf, Hautärztin
Behandelte Person: Sabine Beispiel
Behandlungszeitraum: 04.11.2026 - 04.11.2026
Ziffer Bezeichnung Anzahl Faktor EUR
1 Beratung 1 2,3 10,72
750 Auflichtmikroskopie (Dermatoskopie) 1 2,3 30,83
Gesamtbetrag 41,55 EUR
Zahlbar bis zum 28.12.2026 ohne Abzug.
Zahlungsempfänger: PVS bayern GmbH
IBAN: DE20 7002 0270 0000 1234 56   BIC: HYVEDEMMXXX
"""

v = Rechnungsleser.lesen(pvs, heute: heute)
erwarte("Aussteller", v.aussteller, "Dr. med. Petra Wolf", "PVS")
erwarte("Abrechnungsstelle", v.abrechnungsstelle, "PVS bayern GmbH", "PVS")
erwarte("Datum", v.rechnungsdatum, tag(28, 11, 2026), "PVS")
erwarte("Nummer", v.rechnungsnummer, "R-55120934", "PVS")
erwarte("Betrag", v.betragCent, 4155, "PVS")
erwarte("Fällig", v.faelligAm, tag(28, 12, 2026), "PVS")
erwarte("Empfänger", v.empfaenger, "PVS bayern GmbH", "PVS")
erwarte("Patient", v.patient, "Sabine Beispiel", "PVS")
erwarte("Behandlung", v.behandlung, "04.11.2026", "PVS")
erwarte("Leistung", v.leistung, "Beratung, Hautkrebsvorsorge", "PVS")

// MARK: 3. Zahnarzt, Datum ausgeschrieben, Zahlungsziel ohne Angabe

let zahnarzt = """
Zahnarztpraxis Dr. Lena Brandt
Hauptstraße 8, 82110 Germering
Tel. 089 8402211
Herrn
Max Beispiel
Musterweg 5
81375 München
Germering, 10. Dezember 2026
Liquidation Nr. 6634
Leistungen nach GOZ
05.12.26 1040 Professionelle Zahnreinigung 28 Zähne 3,5 88,48
05.12.26 0010 Eingehende Untersuchung 2,3 12,94
Zwischensumme 101,42
Summe 101,42 EUR
IBAN DE12 5001 0517 0648 4898 90
"""

v = Rechnungsleser.lesen(zahnarzt, heute: heute)
erwarte("Aussteller", v.aussteller, "Zahnarztpraxis Dr. Lena Brandt", "Zahnarzt")
erwarte("Datum", v.rechnungsdatum, tag(10, 12, 2026), "Zahnarzt")
erwarte("Nummer", v.rechnungsnummer, "6634", "Zahnarzt")
erwarte("Betrag", v.betragCent, 10142, "Zahnarzt")
erwarte("Fällig", v.faelligAm, tag(9, 1, 2027), "Zahnarzt")
erwarte("angenommen", v.faelligAngenommen, true, "Zahnarzt")
erwarte("IBAN", v.iban, "DE12 5001 0517 0648 4898 90", "Zahnarzt")
erwarte("Behandlung", v.behandlung, "05.12.2026", "Zahnarzt")
erwarte("Leistung", v.leistung, "Untersuchung, Zahnreinigung", "Zahnarzt")

// MARK: 4. Labor, OCR-Fehler in der IBAN (O statt 0)

let labor = """
Labor Dr. Schreiber MVZ GmbH
Medizinisches Versorgungszentrum für Laboratoriumsmedizin
Rechnung
Rg.-Nr.: L 2611-0452 Datum: 01.12.2026
Patient: Max Beispiel
Einsender: Dr. med. Andreas Huber
3550 Blutbild 1,15 4,02
3561 CRP 1,15 10,05
4030 TSH 1,15 16,76
Zu zahlender Betrag: 30,83 €
Bitte begleichen Sie die Rechnung binnen 14 Tagen.
IBAN DE89 37O4 OO44 O532 O13O OO
"""

v = Rechnungsleser.lesen(labor, heute: heute)
erwarte("Aussteller", v.aussteller, "Labor Dr. Schreiber MVZ GmbH", "Labor")
erwarte("Datum", v.rechnungsdatum, tag(1, 12, 2026), "Labor")
erwarte("Betrag", v.betragCent, 3083, "Labor")
erwarte("Frist", v.zahlungsfristTage, 14, "Labor")
erwarte("Fällig", v.faelligAm, tag(15, 12, 2026), "Labor")
erwarte("IBAN", v.iban, "DE89 3704 0044 0532 0130 00", "Labor")
erwarte("Leistung", v.leistung, "Labor", "Labor")

// MARK: Grundtypen

erwarte("Geld 1", Geld.cent(aus: "1.234,56 €"), 123456, "Geld")
erwarte("Geld 2", Geld.cent(aus: "12.5"), 1250, "Geld")
erwarte("Geld 3", Geld.cent(aus: "1.234"), 123400, "Geld")
erwarte("Geld 4", Geld.cent(aus: "EUR 7"), 700, "Geld")
erwarte("Geld 5", Geld.cent(aus: "abc"), nil, "Geld")
erwarte("Text", Geld.text(123456), "1.234,56 €", "Geld")
erwarte("Anteil", Geld.anteil(7793, prozent: 70), 5455, "Geld")
erwarte("Tage", tag(3, 12, 2026).tage(bis: tag(2, 1, 2027)), 30, "Kalender")
erwarte("29.2.", Kalendertag(jahr: 2027, monat: 2, tag: 29), nil, "Kalender")
erwarte("IBAN falsch", Rechnungsleser.ibanGueltig("DE89370400440532013001"), false, "IBAN")

print("\(geprueft - fehler) von \(geprueft) Prüfungen bestanden.")
exit(fehler == 0 ? 0 : 1)
