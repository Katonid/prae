#!/usr/bin/env python3
"""Erfundene Testdaten für die Vereinsverwaltung (keine echten Personen).

Schreibt SQL auf die Standardausgabe:
    python3 testdaten-erzeugen.py | mariadb kermel
"""
import random
from datetime import date, datetime, timedelta

random.seed(7)

NAMEN = [("Muster", "Erika", "Frau"), ("Beispiel", "Hans", "Herr"), ("Schäfer", "Jürgen", "Herr"),
         ("Özdemir", "Ayşe", "Frau"), ("Krüger", "Monika", "Frau"), ("Zimmermann", "Peter", "Herr"),
         ("Albrecht", "Sabine", "Frau"), ("Weiß", "Klaus", "Herr"), ("Hoffmann", "Ute", "Frau"),
         ("Lange", "Dieter", "Herr"), ("Ernst", "Gabi", "Frau"), ("Vogel", "Thomas", "Herr"),
         ("Neumann", "Petra", "Frau"), ("Busch", "Rainer", "Herr")]
ORTE = [("47058", "Duisburg"), ("40210", "Düsseldorf"), ("45127", "Essen"), ("47798", "Krefeld")]
STATUS = ["Mitglied"] * 10 + ["Ehrenmitglied", "Jugend", "passiv", "Mitglied"]


def q(v):
    if v is None:
        return "NULL"
    if isinstance(v, (int, float)):
        return str(v)
    return "'" + str(v).replace("\\", "\\\\").replace("'", "''") + "'"


def insert(tabelle, zeilen):
    if not zeilen:
        return
    spalten = list(zeilen[0].keys())
    print(f"INSERT INTO `{tabelle}` ({', '.join('`'+s+'`' for s in spalten)}) VALUES")
    print(",\n".join("(" + ", ".join(q(z[s]) for s in spalten) + ")" for z in zeilen) + ";")


