#!/usr/bin/env python3
"""Entscheidet, welche iOS-Apps ein Bau anfassen muss.

Gerufen vom Arbeitsablauf `.github/workflows/ios-apps-build.yml`. Schreibt
zwei Zeilen für `$GITHUB_OUTPUT`:

    matrix={"include":[{"ordner":"TafelbildiOS","app":"Tafelbild"}]}
    anzahl=1

Warum es das gibt
-----------------

Vorher horchte der Arbeitsablauf auf `**/*.swift` und baute daraufhin
**alle elf Apps**. Eine Änderung an Tafelbild ließ also Anstoß, Tagesspur,
Kartenwallet und acht weitere fertige Apps neu übersetzen — jede auf einem
eigenen macOS-Läufer. Da nur wenige macOS-Läufer gleichzeitig laufen
dürfen, warteten die Aufträge dann aufeinander: gemessen 2,7 bis 5,7
Minuten, für Bauten, die niemand angefordert hatte und deren Ergebnis
niemand ansah.

Jetzt wird gebaut, was sich geändert hat. Sonst nichts.

Was trotzdem alles baut
-----------------------

Ändert sich der Arbeitsablauf selbst, dieses Skript oder die gemeinsame
Vorprüfung, dann laufen alle Apps. Eine Änderung am Bauwerkzeug will man
überall geprüft haben — sonst fällt sie erst Wochen später bei einer App
auf, die gerade niemand anfasst.

Beim **ersten Push eines neuen Zweiges** gibt es keinen Vorgänger, gegen
den sich vergleichen ließe. Dann wird gegen den Hauptzweig verglichen —
das ist genau das, was dieser Zweig bisher geändert hat. Ohne diesen Weg
wäre der Rundumbau der Regelfall statt der Ausnahme, denn Arbeit beginnt
hier fast immer auf einem frischen Zweig.

Bleibt selbst das erfolglos (eine flache Kopie ohne Historie), wird alles
gebaut: Ein Bau zu viel ist harmlos — ein Bau zu wenig nicht.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys

# Ordner → Name des Xcode-Projekts und des Schemas. Die einzige Stelle, an
# der die Apps aufgezählt sind; der Arbeitsablauf holt sich die Auswahl
# hierher.
APPS = [
    ("AbfahrtstafeliOS", "Abfahrtstafel"),
    ("AlarmiOS", "Alarm"),
    ("AnstossiOS", "Anstoss"),
    ("BelegmappeiOS", "Belegmappe"),
    ("CadUsdEuriOS", "CadUsdEur"),
    ("ChronikiOS", "Chronik"),
    ("FernwehiOS", "Fernweh"),
    ("FlightMateiOS", "FlightMate"),
    ("Galerie360iOS", "Galerie360"),
    ("HimmelskompassiOS", "Himmelskompass"),
    ("Insta360DatumiOS", "Insta360Datum"),
    ("KalenderstudioiOS", "Kalenderstudio"),
    ("KamerablickiOS", "Kamerablick"),
    ("KartenwalletiOS", "Kartenwallet"),
    ("KlangkulisseiOS", "Klangkulisse"),
    ("PhotoLocatoriOS", "PhotoLocator"),
    ("PhotoSpotRadariOS", "PhotoSpotRadar"),
    ("PosterdruckiOS", "Posterdruck"),
    ("ReisekasseiOS", "Reisekasse"),
    ("RoutenplaneriOS", "Routenplaner"),
    ("SchreibspuriOS", "Schreibspur"),
    ("SoundboardiOS", "Soundboard"),
    ("TafelbildiOS", "Tafelbild"),
    ("TagesspuriOS", "Tagesspur"),
    ("TankbuchiOS", "Tankbuch"),
    ("UrlaubstagebuchiOS", "Urlaubstagebuch"),
]

# Ändert sich davon etwas, wird alles gebaut: Es bestimmt, WIE jede App
# übersetzt wird.
GEMEINSAM = (
    ".github/scripts/xcode-waehlen.sh",
    "scripts/swift-quelltext-pruefen.py",
)
# Der Arbeitsablauf selbst zählt nur, wenn sich sein macOS-Auftrag „build"
# geändert hat (12/2026). Vorher baute jede Änderung an Auswahl,
# Linux-Prüfung oder Läuferwache alle Apps neu — das sind über zwanzig
# macOS-Aufträge für eine Zeile, die keine App anders übersetzt. Aus
# demselben Grund löst dieses Auswahlskript keinen Rundumbau mehr aus:
# Was es wählt, steht sofort im Auftrag „Welche Apps?".
ABLAUF = ".github/workflows/ios-apps-build.yml"
VERGLEICH: list[str] = []  # Basis des letzten Vergleichs (für bau_teil_geaendert)

# Apps mit EIGENEM Arbeitsablauf, der sie bei jedem Push in ihren Ordner
# ohnehin übersetzt (Unit-Tests bzw. Tafelbilds eigener Bau). Bei einer
# gewöhnlichen Änderung baut „iOS-Apps bauen" sie NICHT noch einmal — das
# war ein zweiter macOS-Auftrag für dieselbe Übersetzung (Ansage des
# Nutzers 12/2026: keine unnötigen parallelen Aufträge). Keine davon wird
# als Mac-App gebaut, es geht also nichts verloren. Von Hand angefordert
# und beim Rundumbau sind sie weiter dabei.
EIGENER_ABLAUF = {
    "Tafelbild": "tafelbild-build.yml",
    "Galerie360": "galerie360app-test.yml",
    "Insta360Datum": "insta360datum-test.yml",
    "PhotoLocator": "photolocator-test.yml",
}

LEER = "0000000000000000000000000000000000000000"


def git(*args: str) -> list[str]:
    ergebnis = subprocess.run(["git", *args], capture_output=True, text=True)
    if ergebnis.returncode != 0:
        raise RuntimeError(ergebnis.stderr.strip())
    return [zeile for zeile in ergebnis.stdout.splitlines() if zeile]


def bau_teil(revision: str) -> str | None:
    """Der Auftrag „build" aus dem Arbeitsablauf an `revision`."""
    try:
        text = "\n".join(git("show", f"{revision}:{ABLAUF}")) + "\n"
    except RuntimeError:
        return None
    anfang = text.find("\n  build:\n")
    if anfang < 0:
        return None
    rest = text[anfang + 1:]
    import re
    naechster = re.search(r"\n  [A-Za-z0-9_-]+:\n", rest[1:])
    teil = rest if naechster is None else rest[: naechster.start() + 1]
    # Kommentare und Leerzeilen ändern nichts am Bau.
    return "\n".join(z for z in teil.splitlines() if z.strip() and not z.strip().startswith("#"))


