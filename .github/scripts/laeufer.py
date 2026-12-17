#!/usr/bin/env python3
"""macOS-Läufer: wählen, Fehlschläge einordnen, bei Engpässen neu versuchen.

Warum es das gibt
-----------------

GitHub hat zu wenige macOS-Läufer. Ein Auftrag, der keinen bekommt, wird
nach etwa einer Viertelstunde mit „The job was not acquired by Runner of
type hosted even after multiple attempts" abgebrochen — und der Lauf steht
ROT da, als hätte der Code einen Fehler. Gezählt im Dezember 2026: 48 von
85 roten macOS-Aufträgen der letzten Monate waren solche Engpässe, nur 37
echte Übersetzungsfehler. Ein roter Bau sagt also für sich allein NICHTS.

Drei Aufgaben, drei Befehle:

    laeufer.py pruefen LAUF-ID
        Ordnet jeden nicht grünen Auftrag eines Laufs ein (Programmfehler,
        Engpass, Umgebung, überholt, Zeitgrenze, unklar). Von Hand oder von
        Claude zu benutzen, BEVOR Code angefasst wird. Braucht `gh`.

    laeufer.py waehlen  (im Arbeitsablauf, Linux)
        Schreibt `laeufer=…` und `bauen=ja|nein` für $GITHUB_OUTPUT: welcher
        Läufer für diesen Versuch, und ob der Bau überhaupt nötig ist (nach
        einem Merge, dessen Stand auf dem Zweig schon grün gebaut wurde,
        nicht).

    laeufer.py wache  (im Arbeitsablauf, Linux, am Ende)
        Ordnet die Aufträge des eigenen Laufs ein. Nur bei Engpass oder
        Umgebungsfehler: wartet und stößt denselben Ablauf mit dem nächsten
        Versuch neu an — höchstens bis Versuch 4, also drei Wiederholungen.
        Programmfehler werden gemeldet, nie wiederholt.

Läuferfolge (nur kostenlose Standardläufer — `-large`/`-xlarge` kosten
Geld und sind tabu, siehe CLAUDE.md):

    Versuch 1  macos-latest     Apple Silicon, macOS 26, Xcode 26.6
    Versuch 2  macos-latest     dasselbe nach 3 Minuten Pause
    Versuch 3  macos-26-intel   Intel, macOS 26, Xcode 26.6 — eigener Pool,
                                gleiche Werkzeuge
    Versuch 4  macos-15         Apple Silicon, macOS 15, höchstens Xcode
                                26.3 — letzter Ausweg; ein Fehler HIER kann
                                am älteren SDK liegen, nicht am Code

Reine Standardbibliothek; GitHub wird über `gh api` gefragt (auf jedem
GitHub-Läufer vorhanden, Zugang über GH_TOKEN).
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import time

LAEUFER = {1: "macos-latest", 2: "macos-latest", 3: "macos-26-intel", 4: "macos-15"}
# Pause VOR dem jeweiligen Versuch, in Sekunden.
WARTEN = {2: 180, 3: 360, 4: 600}
LETZTER_VERSUCH = 4

# Woran GitHub einen Engpass oder Läuferausfall erkennen lässt (Anmerkungen
# des Auftrags). Die ersten beiden sind im Dezember 2026 gesehen worden.
ENGPASS = (
    "was not acquired by runner",
    "lost communication with the server",
    "runner has received a shutdown signal",
    "hosted runner encountered an error",
    "no runner matching",
    "could not find any runner",
)
UEBERHOLT = ("higher priority waiting request",)
ZEITGRENZE = ("exceeded the maximum execution time",)

# Schritte, deren Scheitern an der Maschine liegt, nicht am Code.
UMGEBUNGSSCHRITTE = {
    "set up job",
    "quelltext holen",
    "xcode wählen",
    "simulator wählen",
    "werkzeuge zeigen",
    "apple-tv-simulator wählen und starten",
}

HAUPTZWEIG = os.environ.get("HAUPTZWEIG", "main")


# ---------------------------------------------------------------- Werkzeuge

def gh(pfad: str, *extra: str) -> object:
    ergebnis = subprocess.run(["gh", "api", *extra, pfad], capture_output=True, text=True)
    if ergebnis.returncode != 0:
        raise RuntimeError(f"gh api {pfad}: {ergebnis.stderr.strip() or ergebnis.stdout.strip()}")
    return json.loads(ergebnis.stdout) if ergebnis.stdout.strip() else None


def git(*args: str) -> list[str]:
    ergebnis = subprocess.run(["git", *args], capture_output=True, text=True)
    if ergebnis.returncode != 0:
        raise RuntimeError(ergebnis.stderr.strip())
    return [z for z in ergebnis.stdout.splitlines() if z]


def repo() -> str:
    return os.environ.get("GITHUB_REPOSITORY", "Katonid/prae")


def ausgabe(**werte: str) -> None:
    for k, v in werte.items():
        print(f"{k}={v}")


def zusammenfassung(text: str) -> None:
    datei = os.environ.get("GITHUB_STEP_SUMMARY")
    if datei:
        with open(datei, "a", encoding="utf-8") as f:
            f.write(text + "\n")
    print(text, file=sys.stderr)


def versuch_lesen() -> int:
    try:
        n = int((os.environ.get("VERSUCH") or "1").strip())
    except ValueError:
        n = 1
    return min(max(n, 1), LETZTER_VERSUCH)


# ------------------------------------------------------------ Einordnung

def einordnen(auftrag: dict, anmerkungen: list[dict]) -> tuple[str, str]:
    """(Art, Begründung) eines nicht grünen Auftrags.

    Arten: programmfehler, engpass, umgebung, ueberholt, zeitgrenze, unklar.
    """
    texte = [str(a.get("message", "")) for a in anmerkungen if a.get("annotation_level") == "failure"]
    klein = " / ".join(texte).lower()
    if any(m in klein for m in UEBERHOLT):
        return "ueberholt", "von einem neueren Push abgelöst"
    if any(m in klein for m in ENGPASS):
        return "engpass", texte[0] if texte else "kein Läufer"
    if any(m in klein for m in ZEITGRENZE):
        return "zeitgrenze", "Zeitgrenze überschritten — hängt der Bau oder war der Läufer langsam?"
    gescheitert = [s["name"] for s in auftrag.get("steps") or [] if s.get("conclusion") == "failure"]
    if gescheitert:
        schritt = gescheitert[0]
        if schritt.strip().lower() in UMGEBUNGSSCHRITTE:
            return "umgebung", f"Schritt „{schritt}“ gescheitert (Maschine, nicht Code)"
        return "programmfehler", f"Schritt „{schritt}“ gescheitert"
    # Kein Läufer und keine Engpass-Anmerkung: so sieht auch ein von Hand
    # abgebrochener, noch wartender Auftrag aus. Nicht wiederholen.
    return "unklar", "abgebrochen ohne gescheiterten Schritt (von Hand?)"


def auftraege(lauf: str) -> list[dict]:
    daten = gh(f"repos/{repo()}/actions/runs/{lauf}/jobs?filter=latest&per_page=100")
    return list(daten.get("jobs", [])) if isinstance(daten, dict) else []


def anmerkungen(auftrag_id: int) -> list[dict]:
    try:
        daten = gh(f"repos/{repo()}/check-runs/{auftrag_id}/annotations?per_page=50")
        return list(daten) if isinstance(daten, list) else []
    except RuntimeError:
        return []


def lauf_einordnen(lauf: str, ohne: set[str] = frozenset()) -> list[tuple[dict, str, str]]:
    ergebnis = []
    for a in auftraege(lauf):
        if a.get("name") in ohne or a.get("status") != "completed":
            continue
        if a.get("conclusion") in ("success", "skipped", "neutral"):
            continue
        art, grund = einordnen(a, anmerkungen(a["id"]))
        ergebnis.append((a, art, grund))
    return ergebnis


ART_TEXT = {
    "programmfehler": "Programmfehler",
    "engpass": "Läufer-Engpass bei GitHub",
    "umgebung": "Umgebungsfehler",
    "ueberholt": "überholt",
    "zeitgrenze": "Zeitgrenze",
    "unklar": "unklar",
}


# ------------------------------------------------------------ Befehle

def befehl_pruefen(lauf: str) -> int:
    info = gh(f"repos/{repo()}/actions/runs/{lauf}")
    print(f"Lauf {lauf}: {info.get('name')} · {info.get('head_branch')} · "
          f"{info.get('event')} · {info.get('status')}/{info.get('conclusion')}")
    befunde = lauf_einordnen(lauf)
    if not befunde:
        print("Kein Auftrag gescheitert.")
        return 0
    for a, art, grund in befunde:
        laeufer = a.get("runner_name") or "—"
        print(f"  {a['name']:<34} {ART_TEXT[art]:<26} {grund}  [Läufer: {laeufer}]")
    arten = {art for _, art, _ in befunde}
    if arten & {"programmfehler"}:
        print("→ Mindestens ein echter Fehler: Protokoll lesen (gh api …/jobs/ID/logs).")
    if arten & {"engpass", "umgebung"}:
        print("→ Engpass/Umgebung: Code NICHT ändern. Die Läuferwache stößt selbst neu an;"
              " von Hand genügt rerun-failed-jobs.")
    return 0


def merge_ohne_neues(sha: str) -> tuple[str, str] | None:
    """Ist `sha` ein Merge, dessen Stand genau dem Zweig entspricht?

    Dann wurde dieser Stand auf dem Zweig schon gebaut. Gibt (erster,
    zweiter Elternteil) zurück, sonst None.
    """
    try:
        teile = git("rev-list", "--parents", "-n", "1", sha)[0].split()
        if len(teile) != 3:
            return None
        if git("rev-parse", f"{sha}^{{tree}}") != git("rev-parse", f"{teile[2]}^{{tree}}"):
            return None
        return teile[1], teile[2]
    except (RuntimeError, IndexError):
        return None


def muster_zu_regex(muster: str) -> re.Pattern[str]:
    """GitHubs Pfadmuster (`**`, `*`) als regulärer Ausdruck."""
    r = ""
    i = 0
    while i < len(muster):
        if muster.startswith("**/", i):
            r += "(?:.*/)?"
            i += 3
        elif muster.startswith("**", i):
            r += ".*"
            i += 2
        elif muster[i] == "*":
            r += "[^/]*"
            i += 1
        else:
            r += re.escape(muster[i])
            i += 1
    return re.compile(r + r"\Z")


def push_pfade(ablauf: str) -> list[str]:
    """Die `paths` unter `on: push:` eines Arbeitsablaufs (einfaches Lesen,
    genügt für die Form, in der sie hier stehen)."""
    pfade: list[str] = []
    zustand = ""
    with open(os.path.join(".github", "workflows", ablauf), encoding="utf-8") as f:
        for zeile in f:
            roh = zeile.rstrip("\n")
            if not roh.strip() or roh.lstrip().startswith("#"):
                continue
            einzug = len(roh) - len(roh.lstrip())
            text = roh.strip()
            if einzug == 0:
                zustand = "on" if text == "on:" else ""
            elif zustand == "on" and einzug == 2:
                zustand = "on-push" if text == "push:" else "on"
            elif zustand == "on-push" and einzug == 4:
                zustand = "on-push-paths" if text == "paths:" else "on-push"
            elif zustand == "on-push-paths" and einzug >= 6 and text.startswith("- "):
                pfade.append(text[2:].strip().strip("'\""))
            elif zustand == "on-push-paths" and einzug <= 4:
                zustand = "on-push"
    return pfade


def auf_zweig_gruen(ablauf: str, beruehrt, erster: str, zweiter: str, auftrag: str | None) -> bool:
    """Wurde auf dem Zweig ein Stand grün gebaut, der für diese Auswahl
    gleichwertig mit dem Ende des Zweiges ist?

    Gleichwertig ist jeder Commit ab dem letzten, der die betroffenen Pfade
    berührt hat — danach hat sich dort nichts mehr geändert. `auftrag`:
    Name des Matrix-Auftrags (eine App) oder None für den ganzen Lauf.
    """
    try:
        basis = git("merge-base", erster, zweiter)[0]
        commits = git("rev-list", "--first-parent", f"{basis}..{zweiter}")
    except (RuntimeError, IndexError):
        return False
    gueltig: list[str] = []
    for c in commits:  # neueste zuerst
        gueltig.append(c)
        try:
            dateien = git("diff", "--name-only", f"{c}^", c)
        except RuntimeError:
            return False
        if any(beruehrt(d) for d in dateien):
            break
    else:
        # Der Zweig hat die Pfade gar nicht berührt — dann stammt die
        # Änderung nicht von ihm. Lieber bauen.
        return False
    for c in gueltig:
        try:
            laeufe = gh(f"repos/{repo()}/actions/workflows/{ablauf}/runs?head_sha={c}&per_page=20")
        except RuntimeError:
            return False
        for lauf in laeufe.get("workflow_runs", []):
            if auftrag is None:
                if lauf.get("conclusion") == "success":
                    return True
                continue
            for a in auftraege(str(lauf["id"])):
                if a.get("name") == auftrag and a.get("conclusion") == "success":
                    return True
    return False


def befehl_waehlen(ablauf: str) -> int:
    versuch = versuch_lesen()
    ausgabe(laeufer=LAEUFER[versuch], versuch=str(versuch))
    ereignis = os.environ.get("EREIGNIS", "")
    zweig = os.environ.get("ZWEIG", "")
    sha = os.environ.get("SHA", "HEAD")
    if ereignis == "push" and zweig == HAUPTZWEIG:
        eltern = merge_ohne_neues(sha)
        if eltern:
            regeln = [muster_zu_regex(m) for m in push_pfade(ablauf)]
            if auf_zweig_gruen(ablauf, lambda d: any(r.match(d) for r in regeln), *eltern, None):
                ausgabe(bauen="nein", grund="Merge ohne neuen Stand — auf dem Zweig schon grün gebaut.")
                return 0
    ausgabe(bauen="ja", grund=f"Versuch {versuch} auf {LAEUFER[versuch]}.")
    return 0


def befehl_wache(ablauf: str) -> int:
    lauf = os.environ["GITHUB_RUN_ID"]
    versuch = versuch_lesen()
    zweig = os.environ.get("ZWEIG", "")
    sha = os.environ.get("SHA", "")
    eigene = {s.strip() for s in os.environ.get("EIGENE_AUFTRAEGE", "Läuferwache").split(",")}
    gueltige_apps = {s.strip() for s in os.environ.get("APP_AUFTRAEGE", "").split(",") if s.strip()}

    befunde = lauf_einordnen(lauf, ohne=eigene)
    zusammenfassung(f"### Läuferwache — Versuch {versuch} auf {LAEUFER[versuch]}")
    if not befunde:
        zusammenfassung("Nichts gescheitert.")
        return 0
    zusammenfassung("| Auftrag | Einordnung | Grund |\n|---|---|---|")
    for a, art, grund in befunde:
        zusammenfassung(f"| {a['name']} | {ART_TEXT[art]} | {grund} |")

    neu = [a["name"] for a, art, _ in befunde if art in ("engpass", "umgebung")]
    fehler = [a["name"] for a, art, _ in befunde if art == "programmfehler"]
    if fehler and versuch >= 3:
        zusammenfassung(f"\n⚠️ Gescheitert auf dem ERSATZläufer {LAEUFER[versuch]}. Vor jeder Codeänderung "
                        "auf macos-latest gegenprüfen — es kann am Läufer liegen.")
    elif fehler:
        zusammenfassung("\n❌ Echte Fehler — Protokoll des Auftrags lesen.")
    if not neu:
        return 0
    if versuch >= LETZTER_VERSUCH:
        zusammenfassung(f"\n🛑 Auch Versuch {versuch} bekam keinen brauchbaren Läufer. Keine weitere "
                        "Wiederholung — später von Hand neu anstoßen. Der Code ist NICHT der Grund.")
        return 0

    naechster = versuch + 1
    pause = WARTEN[naechster]
    zusammenfassung(f"\n🔁 Engpass/Umgebung bei {', '.join(neu)}. Versuch {naechster} auf "
                    f"{LAEUFER[naechster]} in {pause // 60} Minuten.")
    time.sleep(pause)

    # Gibt es inzwischen einen NEUEREN Lauf DIESES Ablaufs auf dem Zweig?
    # Dann übernimmt der. Nicht nach dem Kopf des Zweiges fragen: Ein
    # neuerer Commit, der die Pfade dieses Ablaufs nicht berührt, stößt ihn
    # gar nicht an (12/2026 so geschehen — Galerie blieb ohne Versuch 3).
    try:
        neuere = [
            l for l in gh(f"repos/{repo()}/actions/workflows/{ablauf}/runs?branch={zweig}&per_page=10")
            .get("workflow_runs", [])
            if int(l.get("id", 0)) > int(lauf)
        ]
    except (RuntimeError, ValueError):
        neuere = []
    if neuere:
        zusammenfassung(f"Inzwischen gibt es einen neueren Lauf dieses Ablaufs ({neuere[0]['id']}) — "
                        "der übernimmt. Keine Wiederholung.")
        return 0

    felder = ["-f", f"ref={zweig}", "-f", f"inputs[versuch]={naechster}"]
    if gueltige_apps:
        apps = [n for n in neu if n in gueltige_apps]
        if len(apps) != len(neu):
            apps = []  # Ein Nicht-App-Auftrag hing — dann alles wiederholen.
        if apps:
            felder += ["-f", f"inputs[apps]={','.join(apps)}"]
    gh(f"repos/{repo()}/actions/workflows/{ablauf}/dispatches", "-X", "POST", *felder)
    zusammenfassung(f"Versuch {naechster} angestoßen.")
    return 0


def main(argv: list[str]) -> int:
    if len(argv) >= 3 and argv[1] == "pruefen":
        return befehl_pruefen(argv[2])
    if len(argv) >= 2 and argv[1] in ("waehlen", "wache"):
        ablauf = os.environ.get("ABLAUF", "")
        if not ablauf:
            sys.exit("ABLAUF (Dateiname des Arbeitsablaufs) fehlt.")
        return befehl_waehlen(ablauf) if argv[1] == "waehlen" else befehl_wache(ablauf)
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
