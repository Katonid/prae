#!/usr/bin/env python3
"""Trägt den Aufruf des zentralen Mac-mini-Skripts in Xcode-Schemes ein.

    python3 scripts/macmini-postaction.py KopieAblageiOS [weitere Ordner …]
    python3 scripts/macmini-postaction.py --pruefen     # alle Schemes, ändert nichts

Eingetragen wird eine „Run Script Action" unter Build → Post-actions
(`/bin/bash`, Build-Einstellungen vom App-Target des Schemes). Wiederholtes
Ausführen ändert nichts; eine ältere Aktion, die das Skript eingebettet hat
oder anders aufruft, wird ersetzt. Fremde Post-Actions bleiben stehen.

Das Skript selbst liegt auf dem Mac mini des Nutzers, wo gebaut wird, und
schickt die App von dort ans MacBook. Der Titel der Aktion bleibt trotzdem
gleich, damit eingerichtete Schemes unverändert gelten. Hier stehen weder
Adressen noch Zugangsdaten, und das bleibt so.
"""

import glob
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

WURZEL = Path(__file__).resolve().parent.parent
TITEL = "Auf Mac mini bereitstellen"
SKRIPT = (
    'if [ -x "$HOME/bin/xcode-macmini-deploy.sh" ]; then\n'
    '    "$HOME/bin/xcode-macmini-deploy.sh"\n'
    'fi\n'
)
# Daran wird eine Bereitstellung erkannt — auch eine eingebettete alte.
MERKMAL = re.compile(r"macmini|mac[ _-]mini|\b(ssh|scp|rsync)\b", re.I)
AKTION = re.compile(r"[ \t]*<ExecutionAction\b.*?</ExecutionAction>[ \t]*\n", re.S)


def attribut(text):
    return (text.replace("&", "&amp;").replace('"', "&quot;")
            .replace("<", "&lt;").replace(">", "&gt;").replace("\n", "&#10;"))


def app_verweis(wurzel):
    """Der BuildableReference der App, die das Scheme startet."""
    for pfad in ("LaunchAction//BuildableReference", "BuildAction/BuildActionEntries//BuildableReference"):
        for r in wurzel.findall(pfad):
            if r.get("BuildableName", "").endswith(".app"):
                return r
    raise SystemExit("Scheme ohne App-Target")


def aktion(r):
    return f'''         <ExecutionAction
            ActionType = "Xcode.IDEStandardExecutionActionsCore.ExecutionActionType.ShellScriptAction">
            <ActionContent
               title = "{TITEL}"
               scriptText = "{attribut(SKRIPT)}"
               shellToInvoke = "/bin/bash">
               <EnvironmentBuildable>
                  <BuildableReference
                     BuildableIdentifier = "{r.get('BuildableIdentifier')}"
                     BlueprintIdentifier = "{r.get('BlueprintIdentifier')}"
                     BuildableName = "{attribut(r.get('BuildableName'))}"
                     BlueprintName = "{attribut(r.get('BlueprintName'))}"
                     ReferencedContainer = "{attribut(r.get('ReferencedContainer'))}">
                  </BuildableReference>
               </EnvironmentBuildable>
            </ActionContent>
         </ExecutionAction>
'''


def einrichten(scheme):
    alt = scheme.read_text(encoding="utf-8")
    neu_aktion = aktion(app_verweis(ET.fromstring(alt)))
    kopf = re.search(r"<BuildAction\b[^>]*>\n", alt)
    ende = alt.index("</BuildAction>")
    innen = alt[kopf.end():ende]
    block = re.search(r"[ \t]*<PostActions>\n(.*?)[ \t]*</PostActions>\n", innen, re.S)
    fremde = ""
    if block:
        fremde = "".join(a for a in AKTION.findall(block.group(1)) if not MERKMAL.search(a))
        innen = innen.replace(block.group(0), "", 1)
    neu_block = f"      <PostActions>\n{fremde}{neu_aktion}      </PostActions>\n"
    stelle = innen.index("      <BuildActionEntries>")
    neu = alt[:kopf.end()] + innen[:stelle] + neu_block + innen[stelle:] + alt[ende:]
    ET.fromstring(neu)
    if neu != alt:
        scheme.write_text(neu, encoding="utf-8")
    return neu != alt


def pruefen(scheme):
    """Leerer Text = in Ordnung, None = nicht eingerichtet, sonst der Fehler."""
    wurzel = ET.parse(scheme).getroot()
    treffer = [a for a in wurzel.findall("BuildAction/PostActions/ExecutionAction/ActionContent")
               if MERKMAL.search(a.get("scriptText", ""))]
    if not treffer:
        return None
    if len(treffer) > 1:
        return "mehrere Bereitstellungen"
    a, r = treffer[0], treffer[0].find("EnvironmentBuildable/BuildableReference")
    if a.get("scriptText") != SKRIPT or a.get("shellToInvoke") != "/bin/bash":
        return "weicht vom zentralen Aufruf ab"
    if r is None:
        return "keine Build-Einstellungen gewählt"
    projekt = (scheme.parents[2] / "project.pbxproj").read_text(encoding="utf-8")
    ziel = f"{r.get('BlueprintIdentifier')} /* {r.get('BlueprintName')} */ = {{\n\t\t\tisa = PBXNativeTarget;"
    if ziel not in projekt:
        return f"Target {r.get('BlueprintName')} gibt es im Projekt nicht"
    return ""


def schemes(ordner):
    return [Path(p) for p in sorted(glob.glob(
        str(WURZEL / ordner / "*.xcodeproj/xcshareddata/xcschemes/*.xcscheme")))]


def main():
    namen = sys.argv[1:]
    if not namen:
        raise SystemExit(__doc__)
    nur_pruefen = namen == ["--pruefen"]
    fehler = False
    for ordner in ["*"] if nur_pruefen else namen:
        gefunden = schemes(ordner)
        if not gefunden:
            print(f"{ordner}: kein Scheme gefunden")
            fehler = True
        for s in gefunden:
            geaendert = not nur_pruefen and einrichten(s)
            stand = pruefen(s)
            fehler |= bool(stand)
            text = {None: "nicht eingerichtet", "": "eingerichtet"}.get(stand, f"FEHLER – {stand}")
            print(f"{s.stem}: {text}{' (geändert)' if geaendert else ''}")
    return 1 if fehler else 0


if __name__ == "__main__":
    sys.exit(main())
