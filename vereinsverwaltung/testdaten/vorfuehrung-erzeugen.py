#!/usr/bin/env python3
"""Vorführdatenbank „vereinsdemo“ mit 20 erfundenen Mitgliedern (keine echten Personen).

Für die Vorführung vor dem Vorstand (Wunsch des Nutzers 12/2026): Singles,
Paare und Familien mit Kindern, Parzellen und Bootsplatz, Schließ- und
Liegenfächer, Torsender, Arbeitsstunden (voll, teilweise, gar nicht),
Stromverbrauch und Chip-Verkäufe aus der Küche.

Schreibt eine SQL-Datei, die in phpMyAdmin unter „Importieren“ eingelesen
wird. Sie legt die EIGENE Datenbank `vereinsdemo` an (Struktur wie
testdaten/struktur.sql + alle vv_-Tabellen der App) – die echte oder die
Test-Datenbank wird nicht angefasst. Am Ende bekommt der DB-Benutzer
`vereinsansicht` die Rechte darauf.

    python3 testdaten/vorfuehrung-erzeugen.py > vorfuehrung.sql
(`bauen.sh` macht daraus `vorfuehrdaten.zip`.)

Alle E-Mail-Adressen enden auf example.org (gibt es nicht), der
Mailversand ist nicht eingerichtet, IBANs haben die Bankleitzahl 12345678
(vergeben an keine Bank), die Gläubiger-ID ist die Beispiel-ID der
Bundesbank. Aus der Vorführung kann also nichts nach draußen gehen.
"""
import os
import random
import subprocess
from datetime import date, datetime, timedelta

DB = "vereinsdemo"
HIER = os.path.dirname(os.path.abspath(__file__))
APP = os.path.dirname(HIER)
random.seed(2026)


def q(v):
    if v is None:
        return "NULL"
    if isinstance(v, (int, float)):
        return f"{v:.2f}" if isinstance(v, float) else str(v)
    return "'" + str(v).replace("\\", "\\\\").replace("'", "''") + "'"


def insert(tabelle, zeilen):
    if not zeilen:
        return
    spalten = list(zeilen[0].keys())
    print(f"INSERT INTO `{tabelle}` ({', '.join('`' + s + '`' for s in spalten)}) VALUES")
    print(",\n".join("(" + ", ".join(q(z[s]) for s in spalten) + ")" for z in zeilen) + ";")


def iban(konto):
    """Gültige Prüfziffer, Bankleitzahl 12345678 (keiner Bank zugeteilt)."""
    bban = "12345678" + f"{konto:010d}"
    zahl = int(bban + "131400")  # D=13, E=14, Prüfziffer 00
    return f"DE{98 - zahl % 97:02d}{bban}"


def ascii_mail(text):
    for a, b in {"ä": "ae", "ö": "oe", "ü": "ue", "ß": "ss", "ı": "i"}.items():
        text = text.replace(a, b)
    return text.lower()


