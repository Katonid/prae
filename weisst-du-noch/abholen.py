#!/usr/bin/env python3
"""Weißt du noch? – holt Fotos und Videos ab und schreibt die fertige Webseite.

Läuft auf der DiskStation über den Aufgabenplaner (als „root"), einmal pro Nacht:

    python3 /volume1/erinnerungen/weisst-du-noch/abholen.py --name "Vorname"

Zwei Quellen, einzeln oder zusammen:
  * der Ordner „fotos" neben diesem Skript (samt Unterordnern),
  * mit --album "https://www.icloud.com/sharedalbum/#…" ein geteiltes
    iCloud-Album mit eingeschalteter „Öffentlicher Website".

Nur Python-Standardbibliothek, lauffähig ab Python 3.8 (DSM 7).
"""
import argparse
import datetime as dt
import fcntl
import hashlib
import json
import os
import re
import secrets
import shutil
import ssl
import struct
import subprocess
import sys
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

FASSUNG = "1.6.0"
HIER = os.path.dirname(os.path.abspath(__file__))
BILDER = {".jpg", ".jpeg", ".heic", ".heif", ".png", ".gif", ".webp"}
VIDEOS = {".mov", ".mp4", ".m4v"}
TOENE = {".m4a", ".mp3", ".aac", ".wav"}   # was Safari abspielt


class Fehler(Exception):
    """Eine Meldung, die der Nutzer verstehen soll."""


def melde(text):
    print(text, flush=True)


# ---------------------------------------------------------------- Aufnahmedatum

def exif_zeit(daten):
    """Aufnahmezeit (Ortszeit der Kamera) aus einem Exif-Block, sonst None."""
    stelle = -1
    while True:
        stelle = daten.find(b"Exif\0\0", stelle + 1)
        if stelle < 0:
            return None
        zeit = _tiff_zeit(daten[stelle + 6:stelle + 6 + 262144])
        if zeit:
            return zeit


def _tiff_zeit(t):
    ordnung = {b"II": "<", b"MM": ">"}.get(t[:2])
    if not ordnung or len(t) < 8:
        return None

    def verzeichnis(ab):
        eintraege = {}
        try:
            anzahl = struct.unpack_from(ordnung + "H", t, ab)[0]
            for i in range(anzahl):
                nr, _, menge, wert = struct.unpack_from(ordnung + "HHII", t, ab + 2 + i * 12)
                eintraege[nr] = (menge, wert)
        except struct.error:
            pass
        return eintraege

    haupt = verzeichnis(struct.unpack_from(ordnung + "I", t, 4)[0])
    unter = verzeichnis(haupt[0x8769][1]) if 0x8769 in haupt else {}
    # DateTimeOriginal, dann DateTimeDigitized. NICHT 0x0132 (DateTime): Das ist
    # der Zeitpunkt der letzten Bearbeitung und ergäbe falsche Jahrestage.
    for nr in (0x9003, 0x9004):
        if nr in unter:
            ab = unter[nr][1]
            zeit = lies_zeit(t[ab:ab + 19].decode("ascii", "replace"), "%Y:%m:%d %H:%M:%S")
            if zeit:
                return zeit
    return None


def lies_zeit(text, form):
    try:
        zeit = dt.datetime.strptime(text, form)
    except ValueError:
        return None
    return zeit if 1900 <= zeit.year <= 2100 else None


def png_zeit(pfad):
    with open(pfad, "rb") as f:
        if f.read(8) != b"\x89PNG\r\n\x1a\n":
            return None
        while True:
            kopf = f.read(8)
            if len(kopf) < 8:
                return None
            laenge, art = struct.unpack(">I4s", kopf)
            if art == b"eXIf":
                return _tiff_zeit(f.read(laenge))
            f.seek(laenge + 4, 1)


def video_zeit(pfad):
    """Liest nur den Kopf-Block „moov", nie das ganze Video."""
    groesse = os.path.getsize(pfad)
    with open(pfad, "rb") as f:
        ab = 0
        while ab + 8 <= groesse:
            f.seek(ab)
            laenge, art = struct.unpack(">I4s", f.read(8))
            kopf = 8
            if laenge == 1:
                laenge, kopf = struct.unpack(">Q", f.read(8))[0], 16
            elif laenge == 0:
                laenge = groesse - ab
            if laenge < kopf:
                return None
            if art == b"moov":
                return _moov_zeit(f.read(min(laenge - kopf, 64 * 1024 * 1024)))
            ab += laenge
    return None


