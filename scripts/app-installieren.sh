#!/bin/bash
# Baut eine gemergte App aus main und installiert sie auf den Geräten des
# Nutzers und auf seinen Macs.
#
#     scripts/app-installieren.sh SchriftwechseliOS [--projekt NAME] [--auch GERÄT]
#
# Nur auf dem Mac mini. Die Geräteliste liegt örtlich, nicht in Git (das Repo
# ist öffentlich): ~/.config/xcode-geraete.txt. Geräte mit „ansage" bekommen
# die App nur mit --auch, ein Apple TV steht dort mit „tv". Für die Macs baut es die macOS-/Catalyst-Fassung;
# das Ablegen auf Mac mini und MacBook erledigt die Post-Action des Schemes.
# Gebaut wird im Hauptordner: Dort zählen die Commits wie in main.
set -uo pipefail
cd "$(dirname "$0")/.."
ordner="${1:?Projektordner fehlt, z. B. SchriftwechseliOS}"; ordner="${ordner%/}"; shift
name=""; auch="|"
while [ $# -gt 1 ]; do
    case "$1" in
        --projekt) name="$2" ;;
        --auch) auch="$auch$2|" ;;
        *) echo "Unbekannt: $1"; exit 1 ;;
    esac; shift 2
done
[ $# -eq 0 ] || { echo "Wert fehlt nach $1"; exit 1; }
[ "$(uname)" = Darwin ] || { echo "Geht nur auf dem Mac."; exit 1; }
liste="$HOME/.config/xcode-geraete.txt"
log="$HOME/Library/Logs/Xcode-MacMini-Deploy.log"

haupt="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
[ "$(git -C "$haupt" branch --show-current)" = main ] || { echo "$haupt steht nicht auf main."; exit 1; }
git -C "$haupt" pull -q --ff-only origin main || exit 1
[ -z "$(git -C "$haupt" status --porcelain -uno -- "$ordner")" ] || { echo "In $haupt/$ordner liegen eigene Änderungen."; exit 1; }
projekte=("$haupt/$ordner"/*.xcodeproj)
projekt="${projekte[0]}"; [ -z "$name" ] || projekt="$haupt/$ordner/$name.xcodeproj"
[ -d "$projekt" ] || { echo "Kein Xcode-Projekt: $projekt"; exit 1; }
scheme="$(basename "$projekt" .xcodeproj)"

bau="$(mktemp -d)"; trap 'rm -rf "$bau"' EXIT
fehler=0
bauen() { # Ziel
    xcodebuild build -project "$projekt" -scheme "$scheme" -configuration Release -destination "$1" \
        -derivedDataPath "$bau" -quiet > "$bau/protokoll" 2>&1 && return
    echo "FEHLER beim Bauen für $1:"; grep -i "error" "$bau/protokoll" | sort -u | head -10; fehler=1; return 1
}
# Zeilen mit „error:" nennt Xcode nur, um zu sagen, dass es dort NICHT geht.
ziele="$(xcodebuild -showdestinations -project "$projekt" -scheme "$scheme" 2>/dev/null | grep -v "error:")"

# 1. iPhone und iPad
if ! grep -q "platform:iOS," <<< "$ziele"; then echo "Keine iPhone-/iPad-App."
elif [ ! -f "$liste" ]; then echo "FEHLER: $liste fehlt."; fehler=1
elif bauen "generic/platform=iOS"; then
    app="$(ls -d "$bau"/Build/Products/Release-iphoneos/*.app | head -1)"
    lies() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Info.plist"; }
    echo "$scheme $(lies CFBundleShortVersionString) ($(lies CFBundleVersion))"
    while read -r wann kennung geraet; do
        case "$wann" in
            immer) ;;
            ansage) case "$auch" in *"|$geraet|"*) ;; *) echo "$geraet: ausgelassen (nur auf Ansage)"; continue ;; esac ;;
            *) continue ;;
        esac
        if xcrun devicectl device install app --timeout 90 --device "$kennung" "$app" > "$bau/geraet" 2>&1 < /dev/null
        then echo "$geraet: installiert"
        else echo "$geraet: NICHT installiert: $(grep -i "error" "$bau/geraet" | head -2 | tr '\n' ' ')"; fehler=1; fi
    done < "$liste"
fi

# 2. Apple TV
if grep -q "platform:tvOS," <<< "$ziele"; then
    if ! grep -q "^tv " "$liste" 2>/dev/null; then echo "Apple TV: keines eingetragen."
    elif bauen "generic/platform=tvOS"; then
        app="$(ls -d "$bau"/Build/Products/Release-appletvos/*.app | head -1)"
        while read -r wann kennung geraet; do
            [ "$wann" = tv ] || continue
            if xcrun devicectl device install app --timeout 90 --device "$kennung" "$app" > "$bau/geraet" 2>&1 < /dev/null
            then echo "$geraet: installiert"
            else echo "$geraet: NICHT installiert: $(grep -i "error" "$bau/geraet" | head -2 | tr '\n' ' ')"; fehler=1; fi
        done < "$liste"
    fi
fi

# 3. Macs. „Designed for iPad" ist keine Mac-Fassung.
mac=""
if grep "platform:macOS" <<< "$ziele" | grep -q "variant:Mac Catalyst"; then mac="generic/platform=macOS,variant=Mac Catalyst"
elif grep "platform:macOS" <<< "$ziele" | grep -qv "variant:"; then mac="generic/platform=macOS"; fi
if [ -z "$mac" ]; then echo "Keine Mac-Fassung."
else
    vorher="$(wc -l < "$log" 2>/dev/null || echo 0)"
    if bauen "$mac"; then
        neu="$(tail -n "+$((vorher + 1))" "$log" 2>/dev/null)"
        echo "${neu:-FEHLER: Die Mac-App wurde gebaut, aber nicht abgelegt (Post-Action fehlt?).}"
        grep -q "\[Mac mini\].*OK:" <<< "$neu" || fehler=1
    fi
fi
exit $fehler