# ---------------------------------------------------------------- Haushalte
# (nr, anrede, vorname, name, geburtstag, personenstand, status, email, beruf)
# email: None = eigene Adresse vorname.name@example.org, "" = keine, sonst die Adresse
HAUSHALTE = [
    dict(strasse="Am Mühlengraben 14", plz="58453", ort="Witten", konto=4711001, personen=[
        ("0101", "Herr", "Stefan", "Brandt", "1979-04-12", "verheiratet", "Mitglied", None, "Elektriker"),
        ("0102", "Frau", "Julia", "Brandt", "1981-09-03", "verheiratet", "Mitglied", None, "Erzieherin"),
        ("0103", "", "Mia", "Brandt", "2014-06-21", "Kind", "Jugend", "", ""),
        ("0104", "", "Paul", "Brandt", "2017-02-08", "Kind", "Jugend", "", ""),
    ]),
    dict(strasse="Bergstraße 7", plz="58452", ort="Witten", konto=4711002, personen=[
        ("0105", "Herr", "Mehmet", "Yılmaz", "1972-11-30", "verheiratet", "Mitglied", "familie.yilmaz@example.org", "Busfahrer"),
        ("0106", "Frau", "Elif", "Yılmaz", "1975-01-17", "verheiratet", "Mitglied", "familie.yilmaz@example.org", "Verkäuferin"),
    ]),
    dict(strasse="Kortumstraße 88", plz="44801", ort="Bochum", konto=4711003, personen=[
        ("0107", "Frau", "Lena", "Kaiser", "1990-07-25", "ledig", "Mitglied", None, "Ingenieurin"),
    ]),
    dict(strasse="Uferweg 3", plz="58313", ort="Herdecke", konto=4711004, personen=[
        ("0108", "Herr", "Günter", "Wolf", "1946-03-02", "verwitwet", "Ehrenmitglied", None, "Rentner"),
    ]),
    dict(strasse="Lindenallee 22", plz="45525", ort="Hattingen", konto=4711005, personen=[
        ("0109", "Herr", "Andreas", "Schneider", "1976-05-14", "verheiratet", "Mitglied", None, "Schreiner"),
        ("0110", "Frau", "Katrin", "Schneider", "1978-12-01", "verheiratet", "Mitglied", None, "Bürokauffrau"),
        ("0111", "Herr", "Lukas", "Schneider", "2009-08-19", "ledig", "Jugend", None, "Schüler"),
    ]),
    dict(strasse="Ruhrdeich 5", plz="58455", ort="Witten", konto=4711006, personen=[
        ("0112", "Herr", "Tomasz", "Nowak", "1984-10-09", "verheiratet", "Mitglied", None, "Mechatroniker"),
        ("0113", "Frau", "Anna", "Nowak", "1986-04-27", "verheiratet", "Mitglied", None, "Pflegerin"),
    ]),
    dict(strasse="Schulstraße 41", plz="58452", ort="Witten", konto=4711007, personen=[
        ("0114", "Frau", "Jana", "Becker", "1968-02-14", "geschieden", "passiv", "Briefpost", "Steuerberaterin"),
    ]),
    dict(strasse="Hafenstraße 12", plz="44137", ort="Dortmund", konto=4711008, personen=[
        ("0115", "Herr", "Frank", "Richter", "1983-06-06", "ledig", "Mitglied", None, "Informatiker"),
    ]),
    dict(strasse="Am Kalkofen 9", plz="58454", ort="Witten", konto=4711009, personen=[
        ("0116", "Herr", "Bernd", "Lehmann", "1952-09-22", "verheiratet", "ermäßigte Mitgliedschaft", None, "Rentner"),
        ("0117", "Frau", "Heike", "Lehmann", "1955-03-18", "verheiratet", "ermäßigte Mitgliedschaft", None, "Rentnerin"),
    ]),
    dict(strasse="Wiesenstraße 30", plz="58453", ort="Witten", konto=None, personen=[
        ("0118", "Herr", "Sven", "Krause", "1988-11-11", "ledig", "Mitglied", None, "Koch"),
    ]),
    dict(strasse="Gartenweg 2", plz="58453", ort="Witten", konto=4711011, personen=[
        ("0119", "Herr", "Marco", "Peters", "1985-01-29", "ledig", "Mitglied", None, "Landschaftsgärtner"),
        ("0120", "Frau", "Sandra", "Vogt", "1987-07-04", "ledig", "Mitglied", None, "Grafikerin"),
    ]),
]
# eigenes Mandat (alle anderen im Haushalt nutzen das Mandat über die gleiche IBAN), Erstlastschrift
MANDAT = {"0101": "ja", "0105": "nein", "0107": "ja", "0108": "nein", "0109": "nein", "0110": "nein",
          "0112": "nein", "0114": "nein", "0115": "nein", "0116": "nein", "0119": "ja", "0120": "ja"}
PARTNER = {"0101": "0102", "0102": "0101", "0105": "0106", "0106": "0105", "0109": "0110", "0110": "0109",
           "0112": "0113", "0113": "0112", "0116": "0117", "0117": "0116", "0119": "0120", "0120": "0119"}
EIGENES_KONTO = {"0110": 4711015, "0120": 4711012}   # Katrin und Sandra zahlen vom eigenen Konto
EINTRITT = {"0101": "01.04.2015", "0102": "01.04.2015", "0103": "01.06.2014", "0104": "01.02.2017",
            "0105": "01.05.2008", "0106": "01.05.2008", "0107": "01.03.2026", "0108": "01.01.1979",
            "0109": "01.06.2011", "0110": "01.06.2011", "0111": "01.08.2009", "0112": "01.04.2019",
            "0113": "01.04.2019", "0114": "01.01.1998", "0115": "01.07.2020", "0116": "01.05.1990",
            "0117": "01.05.1990", "0118": "01.09.2022", "0119": "01.02.2026", "0120": "01.02.2026"}