def _moov_zeit(moov):
    # iPhone: Aufnahmezeit mit Zeitzone. Die Ortszeit der Aufnahme zählt.
    treffer = re.search(rb"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(?:[+-]\d\d:?\d\d|Z)", moov)
    if treffer:
        text = treffer.group(1).decode()
        zeit = lies_zeit(text, "%Y-%m-%dT%H:%M:%S")
        if zeit and treffer.group(0).endswith(b"Z"):
            zeit = nach_ortszeit(zeit)
        if zeit:
            return zeit
    stelle = moov.find(b"mvhd")
    if stelle < 0:
        return None
    try:
        form = ">Q" if moov[stelle + 4] == 1 else ">I"
        sekunden = struct.unpack_from(form, moov, stelle + 8)[0]
        if not sekunden:
            return None
        return nach_ortszeit(dt.datetime(1904, 1, 1) + dt.timedelta(seconds=sekunden))
    except (struct.error, IndexError, OverflowError, ValueError):
        return None


def nach_ortszeit(utc):
    """UTC → Zeitzone der DiskStation, mit der Sommerzeit des jeweiligen Tages."""
    return utc.replace(tzinfo=dt.timezone.utc).astimezone().replace(tzinfo=None)


def zeit_aus_namen(name):
    """„IMG_20190714_120301.jpg", „2019-07-14 12.03.01.jpg" (ohne Uhrzeit: 12 Uhr)."""
    t = re.search(r"(?<!\d)((?:19|20)\d\d)[-_.]?(\d\d)[-_.]?(\d\d)"
                  r"(?:[ _T-]+(\d\d)[-.:_h]?(\d\d)[-.:_m]?(\d\d))?(?!\d)", name)
    if not t:
        return None
    j, m, d, h, mi, s = t.groups()
    try:
        return dt.datetime(int(j), int(m), int(d), int(h or 12), int(mi or 0), int(s or 0))
    except ValueError:
        return None


def aufnahmezeit(pfad):
    endung = os.path.splitext(pfad)[1].lower()
    zeit = None
    if endung in VIDEOS:
        zeit = video_zeit(pfad)
    elif endung == ".png":
        zeit = png_zeit(pfad)
    else:
        with open(pfad, "rb") as f:
            zeit = exif_zeit(f.read())
    return zeit or zeit_aus_namen(os.path.basename(pfad))


# ---------------------------------------------------------------- Quelle: Ordner

def aus_ordner(ordner, alt, medien):
    """Liefert (Einträge, Dateien ohne Datum)."""
    dateien = []
    for wurzel, unter, namen in os.walk(ordner):
        # @eaDir und #recycle legt die DiskStation selbst an.
        unter[:] = sorted(u for u in unter if u[0] not in "@#.")
        for name in sorted(namen):
            stamm, endung = os.path.splitext(name)
            if name[0] != "." and endung.lower() in BILDER | VIDEOS:
                dateien.append((os.path.join(wurzel, name), stamm, endung.lower()))
    bilder = {(os.path.dirname(p), s) for p, s, e in dateien if e in BILDER}
    filme = {(os.path.dirname(p), s): p for p, s, e in dateien if e == ".mov"}
    neu, ohne = {}, []
    for pfad, stamm, endung in dateien:
        # Live-Foto: „IMG_1.HEIC" + „IMG_1.MOV" ist EINE Erinnerung.
        if endung == ".mov" and (os.path.dirname(pfad), stamm) in bilder:
            continue
        stand = os.stat(pfad)
        relativ = os.path.relpath(pfad, ordner)
        schluessel = "o:%s:%d:%d" % (relativ, stand.st_size, int(stand.st_mtime))
        fertig = alt.get(schluessel)
        live = filme.get((os.path.dirname(pfad), stamm)) if endung in BILDER else None
        if fertig and dateien_da(fertig, medien):
            neu[schluessel] = mit_film(fertig, live, medien)
            continue
        try:
            zeit = aufnahmezeit(pfad)
            if not zeit:
                ohne.append(relativ)
                continue
            ziel = secrets.token_hex(16) + endung
            shutil.copyfile(pfad, os.path.join(medien, ziel + ".teil"))
            fertigstellen(os.path.join(medien, ziel))
        except OSError as f:
            if getattr(f, "errno", None) == 28:
                raise Fehler("Der Speicherplatz auf der DiskStation ist voll.")
            melde("  Übersprungen (nicht lesbar): %s – %s" % (relativ, f))
            if fertig:
                neu[schluessel] = fertig
            continue
        neu[schluessel] = {"datei": ziel, "zeit": zeit.strftime("%Y-%m-%dT%H:%M"),
                           "art": "video" if endung in VIDEOS else "bild"}
        neu[schluessel] = mit_film(neu[schluessel], live, medien)
    return neu, ohne