mitglieder, plaetze, pacht, zaehler, verbrauch = [], [], [], [], []
stunden, abrechnung, guthaben, umsatz, beitraege = [], [], [], [], []
for i, (name, vorname, anrede) in enumerate(NAMEN):
    nr = f"{(i + 1) * 3:04d}"
    token = f"C{100200 + i * 17}"
    plz, ort = ORTE[i % len(ORTE)]
    geb = date(1945 + i * 4, 1 + i % 12, 1 + (i * 3) % 27)
    eintritt = date(1985 + i * 2, 1 + (i * 5) % 12, 1)
    pflicht = "nein" if STATUS[i] in ("Ehrenmitglied", "passiv") else "ja"
    hat_pacht = i % 3 != 2
    mitglieder.append(dict(
        mitgliedsnr=nr, token=token, anrede=anrede,
        briefanrede=("Liebe " if anrede == "Frau" else "Lieber ") + vorname,
        name=name, vorname=vorname, geburtstag=geb.isoformat(),
        adresse=f"{['Rhein', 'Haupt', 'Garten', 'Wiesen'][i % 4]}straße {i + 3}", plz=plz, ort=ort,
        telefon=f"0203 {550000 + i * 111}", mobil=f"0171 {7000000 + i * 3571}" if i % 2 == 0 else "",
        email=f"{vorname.lower()}.{name.lower()}@example.org".replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ş", "s").replace("ß", "ss").replace("ä", "ae").replace("Ö", "oe"),
        personenstand=random.choice(["verheiratet", "ledig", "verwitwet"]), beruf=random.choice(["Rentner/in", "Elektriker", "Lehrerin", "Kaufmann", ""]),
        status=STATUS[i], arbeitspflicht=pflicht, soll=6.00 if pflicht == "ja" else 0.00,
        partner_name=name if i % 3 == 0 else "", partner_vorname="Partner" if i % 3 == 0 else "",
        eintritt=eintritt.strftime("%d.%m.%Y"), austritt="", pacht="ja" if hat_pacht else "nein",
        bild="standard.jpg", iban=f"DE{10 + i}3705019800{1000000 + i * 4711:08d}"[:22], bic="COLSDE33XXX",
        inhaber_name=name, inhaber_vorname=vorname, mandat=f"MAND-{nr}", ausgestellt=eintritt.strftime("%d.%m.%Y"),
        erstlastschrift="nein", bemerkungen="Hat den Schlüssel für das Bootshaus." if i == 1 else None))
    beitraege.append(dict(mitgliedsnr=nr, beitrag=120.00, schliessfach=24.00 if i % 4 == 0 else 0, liegenfach=0,
                          torsender=10.00 if i % 2 == 0 else 0, summe=120 + (24 if i % 4 == 0 else 0) + (10 if i % 2 == 0 else 0)))
    if hat_pacht:
        platz = f"A{i + 1:02d}"
        plaetze.append(dict(platznr=platz, terasse=["oben", "mitte", "unten"][i % 3], stand="", objekt="Stellplatz",
                            eignung="Wohnwagen bis 7 m", belegung="belegt", mitgliedsnr=nr, jahrespacht=342.50,
                            anteil_pacht=1.0, anteil_monate=12, lagebild=None, sort=i + 1, bemerkung=None))
        pacht.append({"mitgliedsnr": nr, **{k: v for j in range(1, 5) for k, v in {
            f"objekt_{j}": "Stellplatz" if j == 1 else "", f"platznr_{j}": platz if j == 1 else "",
            f"pacht_{j}": 342.50 if j == 1 else 0, f"faktor_{j}": 1.0 if j == 1 else 0, f"monate_{j}": 12 if j == 1 else 0,
            f"summe_{j}": 342.50 if j == 1 else 0}.items()}, "gesamt": 342.50})
        alt = 10000 + i * 731
        kwh = 400 + i * 37
        zaehler.append(dict(platznr=platz, mitgliedsnr=nr, zaehlernr=f"Z-{55100 + i}", faktor=1.0, stromhaus=1 + i % 3,
                            sort=i + 1, zaehler_neu=alt + kwh, datum_neu="2026-10-03", zaehler_alt=alt,
                            datum_alt="2025-10-04", kwh_neu=kwh, kwh_alt=kwh - 25, preis_kWh=0.36, betrag=round(kwh * 0.36, 2)))
        verbrauch.append({"mitgliedsnr": nr, "platznr_1": platz, "zaehler_neu_1": alt + kwh, "zaehler_alt_1": alt,
                          "kwh_1": kwh, "faktor_1": 1.0, "betrag_1": round(kwh * 0.36, 2), "gesamt": round(kwh * 0.36, 2)})
    for jahr in (2025, 2026):
        for k in range(random.randint(0, 4)):
            d = date(jahr, random.randint(3, 10), random.randint(1, 28))
            h = random.choice([1.5, 2, 2.5, 3, 4])
            stunden.append(dict(datum=d.isoformat(), von_uhrzeit="09:00:00", bis_uhrzeit=f"{9 + int(h):02d}:{'30' if h % 1 else '00'}:00",
                                mitgliedsnr=nr, objekt=random.choice(["Steg", "Platz", "Vereinsheim", "Hecke"]),
                                taetigkeit=random.choice(["Rasen mähen", "Steg streichen", "Küche putzen", "Hecke schneiden"]), stunden=h))
    abrechnung.append(dict(mitgliedsnr=nr, mandat=f"MAND-{nr}", arbeitspflicht=pflicht, soll=6.0, stunden=4.0,
                           uebertrag=0.0, differenz=2.0, summe=30.00))
    guthaben.append(dict(token=token, guthaben=round(random.uniform(-6, 60), 2), name=name, vorname=vorname,
                         status="Mitglied", snapshot=0))

guthaben.append(dict(token="G900001", guthaben=12.50, name="Gast", vorname="Wochenende", status="Gast", snapshot=0))