def bau_teil_geaendert() -> bool:
    """Hat sich der macOS-Auftrag „build" geändert? Im Zweifel ja."""
    if not VERGLEICH:
        return True
    vorher, nachher = bau_teil(VERGLEICH[0]), bau_teil(os.environ.get("SHA", "HEAD"))
    return vorher is None or nachher is None or vorher != nachher


def geaenderte_dateien() -> list[str] | None:
    """Welche Dateien dieser Anstoß berührt — None heißt „nicht feststellbar"."""
    VERGLEICH.clear()
    ereignis = os.environ.get("EREIGNIS", "")
    sha = os.environ.get("SHA", "HEAD")

    if ereignis == "pull_request":
        basis = os.environ.get("BASIS", "")
        if not basis or basis == LEER:
            return None
        try:
            return git("diff", "--name-only", f"{basis}...{sha}")
        except RuntimeError:
            return None

    vorher = os.environ.get("VORHER", "")
    if vorher and vorher != LEER:
        try:
            dateien = git("diff", "--name-only", vorher, sha)
            VERGLEICH.append(vorher)
            return dateien
        except RuntimeError:
            # Der Vorgänger liegt nicht mehr vor (Zweig neu geschrieben,
            # Historie gekürzt) — weiter unten gegen den Hauptzweig.
            pass

    # Erster Push eines neuen Zweiges: Es gibt keinen Vorgänger. Dann gegen
    # den Hauptzweig vergleichen — das ist genau das, was dieser Zweig
    # bisher geändert hat.
    #
    # Ohne diesen Weg baute der allererste Push eines Zweiges jedes Mal
    # alle elf Apps, und da Arbeit hier fast immer auf einem frischen Zweig
    # beginnt, wäre das der Regelfall statt der Ausnahme gewesen.
    haupt = os.environ.get("HAUPTZWEIG", "main")
    for verweis in (f"origin/{haupt}", haupt):
        try:
            basis = git("merge-base", verweis, sha)[0]
        except (RuntimeError, IndexError):
            continue
        if basis == sha:
            # Der Zweig ist noch nicht weiter als der Hauptzweig.
            return []
        try:
            dateien = git("diff", "--name-only", basis, sha)
            VERGLEICH.append(basis)
            return dateien
        except RuntimeError:
            continue
    return None