def mit_film(eintrag, live, medien):
    """Verbindet ein Live-Foto mit seinem kurzen Film (oder löst ihn, wenn er weg ist)."""
    ohne = {k: w for k, w in eintrag.items() if k not in ("film", "filmstand")}
    if not live:
        return ohne
    try:
        stand = os.stat(live)
        filmstand = "%d:%d" % (stand.st_size, int(stand.st_mtime))
        if eintrag.get("film") and eintrag.get("filmstand") == filmstand:
            return eintrag
        film = secrets.token_hex(16) + ".mov"
        shutil.copyfile(live, os.path.join(medien, film + ".teil"))
        fertigstellen(os.path.join(medien, film))
    except OSError as f:
        if f.errno == 28:
            raise Fehler("Der Speicherplatz auf der DiskStation ist voll.")
        melde("  Film zum Live-Foto nicht lesbar: %s" % os.path.basename(live))
        return ohne
    return dict(ohne, film=film, filmstand=filmstand)


# ---------------------------------------------------------------- Sprachnachrichten

def stimme_aus_namen(stamm):
    """„2019-12-29 Am Strand" oder „29.12.2019 Am Strand" → (Tag, Titel), sonst None."""
    stamm = unicodedata.normalize("NFC", stamm)     # vom Mac kommen Umlaute zerlegt
    for muster, folge in ((r"(?<!\d)(\d{1,2})[._-](\d{1,2})[._-]((?:19|20)\d\d)(?!\d)", (3, 2, 1)),
                          (r"(?<!\d)((?:19|20)\d\d)[-_.]?(\d\d)[-_.]?(\d\d)(?!\d)", (1, 2, 3))):
        t = re.search(muster, stamm)
        if not t:
            continue
        try:
            tag = dt.date(*(int(t.group(n)) for n in folge)).isoformat()
        except ValueError:
            continue
        return tag, re.sub(r"[\s_]+", " ", stamm[:t.start()] + " " + stamm[t.end():]).strip(" -–,.")
    return None


def stimmen_holen(ordner, alt, medien):
    """Liefert (Sprachnachrichten, Hinweise)."""
    neu, hinweise = {}, []
    for wurzel, unter, namen in os.walk(ordner):
        unter[:] = sorted(u for u in unter if u[0] not in "@#.")
        for name in sorted(namen):
            stamm, endung = os.path.splitext(name)
            if name[0] == "." or endung.lower() == ".txt":
                continue
            if endung.lower() not in TOENE:
                hinweise.append("%s: Format nicht abspielbar, bitte als m4a sichern" % name)
                continue
            gelesen = stimme_aus_namen(stamm)
            if not gelesen:
                hinweise.append("%s: kein Datum im Namen, z. B. 2019-12-29 Am Strand%s" % (name, endung))
                continue
            pfad = os.path.join(wurzel, name)
            try:
                stand = os.stat(pfad)
                schluessel = "%s:%d:%d" % (os.path.relpath(pfad, ordner), stand.st_size,
                                           int(stand.st_mtime))
                fertig = alt.get(schluessel)
                if not (fertig and dateien_da(fertig, medien)):
                    ziel = secrets.token_hex(16) + endung.lower()
                    shutil.copyfile(pfad, os.path.join(medien, ziel + ".teil"))
                    fertigstellen(os.path.join(medien, ziel))
                    fertig = {"datei": ziel}
            except OSError as f:
                if f.errno == 28:
                    raise Fehler("Der Speicherplatz auf der DiskStation ist voll.")
                hinweise.append("%s: nicht lesbar (%s)" % (name, f))
                continue
            neu[schluessel] = {"datei": fertig["datei"], "tag": gelesen[0], "titel": gelesen[1]}
    return neu, hinweise