# Parzellen/Plätze: platznr → (nr, objekt, terrasse, eignung, kWh im Jahr)
PLAETZE = {"A01": ("0101", "Stellplatz", "oben", "Wohnwagen bis 7 m", 1480),
           "A02": ("0105", "Stellplatz", "oben", "Wohnwagen bis 7 m", 920),
           "A03": ("0107", "Stellplatz", "mitte", "Wohnwagen bis 6 m", 410),
           "A04": ("0108", "Stellplatz", "mitte", "Wohnwagen bis 7 m", 1730),
           "A05": ("0109", "Stellplatz", "mitte", "Wohnwagen bis 8 m", 1210),
           "A06": ("0112", "Stellplatz", "unten", "Wohnwagen bis 7 m", 640),
           "A07": ("0116", "Stellplatz", "unten", "Wohnwagen bis 7 m", 1050),
           "A08": ("0118", "Stellplatz", "unten", "Zelt oder Wohnwagen bis 5 m", 230),
           "A09": ("0119", "Stellplatz", "oben", "Wohnwagen bis 6 m", 780),
           "B01": ("0115", "Bootsplatz", "Steg", "Boot bis 6 m", None)}
FREI = {"A10": ("Stellplatz", "oben", "Wohnwagen bis 7 m"), "A11": ("Stellplatz", "unten", "Zelt"),
        "B02": ("Bootsplatz", "Steg", "Boot bis 5 m")}
JAHRESPACHT = {"Stellplatz": 360.00, "Bootsplatz": 120.00}
SCHLIESSFACH = {1: "0107", 3: "0112", 4: "0115", 7: "0101"}           # 1–10
LIEGENFACH = {2: "0109", 5: "0116"}                                    # Hütte 1, 1–6
TORSENDER = {1: "0105", 2: "0101", 4: "0119", 6: "0115", 7: "0109"}    # 1–8
# Arbeitsstunden 2026 (Soll 6 h): voll, mehr, teilweise, gar nicht
STUNDEN_2026 = {"0101": [3, 3, 2], "0102": [3, 3], "0105": [2.5, 1.5], "0107": [4, 2.5], "0109": [3],
                "0110": [2, 2, 2], "0111": [2], "0113": [2], "0115": [3, 3], "0116": [4, 3, 2],
                "0117": [2, 2], "0119": [3, 3], "0120": [1.5]}
STUNDEN_2025 = {"0101": [4, 2], "0102": [3, 3], "0105": [3, 3], "0106": [2], "0108": [2], "0109": [3, 3],
                "0110": [6], "0112": [3, 3], "0113": [6], "0115": [2, 2], "0116": [6], "0117": [3, 3], "0118": [2]}
TAETIGKEITEN = [("Steg", "Steg ausbessern und streichen"), ("Platz", "Rasen mähen und Ränder schneiden"),
                ("Vereinsheim", "Küche grundreinigen"), ("Hecke", "Hecke am Parkplatz schneiden"),
                ("Bootshaus", "Bootshaus aufräumen"), ("Platz", "Laub rechen"), ("Vereinsheim", "Fenster putzen"),
                ("Stromhaus", "Kabelkanäle kontrollieren (mit Elektriker)")]

