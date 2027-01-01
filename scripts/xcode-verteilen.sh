#!/bin/bash
# Archiviert eine iOS-App und öffnet das Archiv in Xcode (Organizer), sodass
# nur noch „Distribute App" zu drücken ist. Lädt selbst nichts hoch.
#
#     scripts/xcode-verteilen.sh SchriftwechseliOS [Scheme]
#
# Nur auf dem Mac. Archiviert wird genau das, was in main steht: Weicht der
# Projektordner davon ab, bricht das Skript ab.
set -euo pipefail
cd "$(dirname "$0")/.."
ordner="${1:?Projektordner fehlt, z. B. SchriftwechseliOS}"; ordner="${ordner%/}"
[ "$(uname)" = Darwin ] || { echo "Geht nur auf dem Mac."; exit 1; }
projekte=("$ordner"/*.xcodeproj)
[ -d "${projekte[0]}" ] || { echo "Kein Xcode-Projekt in $ordner."; exit 1; }
projekt="${projekte[0]}"
scheme="${2:-$(basename "$projekt" .xcodeproj)}"

git fetch -q origin main
if ! git diff --quiet origin/main -- "$ordner" || [ -n "$(git status --porcelain -- "$ordner")" ]; then
    echo "$ordner weicht von main ab — erst einfügen, dann verteilen."; exit 1
fi

ziel="$HOME/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)/$scheme $(date +%H.%M.%S).xcarchive"
bau="$(mktemp -d)"; trap 'rm -rf "$bau"' EXIT
xcodebuild archive -project "$projekt" -scheme "$scheme" -destination 'generic/platform=iOS' \
    -archivePath "$ziel" -derivedDataPath "$bau" -quiet
lies() { /usr/libexec/PlistBuddy -c "Print :ApplicationProperties:$1" "$ziel/Info.plist"; }
echo "Archiv: $scheme $(lies CFBundleShortVersionString) ($(lies CFBundleVersion))"
open -a Xcode "$ziel"