produkte = [dict(sort=f"{i:02d}", produktnr=f"P{i:02d}", produkt=p, preis=pr, bild=None)
            for i, (p, pr) in enumerate([("Pils 0,33", 1.50), ("Wasser 0,5", 1.00), ("Cola 0,33", 1.50),
                                          ("Schokoriegel", 1.00), ("Kaffee", 1.20), ("Eis am Stiel", 1.50)], start=1)]
start = datetime(2026, 5, 1, 12, 0)
for k in range(80):
    g = random.choice(guthaben)
    p = random.choice(produkte)
    a = random.choice([1, 1, 1, 2, 3])
    umsatz.append(dict(token=g["token"], anzahl=a, produktnr=p["produktnr"], preis=round(p["preis"] * a, 2), info="nein",
                       timestamp=(start + timedelta(hours=k * 41)).strftime("%Y-%m-%d %H:%M:%S")))
summen = {}
for u in umsatz:
    s = summen.setdefault(u["produktnr"], [0, 0.0])
    s[0] += u["anzahl"]
    s[1] += u["preis"]

# freie Plätze zum Vergleich
for j in range(3):
    plaetze.append(dict(platznr=f"B{j + 1:02d}", terasse="unten", stand="", objekt="Stellplatz", eignung="Zelt",
                        belegung="frei", mitgliedsnr="0000", jahrespacht=342.50, anteil_pacht=1.0, anteil_monate=12,
                        lagebild=None, sort=50 + j, bemerkung="am Wasser" if j == 0 else None))

ehemalig = dict(mitglieder[0])
ehemalig.update(mitgliedsnr="0999", name="Früher", vorname="Fritz", token="", austritt="31.12.2020", soll="06:00:00")

print("SET NAMES utf8mb4;")
for t in ["tbl_mitglieder", "tbl_mitglieder_ehemalig", "tbl_stellplaetze", "tbl_pacht", "tbl_stromzaehler",
          "tbl_stromverbrauch", "tbl_arbeitsstunden", "tbl_arbeitsstunden_abrechnung", "tbl_guthaben",
          "tbl_guthaben_gesperrt", "tbl_produkte", "tbl_umsatz", "tbl_umsatz_summen", "tbl_beitraege",
          "tbl_schliessfaecher", "tbl_torsender", "tbl_liegenfaecher", "tbl_feuerloescher", "tbl_gaspruefung"]:
    print(f"DELETE FROM `{t}`;")
insert("tbl_mitglieder", mitglieder)
insert("tbl_mitglieder_ehemalig", [ehemalig])
insert("tbl_stellplaetze", plaetze)
insert("tbl_pacht", pacht)
insert("tbl_stromzaehler", zaehler)
insert("tbl_stromverbrauch", verbrauch)
insert("tbl_arbeitsstunden", stunden)
insert("tbl_arbeitsstunden_abrechnung", abrechnung)
insert("tbl_guthaben", guthaben)
insert("tbl_guthaben_gesperrt", [dict(guthaben[3])])
insert("tbl_produkte", produkte)
insert("tbl_umsatz", umsatz)
insert("tbl_umsatz_summen", [dict(anzahl=v[0], produktnr=k, summe=round(v[1], 2)) for k, v in summen.items()])
insert("tbl_beitraege", beitraege)
insert("tbl_schliessfaecher", [dict(sfachnr=4, schluesselnr="S-04", belegung="belegt", mitgliedsnr="0003", kuendigung="")])
insert("tbl_torsender", [dict(snr=12, belegung="belegt", mitgliedsnr="0003", kuendigung="")])
insert("tbl_liegenfaecher", [dict(huette="Hütte 1", lfachnr=7, belegung="belegt", mitgliedsnr="0003", kuendigung="30.09.2026")])
insert("tbl_feuerloescher", [dict(datum="2026-04-11", mitgliedsnr="0003", platznr="A01", terasse="oben", sort=1, feuerloescher="ja", fl_pruefung="ja")])
insert("tbl_gaspruefung", [dict(datum="2026-04-11", mitgliedsnr="0003", platznr="A01", terasse="oben", sort=1, gasgeraet="ja", gas_pruefung="nein")])