# ---------------------------------------------------------------- Mitglieder
mitglieder, pacht_mitglieder = [], set(n for n, *_ in PLAETZE.values())
for h in HAUSHALTE:
    erster = h["personen"][0]
    for (nr, anrede, vorname, name, geb, stand, status, email, beruf) in h["personen"]:
        kind = stand == "Kind"
        if email is None:
            email = ascii_mail(f"{vorname}.{name}@example.org")
        konto = EIGENES_KONTO.get(nr, h["konto"])
        hat_konto = konto is not None and not kind
        inhaber = erster if nr not in EIGENES_KONTO else (nr, anrede, vorname, name)
        pflicht = "nein" if kind or status in ("Ehrenmitglied", "passiv", "Jugend") else "ja"
        partner = [p for p in h["personen"] if p[0] == PARTNER.get(nr)]
        mitglieder.append(dict(
            mitgliedsnr=nr, token=f"C{300100 + int(nr) * 7}" if not kind else "",
            anrede=anrede, briefanrede=(("Liebe " if anrede == "Frau" else "Lieber ") + vorname) if anrede else "",
            name=name, vorname=vorname, geburtstag=geb, adresse=h["strasse"], plz=h["plz"], ort=h["ort"],
            telefon=f"02302 {400000 + int(nr) * 37}" if not kind else "",
            mobil=f"0170 {5500000 + int(nr) * 4111}" if not kind and int(nr) % 2 else "",
            email=email, personenstand=stand, beruf=beruf, status=status, arbeitspflicht=pflicht,
            soll=6.00 if pflicht == "ja" else 0.00,
            partner_name=partner[0][3] if partner else "", partner_vorname=partner[0][2] if partner else "",
            eintritt=EINTRITT[nr], austritt="", pacht="ja" if nr in pacht_mitglieder else "nein", bild="standard.jpg",
            iban=iban(konto) if hat_konto else "", bic="TESTDEXXXXX" if hat_konto else "",
            inhaber_name=inhaber[3] if hat_konto else "", inhaber_vorname=inhaber[2] if hat_konto else "",
            mandat=f"DEMO-{nr}" if nr in MANDAT else "", ausgestellt=EINTRITT[nr] if nr in MANDAT else "",
            erstlastschrift=MANDAT.get(nr, "nein"),
            bemerkungen={"0108": "Gründungsmitglied, kennt jeden Stein am Platz.",
                         "0114": "Möchte Post nur auf Papier.",
                         "0118": "Kein Lastschrift-Mandat – zahlt per Überweisung."}.get(nr)))

ehemalig = dict(mitglieder[2])
ehemalig.update(mitgliedsnr="0098", token="", anrede="Herr", briefanrede="Lieber Horst", name="Engel", vorname="Horst",
                geburtstag="1949-10-10", adresse="Am Stadtpark 1", plz="58452", ort="Witten", personenstand="verwitwet",
                status="Mitglied", email="horst.engel@example.org", beruf="Rentner", eintritt="01.04.1981",
                austritt="31.12.2024", pacht="nein", iban="", bic="", inhaber_name="", inhaber_vorname="", mandat="",
                ausgestellt="", erstlastschrift="nein", bemerkungen="Ausgetreten aus Altersgründen.", soll=6.00,
                arbeitspflicht="ja", partner_name="", partner_vorname="", telefon="02302 123456", mobil="")

# ---------------------------------------------------------------- Plätze, Pacht, Strom
plaetze, pacht, zaehler, verbrauch, feuer, gas = [], [], [], [], [], []
for sort, (platz, (nr, objekt, terrasse, eignung, kwh)) in enumerate(PLAETZE.items(), start=1):
    preis = JAHRESPACHT[objekt]
    plaetze.append(dict(platznr=platz, terasse=terrasse, stand="", objekt=objekt, eignung=eignung, belegung="belegt",
                        mitgliedsnr=nr, jahrespacht=preis, anteil_pacht=1.0, anteil_monate=12, lagebild=None,
                        sort=sort, bemerkung="direkt am Wasser" if platz == "A06" else None))
    pacht.append({"mitgliedsnr": nr, **{k: v for j in range(1, 5) for k, v in {
        f"objekt_{j}": objekt if j == 1 else "", f"platznr_{j}": platz if j == 1 else "",
        f"pacht_{j}": preis if j == 1 else 0.0, f"faktor_{j}": 1.0 if j == 1 else 0.0, f"monate_{j}": 12 if j == 1 else 0,
        f"summe_{j}": preis if j == 1 else 0.0}.items()}, "gesamt": preis})
    if kwh is not None:
        alt = 20000 + sort * 1371
        betrag = round(kwh * 0.50, 2)
        zaehler.append(dict(platznr=platz, mitgliedsnr=nr, zaehlernr=f"Z-{61000 + sort}", faktor=1.0, stromhaus=1 + sort % 3,
                            sort=sort, zaehler_neu=alt + kwh, datum_neu="2026-10-03", zaehler_alt=alt, datum_alt="2025-10-04",
                            kwh_neu=kwh, kwh_alt=kwh + random.choice([-120, -60, 40, 90, 150]), preis_kWh=0.50, betrag=betrag))
        verbrauch.append({"mitgliedsnr": nr, "platznr_1": platz, "zaehler_neu_1": alt + kwh, "zaehler_alt_1": alt,
                          "kwh_1": kwh, "faktor_1": 1.0, "betrag_1": betrag, "gesamt": betrag})
        feuer.append(dict(datum="2026-04-18", mitgliedsnr=nr, platznr=platz, terasse=terrasse, sort=sort,
                          feuerloescher="ja", fl_pruefung="nein" if platz == "A08" else "ja"))
        gas.append(dict(datum="2026-04-18", mitgliedsnr=nr, platznr=platz, terasse=terrasse, sort=sort,
                        gasgeraet="nein" if platz in ("A03", "A08") else "ja",
                        gas_pruefung="nein" if platz in ("A03", "A08", "A04") else "ja"))