def dateien_da(eintrag, medien):
    return all(os.path.isfile(os.path.join(medien, eintrag[k]))
               for k in ("datei", "poster", "film") if eintrag.get(k))


def fertigstellen(pfad):
    os.chmod(pfad + ".teil", 0o644)
    os.replace(pfad + ".teil", pfad)


# ---------------------------------------------------------------- Quelle: iCloud

def tls():
    kontext = ssl.create_default_context()
    if not kontext.cert_store_stats()["x509_ca"]:
        for datei in ("/etc/ssl/certs/ca-certificates.crt", "/etc/ssl/cert.pem"):
            if os.path.isfile(datei):
                kontext.load_verify_locations(datei)
                break
    return kontext


def album_kennung(adresse):
    # Wie Apples eigene Seite: alles hinter „#" bis zum Strichpunkt (dahinter steht
    # ein einzelnes Foto). Bis 1.0.0 endete die Kennung am ersten Zeichen, das weder
    # Buchstabe noch Ziffer war – abgeschnitten kennt iCloud sie nicht (404).
    treffer = re.search(r"/sharedalbum/[^#]*#([A-Za-z0-9][A-Za-z0-9_.~=+-]{7,})",
                        urllib.parse.unquote(adresse))
    if not treffer:
        raise Fehler(
            "Dieser Album-Link lässt sich nicht lesen. Gebraucht wird die Adresse der "
            "„Öffentlichen Website“, sie beginnt mit https://www.icloud.com/sharedalbum/#. "
            "Alben, die ab iOS 27 angelegt oder umgestellt wurden, haben sie nicht mehr – "
            "dann bitte den Ordner „fotos“ benutzen.")
    return treffer.group(1)


def erster_server(kennung):
    ziffern = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
    teil = kennung[1:2] if kennung[0] == "A" else kennung[1:3]
    nummer = 0
    for z in teil:
        nummer = nummer * 62 + ziffern.index(z)
    return "p%02d-sharedstreams.icloud.com" % nummer


ALLGEMEINER_SERVER = "sharedstreams.icloud.com"


class Album:
    def __init__(self, adresse):
        self.kennung = album_kennung(adresse)
        self.server = erster_server(self.kennung)
        self.tls = tls()
        self.verlauf = []

    def gelesen(self):
        """Zum Vergleichen, ohne die geheime Kennung ins Protokoll zu schreiben."""
        return "Gelesen wurde eine Kennung mit %d Zeichen, die auf „%s“ endet. Gefragt: %s." % (
            len(self.kennung), self.kennung[-3:], ", ".join(self.verlauf) or "niemand")

    def adresse(self, was):
        return "https://%s/%s/sharedstreams/%s" % (self.server, self.kennung, was)

    def frage(self, was, inhalt):
        for _ in range(5):
            anfrage = urllib.request.Request(
                self.adresse(was), json.dumps(inhalt).encode(),
                {"Content-Type": "application/json"})
            kurz = self.server.split(".")[0]
            try:
                with urllib.request.urlopen(anfrage, timeout=60, context=self.tls) as a:
                    return json.load(a)
            except urllib.error.HTTPError as f:
                self.verlauf.append("%s (%d)" % (kurz, f.code))
                if f.code == 330:  # „Dein Album liegt auf einem anderen Server"
                    neu = json.loads(f.read().decode()).get("X-Apple-MMe-Host", "")
                    if not re.fullmatch(r"[a-z0-9-]+\.icloud\.com", neu):
                        raise Fehler("iCloud nennt einen unerwarteten Server: %r" % neu)
                    self.server = neu
                    continue
                if f.code in (400, 404):
                    if self.anderer_server():
                        continue
                    raise Fehler("iCloud kennt dieses Album nicht (Fehler %d). %s"
                                 % (f.code, self.gelesen()))
                raise Fehler("iCloud antwortet mit Fehler %d. %s" % (f.code, self.gelesen()))
            except (OSError, ValueError) as f:
                self.verlauf.append("%s (keine Antwort)" % kurz)
                if self.anderer_server():
                    continue
                raise Fehler("iCloud ist nicht erreichbar: %s. %s" % (f, self.gelesen()))
        raise Fehler("iCloud leitet im Kreis weiter. " + self.gelesen())

    def anderer_server(self):
        """Der errechnete Server kann fehlen; der allgemeine leitet richtig weiter."""
        if any(v.startswith("sharedstreams ") for v in self.verlauf):
            return False
        self.server = ALLGEMEINER_SERVER
        return True

    def lade(self, ort, ziel, groesse):
        adresse = "https://%s%s" % (ort["url_location"], ort["url_path"])
        with urllib.request.urlopen(adresse, timeout=120, context=self.tls) as a, \
                open(ziel + ".teil", "wb") as f:
            shutil.copyfileobj(a, f, 1024 * 1024)
        if groesse and os.path.getsize(ziel + ".teil") != groesse:
            raise OSError("unvollständig geladen")
        fertigstellen(ziel)


