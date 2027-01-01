#!/bin/bash
# Holt den Stand aus main in den Hauptordner des Nutzers und öffnet das
# Projekt dort in Xcode, sodass nur noch Gerät wählen und ⌘R nötig ist.
#
#     scripts/xcode-verteilen.sh SchriftwechseliOS
#
# Nur auf dem Mac. Geöffnet wird nie die Arbeitskopie einer Sitzung: Die
# verschwindet irgendwann, und der Nutzer baute aus einem toten Ordner.
set -euo pipefail
cd "$(dirname "$0")/.."
ordner="${1:?Projektordner fehlt, z. B. SchriftwechseliOS}"; ordner="${ordner%/}"
[ "$(uname)" = Darwin ] || { echo "Geht nur auf dem Mac."; exit 1; }
haupt="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
[ "$(git -C "$haupt" branch --show-current)" = main ] || { echo "$haupt steht nicht auf main, nichts geändert."; exit 1; }
git -C "$haupt" pull -q --ff-only origin main
projekte=("$haupt/$ordner"/*.xcodeproj)
[ -d "${projekte[0]}" ] || { echo "Kein Xcode-Projekt in $haupt/$ordner."; exit 1; }
open -a Xcode "${projekte[0]}"
echo "An Xcode übergeben: ${projekte[0]}"