for k, (platz, (objekt, terrasse, eignung)) in enumerate(FREI.items(), start=50):
    plaetze.append(dict(platznr=platz, terasse=terrasse, stand="", objekt=objekt, eignung=eignung, belegung="frei",
                        mitgliedsnr="0000", jahrespacht=JAHRESPACHT[objekt], anteil_pacht=1.0, anteil_monate=12,
                        lagebild=None, sort=k, bemerkung="ab sofort frei" if platz == "A10" else None))

# ---------------------------------------------------------------- Fächer und Sender
schliess = [dict(sfachnr=n, schluesselnr=f"S-{n:02d}", belegung="belegt" if n in SCHLIESSFACH else "frei",
                 mitgliedsnr=SCHLIESSFACH.get(n, ""), kuendigung="") for n in range(1, 11)]
liegen = [dict(huette="Hütte 1", lfachnr=n, belegung="belegt" if n in LIEGENFACH else "frei",
               mitgliedsnr=LIEGENFACH.get(n), kuendigung="") for n in range(1, 7)]
sender = [dict(snr=n, belegung="belegt" if n in TORSENDER else "frei", mitgliedsnr=TORSENDER.get(n, ""),
               kuendigung="30.09.2026" if n == 7 else "") for n in range(1, 9)]

# ---------------------------------------------------------------- Arbeitsstunden
stunden = []
for jahr, tabelle in ((2025, STUNDEN_2025), (2026, STUNDEN_2026)):
    for nr, liste in tabelle.items():
        for h in liste:
            d = date(jahr, random.randint(3, 10), random.randint(1, 28))
            objekt, taetigkeit = random.choice(TAETIGKEITEN)
            beginn = random.choice([9, 10, 14])
            ende = datetime(jahr, 1, 1, beginn) + timedelta(hours=h)
            stunden.append(dict(datum=d.isoformat(), von_uhrzeit=f"{beginn:02d}:00:00", bis_uhrzeit=ende.strftime("%H:%M:00"),
                                mitgliedsnr=nr, objekt=objekt, taetigkeit=taetigkeit, stunden=float(h)))
stunden.sort(key=lambda s: s["datum"])
abrechnung = []
for m in mitglieder:
    if m["arbeitspflicht"] != "ja":
        continue
    ist = sum(STUNDEN_2026.get(m["mitgliedsnr"], []))
    fehlt = max(0.0, 6.0 - ist)
    abrechnung.append(dict(mitgliedsnr=m["mitgliedsnr"], mandat=m["mandat"], arbeitspflicht="ja", soll=6.0,
                           stunden=float(ist), uebertrag=0.0, differenz=fehlt, summe=round(fehlt * 25, 2)))

# ---------------------------------------------------------------- Küche: Chips, Produkte, Verkäufe
produkte = [dict(sort=f"{i:02d}", produktnr=f"P{i:02d}", produkt=p, preis=pr, bild=None) for i, (p, pr) in enumerate([
    ("Pils 0,33 l", 1.80), ("Radler 0,33 l", 1.80), ("Wasser 0,5 l", 1.00), ("Cola 0,33 l", 1.50),
    ("Apfelschorle 0,5 l", 1.50), ("Kaffee", 1.20), ("Bratwurst im Brötchen", 2.50), ("Pommes", 2.50),
    ("Eis am Stiel", 1.50), ("Kuchen (Stück)", 2.00)], start=1)]
