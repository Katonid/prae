"""python3 -m unittest discover -s tests   (im Ordner weisst-du-noch)"""
import datetime as dt
import io
import json
import os
import struct
import sys
import tempfile
import time
import types
import unittest
import urllib.error
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import abholen as a  # noqa: E402

LINK = "https://www.icloud.com/sharedalbum/de-de/#B0aTESTTESTTEST"


def exif(zeit, ordnung="<", nr=0x9003):
    """TIFF-Block mit DateTime (Bearbeitung, 2024) und dem Aufnahmedatum."""
    kopf = (b"II*\0" if ordnung == "<" else b"MM\0*") + struct.pack(ordnung + "I", 8)
    haupt = struct.pack(ordnung + "H", 2)
    haupt += struct.pack(ordnung + "HHII", 0x0132, 2, 20, 56)
    haupt += struct.pack(ordnung + "HHII", 0x8769, 4, 1, 38) + b"\0" * 4
    unter = struct.pack(ordnung + "H", 1) + struct.pack(ordnung + "HHII", nr, 2, 20, 76)
    unter += b"\0" * 4
    return kopf + haupt + unter + b"2024:01:01 00:00:00\0" + zeit.encode() + b"\0"


def jpeg(zeit, **k):
    block = b"Exif\0\0" + exif(zeit, **k)
    return b"\xff\xd8\xff\xe1" + struct.pack(">H", len(block) + 2) + block + b"\xff\xd9"


def atom(art, inhalt):
    return struct.pack(">I4s", len(inhalt) + 8, art) + inhalt


class Zeiten(unittest.TestCase):
    def setUp(self):
        os.environ["TZ"] = "Europe/Berlin"
        time.tzset()

    def datei(self, name, inhalt):
        ordner = tempfile.mkdtemp()
        pfad = os.path.join(ordner, name)
        with open(pfad, "wb") as f:
            f.write(inhalt)
        return a.aufnahmezeit(pfad)

    def test_exif(self):
        soll = dt.datetime(2019, 7, 14, 15, 2, 11)
        for ordnung in "<>":
            self.assertEqual(self.datei("a.jpg", jpeg("2019:07:14 15:02:11", ordnung=ordnung)), soll)

    def test_nur_bearbeitungsdatum_zaehlt_nicht(self):
        self.assertIsNone(self.datei("a.jpg", jpeg("2019:07:14 15:02:11", nr=0x1234)))

    def test_dateiname(self):
        self.assertEqual(self.datei("IMG_20190714_120301.jpg", b"x"), dt.datetime(2019, 7, 14, 12, 3, 1))
        self.assertEqual(self.datei("2019-07-14 Strand.jpg", b"x"), dt.datetime(2019, 7, 14, 12))
        self.assertIsNone(self.datei("IMG_4711.jpg", b"x"))
        self.assertIsNone(self.datei("20191399.jpg", b"x"))

    def test_video(self):
        text = atom(b"moov", b"xx2019-07-14T23:30:00+0200yy")
        self.assertEqual(self.datei("a.mov", atom(b"mdat", b"0" * 50) + text),
                         dt.datetime(2019, 7, 14, 23, 30))
        sekunden = int((dt.datetime(2019, 7, 14, 22, 30) - dt.datetime(1904, 1, 1)).total_seconds())
        mvhd = atom(b"moov", atom(b"mvhd", struct.pack(">III", 0, sekunden, sekunden)))
        self.assertEqual(self.datei("a.mp4", mvhd), dt.datetime(2019, 7, 15, 0, 30))
        self.assertIsNone(self.datei("a.mp4", b"\0\0\0\0kaputt"))


