#!/bin/sh
# linux-pruefung — läuft in „iOS-Apps bauen" auf Linux (Auftrag „Linux-Prüfungen").
# Übersetzt den Rechnungsleser samt Grundtypen mit dem Test als Hauptprogramm
# und führt ihn aus. Braucht nur einen Swift-Compiler (Linux oder Mac).
set -e
hier="$(cd "$(dirname "$0")" && pwd)"
arbeit="$(mktemp -d)"
cp "$hier/LeserTest.swift" "$arbeit/main.swift"
"${SWIFTC:-swiftc}" -O -o "$arbeit/lesertest" \
  "$hier/../Belegmappe/Model/Grundtypen.swift" \
  "$hier/../Belegmappe/Dienste/Rechnungsleser.swift" \
  "$arbeit/main.swift"
"$arbeit/lesertest"