guthaben = []
for m in mitglieder:
    if m["token"]:
        guthaben.append(dict(token=m["token"], guthaben=round(random.choice([-4.30, 0.0, 3.50, 7.20, 12.80, 18.40, 25.00, 41.60]), 2),
                             name=m["name"], vorname=m["vorname"], status=m["status"], snapshot=0.0))
guthaben += [dict(token="G900001", guthaben=8.50, name="Gast", vorname="Wochenendgast", status="Gast", snapshot=0.0),
             dict(token="G900002", guthaben=0.00, name="Gast", vorname="Sommerfest", status="Gast", snapshot=0.0)]
umsatz = []
start = datetime(2026, 4, 25, 11, 0)
for k in range(240):
    g = random.choice(guthaben[:-1])
    tag = start + timedelta(days=int(k * 150 / 240))
    if tag.weekday() < 4:            # die Küche hat Freitag bis Sonntag offen
        tag += timedelta(days=4 - tag.weekday())
    p = random.choices(produkte, weights=[9, 4, 5, 4, 4, 6, 5, 4, 3, 2])[0]
    a = random.choice([1, 1, 1, 1, 2, 2, 3])
    umsatz.append(dict(token=g["token"], anzahl=a, produktnr=p["produktnr"], preis=round(p["preis"] * a, 2), info="nein",
                       timestamp=(tag + timedelta(minutes=random.randint(0, 9 * 60))).strftime("%Y-%m-%d %H:%M:%S")))
umsatz.sort(key=lambda u: u["timestamp"])
summen = {}
for u in umsatz:
    s = summen.setdefault(u["produktnr"], [0, 0.0])
    s[0] += u["anzahl"]
    s[1] += u["preis"]

# ---------------------------------------------------------------- alte Beitragstabelle (wie bisher geführt)
beitraege = []
for m in mitglieder:
    if m["personenstand"] == "Kind":
        continue
    nr = m["mitgliedsnr"]
    b = {"Mitglied": 180.0, "ermäßigte Mitgliedschaft": 90.0, "Jugend": 30.0, "passiv": 40.0}.get(m["status"], 0.0)
    sf = 12.0 * sum(1 for v in SCHLIESSFACH.values() if v == nr)
    lf = 12.0 * sum(1 for v in LIEGENFACH.values() if v == nr)
    ts = 12.0 * sum(1 for v in TORSENDER.values() if v == nr)
    beitraege.append(dict(mitgliedsnr=nr, beitrag=b, schliessfach=sf, liegenfach=lf, torsender=ts, summe=b + sf + lf + ts))

# ---------------------------------------------------------------- zentrale Werte der App
WERTE = {
    "vorfuehrung": "1",  # Band „Vorführung – alle Daten erfunden" (seit 1.8.1)
    "beitrag:Mitglied": "180.00", "beitrag:ermäßigte Mitgliedschaft": "90.00", "beitrag:Jugend": "30.00",
    "beitrag:passiv": "40.00", "beitrag:Ehrenmitglied": "",
    "pacht:Stellplatz": "360.00", "pacht:Bootsplatz": "120.00",
    "miete_schliessfach": "12.00", "miete_liegenfach": "12.00", "miete_torsender": "12.00",
    "strompreis": "0.50", "stundensatz": "25.00",
    "verein_name": "Wassersportverein Musterhafen e.V. (Vorführung)",
    "verein_ruecksende": "WSV Musterhafen e.V. · Am Seeufer 1 · 58456 Witten",
    "verein_briefkopf": "Wassersportverein Musterhafen e.V.\nAm Seeufer 1, 58456 Witten\nkasse@example.org\n"
                        "Vereinskonto: " + " ".join([iban(9990001)[i:i + 4] for i in range(0, 22, 4)]),
    "verein_ort": "Witten", "verein_iban": iban(9990001), "verein_bic": "TESTDEXXXXX",
    "glaeubiger_id": "DE98ZZZ09999999999",
    "kassenwart_name": "Maria Musterfrau", "kassenwart_rolle": "Kassenwartin (Vorführung)",
    "absender_adresse": "kasse@example.org", "absender_name": "Kasse WSV Musterhafen",
    "smtp_server": "", "smtp_benutzer": "", "testadresse": "",
}


