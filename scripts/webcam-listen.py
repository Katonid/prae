#!/usr/bin/env python3
"""Legt den „… live“-Apps die aktuellen Kameralisten bei.

    python3 scripts/webcam-listen.py            kopieren
    python3 scripts/webcam-listen.py --pruefen  nur vergleichen und prüfen

Quelle sind die Listen in den `…-webcams`-Ordnern (so stehen sie auch auf
GitHub Pages), Ziel ist `<Ort>.js.txt` im Ordner der App.
"""
import json, pathlib, subprocess, sys

WURZEL = pathlib.Path(__file__).resolve().parent.parent
QUELLEN = {
    "harz": "harz-webcams/kameras.js", "berlin": "berlin-webcams/kameras.js", "ostsee": "ostsee-webcams/kameras.js",
    "berchtesgaden": "alpen-webcams/berchtesgaden.js", "wagrain": "alpen-webcams/wagrain.js",
    "toronto": "ontario-webcams/toronto.js", "niagara": "ontario-webcams/niagara.js",
    "paris": "staedte-webcams/paris.js", "london": "staedte-webcams/london.js",
    "muenchen": "staedte-webcams/muenchen.js", "hamburg": "staedte-webcams/hamburg.js",
    "bodensee": "regionen-webcams/bodensee.js", "eifel": "regionen-webcams/eifel.js", "dortmund": "regionen-webcams/dortmund.js",
    "schwarzwald": "regionen-webcams/schwarzwald.js", "ostfriesland": "regionen-webcams/ostfriesland.js", "newyork": "regionen-webcams/newyork.js",
    "bordeaux": "regionen-webcams/bordeaux.js",
    "nuernberg": "regionen-webcams/nuernberg.js", "prag": "regionen-webcams/prag.js", "suedtirol": "regionen-webcams/suedtirol.js",
    "koeln": "regionen-webcams/koeln.js", "zugspitze": "alpen-webcams/zugspitze.js",
    "kingston": "ontario-webcams/kingston.js", "ottawa": "ontario-webcams/ottawa.js",
}
APPS = {
    "BerlinLiveiOS/BerlinLive": ["berlin"], "OstseeLiveiOS/OstseeLive": ["ostsee"],
    "WebcamsLiveiOS/WebcamsLive": list(QUELLEN),
}

def kameras(pfad):
    skript = (pfad.read_text() + "\n;JSON.stringify(KAMERAS)")
    aus = subprocess.run(["osascript", "-l", "JavaScript", "-e", skript], capture_output=True, text=True)
    if aus.returncode: sys.exit(f"{pfad}: {aus.stderr}")
    return json.loads(aus.stdout)

nur_pruefen, fehler, gesehen = "--pruefen" in sys.argv, [], {}
for ort, datei in QUELLEN.items():
    liste = kameras(WURZEL / datei)
    print(f"{ort}: {len(liste)} Kameras")
    for k in liste:
        fehlt = [f for f in ("id", "ort", "blick", "farben", "seite") if not k.get(f)]
        if fehlt or not any(k.get(f) for f in ("stream", "player", "mjpeg", "foto", "bildseite", "youtube")):
            fehler.append(f"{ort}/{k.get('id')}: unvollständig {fehlt}")
        # Die Auswahl für die Fotoshow merkt sich nur die Kennung.
        if k["id"] in gesehen: fehler.append(f"{k['id']} gibt es in {gesehen[k['id']]} und {ort}")
        gesehen[k["id"]] = ort
for app, orte in APPS.items():
    for ort in orte:
        quelle, ziel = WURZEL / QUELLEN[ort], WURZEL / app / f"{ort}.js.txt"
        if ziel.exists() and ziel.read_bytes() == quelle.read_bytes(): continue
        if nur_pruefen: fehler.append(f"{ziel.relative_to(WURZEL)} ist nicht aktuell")
        else: ziel.write_bytes(quelle.read_bytes()); print("kopiert:", ziel.relative_to(WURZEL))
if fehler: sys.exit("\n".join(fehler))