def ganzzahl(wert):
    try:
        return int(wert)
    except (TypeError, ValueError):
        return 0


def beste_fassungen(foto):
    """(Hauptdatei, Vorschaubild oder None) – jeweils die größte Ableitung."""
    ableitungen = foto.get("derivatives") or {}
    if foto.get("mediaAssetType") == "video":
        filme = [a for n, a in ableitungen.items() if n != "PosterFrame"]
        haupt, poster = filme, ableitungen.get("PosterFrame")
    else:
        haupt, poster = list(ableitungen.values()), None
    if not haupt:
        return None, None
    return max(haupt, key=lambda a: ganzzahl(a.get("fileSize"))), poster


def aus_album(adresse, alt, medien, sichern):
    album = Album(adresse)
    fotos = album.frage("webstream", {"streamCtag": None}).get("photos") or []
    if not fotos:
        raise Fehler("Das iCloud-Album ist leer oder nicht mehr lesbar.")
    neu, offen = {}, []
    for foto in fotos:
        schluessel = "i:" + foto["photoGuid"]
        if schluessel in alt and dateien_da(alt[schluessel], medien):
            # Texte lassen sich nachtragen und ändern, ohne das Bild neu zu laden.
            neu[schluessel] = {k: w for k, w in alt[schluessel].items() if k != "text"}
            if (foto.get("caption") or "").strip():
                neu[schluessel]["text"] = foto["caption"].strip()
        else:
            offen.append((schluessel, foto))
    melde("iCloud-Album: %d Aufnahmen, davon %d neu." % (len(fotos), len(offen)))
    # Apple beschreibt nicht, ob Live-Filme mitkommen: Alles Ungewohnte an Fotos nennen.
    spuren = {str(k) for f in fotos if f.get("mediaAssetType") != "video"
              for k in [f.get("mediaAssetType") or ""] + [
                  n for n in f.get("derivatives") or {} if not str(n).isdigit()] if k}
    melde("  Filme zu Live-Fotos: " + (
        "womöglich vorhanden (%s)" % ", ".join(sorted(spuren)[:10]) if spuren
        else "liefert das Album nicht mit."))
    fehlschlaege = 0
    for ab in range(0, len(offen), 25):
        paket = offen[ab:ab + 25]
        # Die Adressen laufen nach kurzer Zeit ab – deshalb paketweise holen.
        orte = album.frage("webasseturls",
                           {"photoGuids": [f["photoGuid"] for _, f in paket]}).get("items", {})
        for schluessel, foto in paket:
            zeit = lies_zeit((foto.get("dateCreated") or "")[:19], "%Y-%m-%dT%H:%M:%S")
            haupt, poster = beste_fassungen(foto)
            if not zeit or not haupt:
                fehlschlaege += 1
                continue
            film = foto.get("mediaAssetType") == "video"
            eintrag = {"datei": secrets.token_hex(16) + (".mp4" if film else ".jpg"),
                       "zeit": nach_ortszeit(zeit).strftime("%Y-%m-%dT%H:%M"),
                       "art": "video" if film else "bild",
                       "b": ganzzahl(haupt.get("width")), "h": ganzzahl(haupt.get("height"))}
            if (foto.get("caption") or "").strip():
                eintrag["text"] = foto["caption"].strip()
            try:
                album.lade(orte[haupt["checksum"]], os.path.join(medien, eintrag["datei"]),
                           ganzzahl(haupt.get("fileSize")))
                if poster and poster.get("checksum") in orte:
                    eintrag["poster"] = secrets.token_hex(16) + ".jpg"
                    album.lade(orte[poster["checksum"]],
                               os.path.join(medien, eintrag["poster"]),
                               ganzzahl(poster.get("fileSize")))
            except (OSError, KeyError) as f:
                if getattr(f, "errno", None) == 28:
                    raise Fehler("Der Speicherplatz auf der DiskStation ist voll.")
                fehlschlaege += 1
                continue
            neu[schluessel] = eintrag
        sichern(neu)
        melde("  %d von %d geladen" % (min(ab + 25, len(offen)), len(offen)))
    if fehlschlaege:
        melde("  %d Aufnahmen fehlen noch, nächster Versuch beim nächsten Lauf." % fehlschlaege)
    return neu