class Hintergrund(unittest.TestCase):
    def test_abstand(self):
        d = dt.date
        self.assertEqual(a.tagesabstand("2019-12-29T10:00", d(2026, 12, 29)), 0)
        self.assertEqual(a.tagesabstand("2019-01-02T10:00", d(2026, 12, 30)), 3)
        self.assertEqual(a.tagesabstand("2020-02-29T10:00", d(2026, 2, 28)), 0)
        self.assertEqual(a.tagesabstand("2020-02-29T10:00", d(2028, 2, 29)), 0)
        self.assertIsNone(a.tagesabstand("2026-12-28T10:00", d(2026, 12, 29)))

    def test_auswahl(self):
        with tempfile.TemporaryDirectory() as ziel:
            def e(datei, zeit, b, h, art="bild"):
                with open(os.path.join(ziel, datei), "w") as f:
                    f.write(datei)
                return {"datei": datei, "zeit": zeit, "art": art, "b": b, "h": h}
            alle = {str(n): x for n, x in enumerate([
                e("quer.jpg", "2020-12-29T09:00", 4, 3), e("hoch.jpg", "2019-12-29T09:00", 3, 4),
                e("fern.jpg", "2019-12-20T09:00", 3, 4), e("a.heic", "2018-12-29T09:00", 3, 4),
                e("v.mp4", "2018-12-29T09:00", 3, 4, "video")])}
            bild = os.path.join(ziel, "hintergrund.jpg")

            def inhalt(tag):
                self.assertTrue(a.hintergrund_schreiben(ziel, ziel, alle, tag))
                with open(bild) as f:
                    return f.read()
            self.assertEqual(inhalt(dt.date(2026, 12, 29)), "hoch.jpg")
            self.assertEqual(inhalt(dt.date(2026, 12, 21)), "fern.jpg")
            del alle["1"]
            self.assertEqual(inhalt(dt.date(2026, 12, 29)), "quer.jpg")
            # Gelöschte Fotos dürfen nicht als Hintergrund liegen bleiben.
            self.assertFalse(a.hintergrund_schreiben(ziel, ziel, {}, dt.date(2026, 12, 29)))
            self.assertFalse(os.path.exists(bild))


class Stimmen(unittest.TestCase):
    def test_namen(self):
        for name, soll in {
                "2019-12-29 Am Strand": ("2019-12-29", "Am Strand"),
                "29.12.2019": ("2019-12-29", ""), "3.7.2019 - Oma": ("2019-07-03", "Oma"),
                "Zelten_20190703": ("2019-07-03", "Zelten"),
                "2019-07-03 Fu\u0308ße": ("2019-07-03", "Füße"),
                "Neue Aufnahme 12": None, "31.02.2019": None}.items():
            self.assertEqual(a.stimme_aus_namen(name), soll, name)


