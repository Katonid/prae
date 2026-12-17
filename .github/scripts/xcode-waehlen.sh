#!/bin/bash
# Sorgt dafür, dass auf dem macOS-Läufer ein Xcode ab MINDEST (Grundwert 26)
# aktiv ist — die Apps hier zielen auf iOS 26.
#
# Auf macos-latest und macos-26-intel ist das schon so (Xcode 26.6 als
# Vorgabe); dort ändert dieses Skript NICHTS. Nur auf dem letzten Ersatz,
# macos-15, ist Xcode 16.4 die Vorgabe und 26.x liegt daneben: dann wird
# das neueste vorhandene 26er gewählt.
#
# Findet sich keins, scheitert der Schritt „Xcode wählen" — die Läuferwache
# wertet das als Umgebungsfehler, nicht als Programmfehler.
set -euo pipefail
MINDEST="${MINDEST:-26}"

aktiv=$(xcodebuild -version | awk '/^Xcode/{print $2}')
haupt=${aktiv%%.*}
echo "Aktives Xcode: $aktiv ($(xcode-select -p))"
if [ "${haupt:-0}" -ge "$MINDEST" ]; then
  echo "Genügt (mindestens $MINDEST) — nichts geändert."
  exit 0
fi

# Neuestes Xcode_<MINDEST oder höher>.app, Betas ausgenommen.
kandidat=$(ls -d /Applications/Xcode_*.app 2>/dev/null \
  | grep -viE "beta|rc" \
  | sed -E 's#^/Applications/Xcode_([0-9.]+)\.app$#\1 &#' \
  | awk -v m="$MINDEST" '{split($1,v,"."); if (v[1]+0 >= m) print}' \
  | sort -V -k1,1 | tail -1 | cut -d' ' -f2)
if [ -z "$kandidat" ]; then
  echo "::error::Kein Xcode ab $MINDEST auf diesem Läufer ($(sw_vers -productVersion)). Umgebung, nicht Code."
  ls -d /Applications/Xcode*.app || true
  exit 1
fi
sudo xcode-select -s "$kandidat/Contents/Developer"
echo "Gewählt: $kandidat"
xcodebuild -version