# ---------------------------------------------------------------- Webseite

def schreibe(pfad, text):
    with open(pfad + ".teil", "w", encoding="utf-8") as f:
        f.write(text)
    fertigstellen(pfad)


def seite_schreiben(ziel, name, eintraege, stimmen=(), von=""):
    quelle = os.path.join(HIER, "seite")
    for datei in os.listdir(quelle):
        if datei.startswith("."):
            continue
        if datei.endswith(".html"):
            with open(os.path.join(quelle, datei), encoding="utf-8") as f:
                schreibe(os.path.join(ziel, datei), f.read().replace("%FASSUNG%", FASSUNG))
            continue
        shutil.copyfile(os.path.join(quelle, datei), os.path.join(ziel, datei + ".teil"))
        fertigstellen(os.path.join(ziel, datei))
    liste = sorted(({k: w for k, w in e.items() if k != "filmstand"} for e in eintraege.values()),
                   key=lambda e: e["zeit"])
    schreibe(os.path.join(ziel, "daten.json"),
             json.dumps({"name": name, "von": von, "fassung": FASSUNG, "eintraege": liste,
                         "stimmen": list(stimmen)}, ensure_ascii=False))


def tagesabstand(zeit, heute):
    """Tage zwischen heute und dem nächsten Jahrestag; None: noch keine Erinnerung.

    Dieselbe Rechnung wie in seite/tage.js, damit Hintergrund und Seite zusammenpassen.
    """
    jahr, monat, tag = (int(x) for x in zeit[:10].split("-"))
    werte = []
    for j in (heute.year - 1, heute.year, heute.year + 1):
        if j <= jahr:
            continue
        try:
            jahrestag = dt.date(j, monat, tag)
        except ValueError:          # 29. Februar erscheint in anderen Jahren am 28.
            jahrestag = dt.date(j, 2, 28)
        werte.append(abs((jahrestag - heute).days))
    return min(werte) if werte and min(werte) <= 183 else None


def hintergrund_schreiben(ziel, medien, eintraege, heute):
    """Legt das Foto des Tages als hintergrund.jpg ab, für den Sperrbildschirm."""
    pfad = os.path.join(ziel, "hintergrund.jpg")
    # Nur JPEG: Die Adresse bleibt gleich, umwandeln kann Python ohne Zusätze nicht.
    fotos = [(tagesabstand(e["zeit"], heute), e) for e in eintraege.values()
             if e["art"] == "bild" and e["datei"].lower().endswith((".jpg", ".jpeg"))
             and os.path.isfile(os.path.join(medien, e["datei"]))]
    fotos = [(n, e) for n, e in fotos if n is not None]
    if not fotos:
        if os.path.exists(pfad):
            os.remove(pfad)
        return False
    naechster = min(n for n, _ in fotos)
    wahl = sorted((e for n, e in fotos if n == naechster), key=lambda e: (e["zeit"], e["datei"]))
    # Querformat schneidet das iPhone stark zu.
    wahl = [e for e in wahl if (e.get("h") or 0) > (e.get("b") or 0)] or wahl
    # Mehrere zur Wahl: jedes Jahr ein anderes, am selben Tag immer dasselbe.
    foto = wahl[heute.year % len(wahl)]
    shutil.copyfile(os.path.join(medien, foto["datei"]), pfad + ".teil")
    fertigstellen(pfad)
    return True