def app_sql(funktion):
    """CREATE-TABLE-Text direkt aus der App holen, damit er nie abweicht."""
    php = ("define('VV', 1); function einstellungen() { return ['db_name' => '" + DB + "']; } "
           "function abfrage_still($s, $w = []) { return null; } function abfrage($s, $w = []) { return []; } "
           "function db() { return null; } "
           f"foreach (['benutzer', 'werte', 'abrechnung', 'rundmail'] as $f) require '{APP}/inc/' . $f . '.php'; "
           f"echo {funktion}();")
    return subprocess.run(["php", "-r", php], capture_output=True, text=True, check=True).stdout


# ---------------------------------------------------------------- Ausgabe
print(f"""-- Vorführdatenbank der Vereinsverwaltung: 20 ERFUNDENE Mitglieder, keine echten Personen.
-- Legt die eigene Datenbank `{DB}` an und füllt sie. Andere Datenbanken werden nicht verändert.
-- Einlesen: phpMyAdmin → links ganz oben auf das Haus-Symbol (Startseite, KEINE Datenbank gewählt)
--           → Reiter „Importieren“ → Datei auswählen → unten „Importieren“.
-- Ein zweites Einlesen setzt die Vorführung auf diesen Stand zurück.
-- Erzeugt mit testdaten/vorfuehrung-erzeugen.py
""")
print(f"CREATE DATABASE IF NOT EXISTS `{DB}` DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;")
print(f"USE `{DB}`;")
struktur = open(os.path.join(HIER, "struktur.sql"), encoding="utf-8").read()
tabellen = [z.split("`")[1] for z in struktur.splitlines() if z.startswith("CREATE TABLE `")]
print("SET FOREIGN_KEY_CHECKS = 0;")
for t in tabellen + ["vv_aenderungen", "vv_koordinaten", "vv_werte", "vv_benutzer", "vv_abrechnung",
                     "vv_abrechnung_posten", "vv_rundmail", "vv_rundmail_empfaenger"]:
    print(f"DROP TABLE IF EXISTS `{t}`;")
print("SET FOREIGN_KEY_CHECKS = 1;")
print(struktur)
print(f"""USE `{DB}`;
SET NAMES utf8mb4;
CREATE TABLE IF NOT EXISTS {DB}.vv_aenderungen (
  id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  zeit DATETIME NOT NULL,
  eintrag MEDIUMTEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE IF NOT EXISTS {DB}.vv_koordinaten (
  schluessel CHAR(40) NOT NULL PRIMARY KEY,
  adresse VARCHAR(255) NOT NULL,
  breite DECIMAL(9,6) NULL,
  laenge DECIMAL(9,6) NULL,
  zeit DATETIME NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;""")
for f in ["werte_tabelle_sql", "benutzer_tabelle_sql", "abrechnung_tabellen_sql", "rundmail_tabellen_sql"]:
    print(app_sql(f))
insert("tbl_mitglieder", mitglieder)
insert("tbl_mitglieder_ehemalig", [ehemalig])
insert("tbl_stellplaetze", plaetze)
insert("tbl_pacht", pacht)
insert("tbl_stromzaehler", zaehler)
insert("tbl_stromverbrauch", verbrauch)
insert("tbl_arbeitsstunden", stunden)
insert("tbl_arbeitsstunden_abrechnung", abrechnung)
insert("tbl_guthaben", guthaben)
insert("tbl_produkte", produkte)
insert("tbl_umsatz", umsatz)
insert("tbl_umsatz_summen", [dict(anzahl=v[0], produktnr=k, summe=round(v[1], 2)) for k, v in sorted(summen.items())])
insert("tbl_beitraege", beitraege)
insert("tbl_schliessfaecher", schliess)
insert("tbl_liegenfaecher", liegen)
insert("tbl_torsender", sender)
insert("tbl_feuerloescher", feuer)
insert("tbl_gaspruefung", gas)
insert("vv_werte", [dict(schluessel=k, wert=v, geaendert="2026-12-20 12:00:00") for k, v in WERTE.items()])
print(f"""
-- Damit die Vereinsverwaltung die Vorführung lesen und ändern darf
-- (der Benutzer „vereinsansicht“ ist der, den die App schon für `kermel` nutzt):
GRANT SELECT, INSERT, UPDATE, DELETE ON `{DB}`.* TO 'vereinsansicht'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON `{DB}`.* TO 'vereinsansicht'@'127.0.0.1';""")
