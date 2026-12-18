#!/bin/sh
# Übersetzt den Rechnungsleser samt Grundtypen mit dem Test als Hauptprogramm
# und führt ihn aus. Braucht nur einen Swift-Compiler (Linux oder Mac).
set -e
hier="$(cd "$(dirname "$0")" && pwd)"
arbeit="$(mktemp -d)"
cp "$hier/LeserTest.swift" "$arbeit/main.swift"
"${SWIFTC:-swiftc}" -O -o "$arbeit/lesertest" \
  "$hier/../Belegmappe/Model/Grundtypen.swift" \
  "$hier/../Belegmappe/Dienste/Rechnungsleser.swift" \
  "$hier/../Belegmappe/Model/Rechnung.swift" \
  "$hier/../Belegmappe/Model/Abgleich.swift" \
  "$hier/../Belegmappe/Model/Namensbuch.swift" \
  "$hier/../Belegmappe/Model/Viereck.swift" \
  "$hier/../Belegmappe/Dienste/Zeilenbau.swift" \
  "$hier/../Belegmappe/Dienste/Bogenplan.swift" \
  "$hier/../Belegmappe/Model/Einreichung.swift" \
  "$hier/../Belegmappe/Model/Steuerjahr.swift" \
  "$hier/../Belegmappe/Dienste/Bescheidleser.swift" \
  "$hier/../Belegmappe/Dienste/KILeser.swift" \
  "$arbeit/main.swift"
"$arbeit/lesertest"