def aufraeumen(medien, eintraege, stimmen=()):
    """Entfernt nur eigene, nicht mehr gebrauchte Kopien aus dem Medienordner."""
    gebraucht = {e[k] for e in eintraege.values() for k in ("datei", "poster", "film") if e.get(k)}
    gebraucht |= {s["datei"] for s in stimmen}
    for datei in os.listdir(medien):
        if datei not in gebraucht and re.fullmatch(r"[0-9a-f]{32}\.\w+(\.teil)?", datei):
            os.remove(os.path.join(medien, datei))


def tailscale_adresse():
    for befehl in ("/usr/local/bin/tailscale", "/var/packages/Tailscale/target/bin/tailscale"):
        if os.path.exists(befehl):
            try:
                aus = subprocess.run([befehl, "ip", "-4"], stdout=subprocess.PIPE,
                                     stderr=subprocess.DEVNULL, timeout=10).stdout.decode()
            except (OSError, subprocess.SubprocessError):
                continue
            if re.match(r"100\.\d+\.\d+\.\d+", aus):
                return aus.split()[0]
    return None


def lauf(wahl):
    zustandsdatei = os.path.join(wahl.daten, "zustand.json")
    zustand = {}
    if os.path.exists(zustandsdatei):
        with open(zustandsdatei, encoding="utf-8") as f:
            zustand = json.load(f)
    # Der zufällige Ordnername ist der Schlüssel zur Seite; er bleibt für immer gleich.
    zustand.setdefault("ordner", "erinnerungen-" + secrets.token_hex(8))
    alt = zustand.setdefault("eintraege", {})

    def speichern():
        schreibe(zustandsdatei, json.dumps(zustand, ensure_ascii=False))
        os.chmod(zustandsdatei, 0o600)

    if not os.path.isdir(wahl.web):
        raise Fehler("Den Ordner %s gibt es nicht. Ist die Web Station installiert?" % wahl.web)
    ziel = os.path.join(wahl.web, zustand["ordner"])
    medien = os.path.join(ziel, "medien")
    for ordner in (ziel, medien):
        if not os.path.isdir(ordner):
            os.mkdir(ordner)
            os.chmod(ordner, 0o755)
    speichern()

    eintraege, probleme = {}, []
    alt_ordner = {k: e for k, e in alt.items() if k.startswith("o:")}
    alt_album = {k: e for k, e in alt.items() if k.startswith("i:")}

    if os.path.isdir(wahl.fotos):
        neu, ohne = aus_ordner(wahl.fotos, alt_ordner, medien)
        melde("Ordner „fotos“: %d Aufnahmen." % len(neu))
        if ohne:
            melde("  %d Dateien ohne Aufnahmedatum ausgelassen, z. B.: %s"
                  % (len(ohne), ", ".join(ohne[:10])))
        eintraege.update(neu)
    elif alt_ordner:
        # Ordner weg heißt eher „umbenannt" als „alles löschen".
        probleme.append("Der Ordner %s fehlt; seine Aufnahmen bleiben vorerst sichtbar." % wahl.fotos)
        eintraege.update(alt_ordner)

    if wahl.album:
        def zwischenstand(neu):
            zustand["eintraege"] = {**alt, **eintraege, **neu}
            speichern()
        try:
            eintraege.update(aus_album(wahl.album, alt_album, medien, zwischenstand))
        except Fehler as f:
            probleme.append(str(f))
            # Auch das behalten, was vor dem Abbruch schon geladen wurde.
            eintraege.update({k: e for k, e in zustand["eintraege"].items()
                              if k.startswith("i:")})
    zustand["eintraege"] = eintraege

    stimmen = zustand.get("stimmen", {})
    if os.path.isdir(wahl.stimmen):
        stimmen, hinweise = stimmen_holen(wahl.stimmen, stimmen, medien)
        tage = {e["zeit"][:10] for e in eintraege.values()}
        hinweise += ["%s: Von diesem Tag gibt es kein Foto, deshalb nicht zu hören" % s["tag"]
                     for s in stimmen.values() if s["tag"] not in tage]
        melde("Sprachnachrichten: %d." % len(stimmen))
        for h in hinweise:
            melde("  " + h)
    elif stimmen:
        probleme.append("Der Ordner %s fehlt; die Sprachnachrichten bleiben vorerst." % wahl.stimmen)
    zustand["stimmen"] = stimmen
    speichern()
    seite_schreiben(ziel, wahl.name, eintraege, stimmen.values(), wahl.von)
    aufraeumen(medien, eintraege, stimmen.values())
    hintergrund = hintergrund_schreiben(ziel, medien, eintraege, dt.date.today())

    link = "http://%s/%s/" % (tailscale_adresse() or "ADRESSE-DER-DISKSTATION", zustand["ordner"])
    schreibe(os.path.join(wahl.daten, "Link.txt"), "%s\nWidget: %swidget.html\nHintergrundbild: %shintergrund.html\n" % (link, link, link))
    melde("Insgesamt %d Aufnahmen auf der Seite." % len(eintraege))
    melde("Link: " + link)
    melde("Widget einrichten: %swidget.html" % link)
    melde("Hintergrundbild einrichten: %shintergrund.html" % link)
    if not hintergrund:
        melde("  Noch kein Foto im JPEG-Format da, deshalb gibt es noch kein Hintergrundbild.")
    if probleme:
        raise Fehler("\n".join(probleme))