class Abruf(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.fotos, self.web = os.path.join(self.t, "fotos"), os.path.join(self.t, "web")
        self.stimmen = os.path.join(self.t, "stimmen")
        os.mkdir(self.web)
        flicken = mock.patch.object(a, "HIER", self.t)
        flicken.start()
        self.addCleanup(flicken.stop)
        os.symlink(os.path.join(os.path.dirname(a.__file__), "seite"), os.path.join(self.t, "seite"))
        mock.patch.object(a, "melde").start()
        self.addCleanup(mock.patch.stopall)
        self.abrufe = []
        self.kaputt = self.server_fehlt = False
        self.kennung = "B0aTESTTESTTEST"
        self.album = [
            {"photoGuid": "G1", "dateCreated": "2018-12-28T10:00:00Z", "caption": " Hafen ",
             "derivatives": {"342": self.abl("klein", 3), "2049": self.abl("gross", 5)}},
            {"photoGuid": "G2", "dateCreated": "2020-07-14T22:30:00Z", "mediaAssetType": "video",
             "derivatives": {"720p": self.abl("film", 9), "PosterFrame": self.abl("poster", 40)}}]

    def abl(self, summe, groesse):
        return {"checksum": summe, "fileSize": str(groesse), "width": "40", "height": "30"}

    def urlopen(self, anfrage, **_):
        adresse = anfrage if isinstance(anfrage, str) else anfrage.full_url
        self.abrufe.append(adresse)
        if self.kaputt:
            raise urllib.error.URLError("weg")
        if "//p" in adresse and self.server_fehlt:
            raise urllib.error.URLError("Name unbekannt")
        if "sharedstreams" in adresse and "/%s/" % self.kennung not in adresse:
            raise urllib.error.HTTPError(adresse, 404, "", {}, io.BytesIO(b""))
        if "sharedstreams" in adresse and "p99-" not in adresse and not self.server_fehlt:
            raise urllib.error.HTTPError(adresse, 330, "", {}, io.BytesIO(
                b'{"X-Apple-MMe-Host":"p99-sharedstreams.icloud.com"}'))
        if adresse.endswith("webstream"):
            return io.BytesIO(json.dumps({"photos": self.album}).encode())
        if adresse.endswith("webasseturls"):
            return io.BytesIO(json.dumps({"items": {
                s: {"url_location": "cvws.example", "url_path": "/%s/%d" % (s, n)}
                for s, n in (("klein", 3), ("gross", 5), ("film", 9), ("poster", 40))}}).encode())
        return io.BytesIO(b"x" * int(adresse.rsplit("/", 1)[1]))

    def lauf(self, album=""):
        with mock.patch.object(a.urllib.request, "urlopen", self.urlopen):
            a.lauf(types.SimpleNamespace(name="Test", album=album, fotos=self.fotos, web=self.web,
                                         stimmen=self.stimmen, von="", daten=self.t))

    def seite(self):
        ordner = os.path.join(self.web, os.listdir(self.web)[0])
        self.assertEqual(len(os.listdir(self.web)), 1)
        with open(os.path.join(ordner, "daten.json"), encoding="utf-8") as f:
            return json.load(f)["eintraege"], sorted(os.listdir(os.path.join(ordner, "medien")))

    def stimmen_da(self):
        with open(os.path.join(self.web, os.listdir(self.web)[0], "daten.json"), encoding="utf-8") as f:
            return json.load(f)["stimmen"]

    def test_album(self):
        self.lauf(LINK)
        eintraege, medien = self.seite()
        self.assertEqual([e["zeit"] for e in eintraege], ["2018-12-28T11:00", "2020-07-15T00:30"])
        self.assertEqual(eintraege[0]["text"], "Hafen")
        self.assertEqual(eintraege[1]["art"], "video")
        self.assertEqual(len(medien), 3)
        self.abrufe.clear()
        self.lauf(LINK)
        self.assertEqual(self.seite(), (eintraege, medien))
        self.assertFalse([x for x in self.abrufe if "cvws" in x], "nichts doppelt laden")

    def test_ausfall_behaelt_bilder_und_loeschen_wirkt(self):
        self.lauf(LINK)
        vorher = self.seite()
        self.kaputt = True
        with self.assertRaises(a.Fehler):
            self.lauf(LINK)
        self.assertEqual(self.seite(), vorher)
        self.kaputt = False
        del self.album[1]
        self.lauf(LINK)
        self.assertEqual((len(self.seite()[0]), len(self.seite()[1])), (1, 1))

    def test_kennung_mit_sonderzeichen(self):
        self.kennung = "B0aTE-ST_TESTTE"
        for ende in ("", ";1234-ABCD", "\u200b", "\u201c"):
            link = "https://www.icloud.com/sharedalbum/#" + self.kennung + ende
            self.assertEqual(a.album_kennung(link), self.kennung)
        self.assertEqual(a.album_kennung("https://www.icloud.com/sharedalbum/%23" + self.kennung), self.kennung)
        self.lauf("https://www.icloud.com/sharedalbum/#" + self.kennung)
        self.assertEqual(len(self.seite()[0]), 2)

    def test_errechneter_server_fehlt(self):
        self.server_fehlt = True
        self.lauf(LINK)
        self.assertEqual(len(self.seite()[0]), 2)

    def test_unbekanntes_album_nennt_einzelheiten(self):
        self.kennung = "anders"
        with self.assertRaises(a.Fehler) as f:
            self.lauf(LINK)
        self.assertRegex(str(f.exception), r"404.*15 Zeichen.*„EST“.*p36-sharedstreams \(404\), sharedstreams \(404\)")
        self.assertNotIn("B0aTEST", str(f.exception))

    def test_zweite_person(self):
        def starte(*mehr):
            with mock.patch.object(sys, "argv", ["abholen.py", "--web", self.web, *mehr]):
                return a.main()

        def lies(pfad):
            with open(os.path.join(self.t, pfad), encoding="utf-8") as f:
                return f.read()

        os.makedirs(self.fotos)
        with open(os.path.join(self.fotos, "a.jpg"), "wb") as f:
            f.write(jpeg("2019:07:14 15:02:11"))
        self.assertEqual(starte("--name", "Eins"), 0)
        eins, seite_eins = lies("Link.txt"), self.seite()
        zustand = lies("zustand.json")

        self.assertEqual(starte("--name", "Zwei", "--person", "zwei"), 0)
        with open(os.path.join(self.t, "zwei", "fotos", "b.jpg"), "wb") as f:
            f.write(jpeg("2020:01:02 10:00:00"))
        self.assertEqual(starte("--name", "Zwei", "--person", "zwei"), 0)

        # Die erste Person merkt davon nichts, beide Links sind verschieden.
        self.assertEqual((lies("Link.txt"), lies("zustand.json")), (eins, zustand))
        ordner = {n: json.loads(lies(os.path.join("web", n, "daten.json"))) for n in os.listdir(self.web)}
        self.assertEqual({d["name"]: [e["zeit"][:10] for e in d["eintraege"]] for d in ordner.values()},
                         {"Eins": ["2019-07-14"], "Zwei": ["2020-01-02"]})
        self.assertNotEqual(lies("zwei/Link.txt"), eins)
        self.assertEqual(len(seite_eins[0]), 1)

        for falsch in ("fotos", "../x", "a b", "Seite"):
            self.assertEqual(starte("--person", falsch), 1, falsch)

    def test_text_nachgetragen(self):
        self.lauf(LINK)
        vorher, medien = self.seite()
        self.album[0]["caption"] = "Neuer Text"
        self.lauf(LINK)
        nachher, medien2 = self.seite()
        self.assertEqual(medien, medien2)
        self.assertEqual([e.get("text") for e in nachher if e["art"] == "bild"], ["Neuer Text"])

    def test_ordner(self):
        os.makedirs(os.path.join(self.fotos, "2019", "@eaDir"))
        for name, inhalt in {
                "2019/IMG_1.HEIC": jpeg("2019:07:14 15:02:11"), "2019/IMG_1.MOV": b"live",
                "2019/@eaDir/2019-01-01.jpg": b"klein", "IMG_2.JPG": b"ohne"}.items():
            with open(os.path.join(self.fotos, name), "wb") as f:
                f.write(inhalt)
        self.lauf()
        eintraege, medien = self.seite()
        self.assertEqual([e["zeit"] for e in eintraege], ["2019-07-14T15:02"])
        self.assertEqual(medien, sorted([eintraege[0]["datei"], eintraege[0]["film"]]))
        self.assertNotIn("filmstand", eintraege[0])
        self.lauf()
        self.assertEqual(self.seite(), (eintraege, medien))
        # Film weg: Das Foto bleibt, sein Film verschwindet. Film neu: kommt nachträglich dazu.
        film = os.path.join(self.fotos, "2019/IMG_1.MOV")
        os.rename(film, film + "x")
        self.lauf()
        self.assertEqual(self.seite()[1], [eintraege[0]["datei"]])
        self.assertNotIn("film", self.seite()[0][0])
        os.rename(film + "x", film)
        self.lauf()
        eintraege, medien = self.seite()
        self.assertEqual(len(medien), 2)
        os.rename(self.fotos, self.fotos + "2")
        with self.assertRaises(a.Fehler):
            self.lauf()
        self.assertEqual(self.seite(), (eintraege, medien))

    def test_stimmen(self):
        os.makedirs(self.stimmen)
        os.makedirs(self.fotos)
        with open(os.path.join(self.fotos, "a.jpg"), "wb") as f:
            f.write(jpeg("2019:07:14 15:02:11"))
        for name in ("14.07.2019 Am See.M4A", "Neue Aufnahme.m4a", "hier-hinein.txt",
                     "2019-07-14 x.qta", "2018-01-01.m4a"):
            with open(os.path.join(self.stimmen, name), "wb") as f:
                f.write(b"ton")
        with mock.patch.object(a, "melde") as m:
            self.lauf()
        text = "\n".join(c[0][0] for c in m.call_args_list)
        for teil in ("Sprachnachrichten: 2.", "Neue Aufnahme.m4a: kein Datum", "x.qta: Format",
                     "2018-01-01: Von diesem Tag"):
            self.assertIn(teil, text)
        vorher = self.stimmen_da()
        self.assertEqual([(s["tag"], s["titel"]) for s in vorher],
                         [("2019-07-14", "Am See"), ("2018-01-01", "")])
        self.assertEqual(len(self.seite()[1]), 3)
        self.lauf()
        self.assertEqual(self.stimmen_da(), vorher)
        os.remove(os.path.join(self.stimmen, "14.07.2019 Am See.M4A"))
        self.lauf()
        self.assertEqual(len(self.stimmen_da()), 1)
        self.assertEqual(len(self.seite()[1]), 2)
        os.rename(self.stimmen, self.stimmen + "2")
        with self.assertRaises(a.Fehler):
            self.lauf()
        self.assertEqual(len(self.stimmen_da()), 1)

    def test_neuer_albumlink_wird_erklaert(self):
        with self.assertRaisesRegex(a.Fehler, "iOS 27"):
            self.lauf("https://share.icloud.com/photos/0abc")


if __name__ == "__main__":
    unittest.main()