def schon_auf_zweig_gebaut(getroffen: list[dict[str, str]]) -> list[dict[str, str]]:
    """Nach einem Merge auf den Hauptzweig: Apps, deren Stand auf dem Zweig
    schon grün gebaut wurde, fallen heraus.

    Nur wenn der Merge-Commit GENAU den Stand des Zweiges trägt (der Zweig
    war auf dem neuesten Stand). Je App muss ein grüner Auftrag dieser App
    an einem Commit vorliegen, nach dem sich ihr Ordner und das Gemeinsame
    nicht mehr geändert haben. Im Zweifel wird gebaut.
    """
    if os.environ.get("EREIGNIS") != "push" or os.environ.get("ZWEIG") != os.environ.get("HAUPTZWEIG", "main"):
        return getroffen
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    try:
        import laeufer
        eltern = laeufer.merge_ohne_neues(os.environ.get("SHA", "HEAD"))
        if not eltern:
            return getroffen
        bleiben = []
        for eintrag in getroffen:
            ordner = eintrag["ordner"] + "/"
            beruehrt = lambda d, o=ordner: d.startswith(o) or d in GEMEINSAM
            if not laeufer.auf_zweig_gruen("ios-apps-build.yml", beruehrt, *eltern, eintrag["app"]):
                bleiben.append(eintrag)
        return bleiben
    except Exception as fehler:  # noqa: BLE001 — im Zweifel bauen
        print(f"Merge-Prüfung übersprungen: {fehler}", file=sys.stderr)
        return getroffen


def auswahl() -> tuple[list[dict[str, str]], str]:
    """Die zu bauenden Apps und ein Satz, warum."""
    liste = [n.strip() for n in os.environ.get("LISTE", "").split(",") if n.strip()]
    if liste:
        # Von der Läuferwache: nur die Apps, die keinen Läufer bekamen.
        treffer = [{"ordner": o, "app": a} for o, a in APPS if a in liste]
        versuch = os.environ.get("VERSUCH", "?")
        return treffer, f"Wiederholung (Versuch {versuch}) nach Läufer-Engpass: {', '.join(e['app'] for e in treffer)}."

    wunsch = os.environ.get("WUNSCH", "").strip()
    if wunsch and wunsch != "alle":
        treffer = [{"ordner": o, "app": a} for o, a in APPS if a == wunsch]
        if treffer:
            return treffer, f"Von Hand angefordert: {wunsch}."
        return [], f"Unbekannte App „{wunsch}“ — nichts zu bauen."
    if wunsch == "alle":
        return [{"ordner": o, "app": a} for o, a in APPS], "Von Hand angefordert: alle."

    dateien = geaenderte_dateien()
    if dateien is None:
        return ([{"ordner": o, "app": a} for o, a in APPS],
                "Die geänderten Dateien ließen sich nicht feststellen — "
                "sicherheitshalber alle.")

    if any(datei in GEMEINSAM for datei in dateien) or (ABLAUF in dateien and bau_teil_geaendert()):
        alle = [{"ordner": o, "app": a} for o, a in APPS]
        rest = schon_auf_zweig_gebaut(alle)
        if len(rest) < len(alle):
            return rest, (f"Etwas Gemeinsames hat sich geändert — alle, außer den "
                          f"{len(alle) - len(rest)} schon auf dem Zweig grün gebauten.")
        return alle, "Etwas Gemeinsames hat sich geändert — alle."

    getroffen = [
        {"ordner": ordner, "app": app}
        for ordner, app in APPS
        if any(datei.startswith(ordner + "/") for datei in dateien)
    ]
    if not getroffen:
        return [], "Keine App-Ordner berührt — nichts zu bauen."
    eigen = [e["app"] for e in getroffen if e["app"] in EIGENER_ABLAUF]
    getroffen = [e for e in getroffen if e["app"] not in EIGENER_ABLAUF]
    zusatz = f" (Eigener Ablauf baut: {', '.join(eigen)}.)" if eigen else ""
    vorher = {e["app"] for e in getroffen}
    getroffen = schon_auf_zweig_gebaut(getroffen)
    schon = sorted(vorher - {e["app"] for e in getroffen})
    if schon:
        zusatz += f" (Auf dem Zweig schon grün gebaut: {', '.join(schon)}.)"
    if not getroffen:
        return [], "Nichts zu bauen." + zusatz
    namen = ", ".join(eintrag["app"] for eintrag in getroffen)
    return getroffen, f"Geändert: {namen}.{zusatz}"


def main() -> None:
    gewaehlt, grund = auswahl()
    # Auf stderr, damit es im Protokoll steht, ohne die Ausgabe zu stören.
    print(grund, file=sys.stderr)
    print(f"matrix={json.dumps({'include': gewaehlt}, separators=(',', ':'))}")
    print(f"anzahl={len(gewaehlt)}")
    print(f"grund={grund}")


if __name__ == "__main__":
    main()