def personenordner(person):
    """Ordner mit Fotos, Zustand und Link: ohne --person das Programm selbst, sonst ein
    Unterordner. So bleibt für die erste Person alles, wo es war."""
    if not person:
        return HIER
    if not re.fullmatch(r"\w[\w-]*", person) or person.lower() in ("seite", "fotos", "stimmen"):
        raise Fehler("--person %s geht nicht. Bitte ein einzelnes Wort aus Buchstaben und "
                     "Ziffern nehmen, nicht „seite“, „fotos“ oder „stimmen“." % person)
    ordner = os.path.join(HIER, person)
    # Kein chmod: Die Ordner sollen die Rechte des freigegebenen Ordners erben.
    for o in (ordner, os.path.join(ordner, "fotos"), os.path.join(ordner, "stimmen")):
        if o == ordner or not os.path.exists(os.path.join(ordner, "zustand.json")):
            os.makedirs(o, exist_ok=True)
    return ordner


def main():
    band = re.match(r"/volume\d+", HIER)
    p = argparse.ArgumentParser(description="Erinnerungen abholen und Webseite schreiben")
    p.add_argument("--name", default="", help="Vorname für die Begrüßung")
    p.add_argument("--album", default="", help="Adresse der „Öffentlichen Website“ des Albums")
    p.add_argument("--person", default="",
                   help="Weitere Person mit eigenem Unterordner und eigenem Link")
    p.add_argument("--fotos", default="", help="sonst der Ordner „fotos“")
    p.add_argument("--stimmen", default="", help="sonst der Ordner „stimmen“")
    p.add_argument("--von", default="", help="Wer erzählt, z. B. „Papa“ → „Papa erzählt“")
    p.add_argument("--web", default=(band.group(0) if band else "/volume1") + "/web")
    wahl = p.parse_args()
    melde("Weißt du noch? %s – %s" % (FASSUNG, dt.datetime.now().strftime("%d.%m.%Y %H:%M")))
    try:
        wahl.daten = personenordner(wahl.person)
    except Fehler as f:
        melde("ACHTUNG: %s" % f)
        return 1
    if wahl.person:
        melde("Für: %s (Ordner %s)" % (wahl.person, wahl.daten))
    wahl.fotos = wahl.fotos or os.path.join(wahl.daten, "fotos")
    wahl.stimmen = wahl.stimmen or os.path.join(wahl.daten, "stimmen")
    with open(os.path.join(wahl.daten, ".sperre"), "w") as sperre:
        try:
            fcntl.flock(sperre, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            melde("Es läuft schon ein Abruf.")
            return 0
        try:
            lauf(wahl)
        except Fehler as f:
            melde("ACHTUNG: %s" % f)
            return 1
    return 0


if __name__ == "__main__":
    for strom in (sys.stdout, sys.stderr):
        strom.reconfigure(encoding="utf-8", errors="replace")
    sys.exit(main())
