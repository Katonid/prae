#!/bin/sh
# Übersetzt die Teile ohne Oberfläche (Größenschätzung, Lage auf dem Blatt,
# Bildeinstellung, Textwerkzeuge, Textsatz, Ecken, Vermessung, Ordner) mit ModellTest.swift als Hauptprogramm
# und führt die Prüfungen aus. Braucht nur einen Swift-Compiler — auch
# unter Linux (SWIFTC=/pfad/zu/swiftc).
set -e
hier="$(cd "$(dirname "$0")" && pwd)"
arbeit="$(mktemp -d)"
cp "$hier/ModellTest.swift" "$arbeit/main.swift"
"${SWIFTC:-swiftc}" -O -o "$arbeit/modelltest" \
  "$hier/../KopieAblage/Model/Format.swift" \
  "$hier/../KopieAblage/Model/Seitenlage.swift" \
  "$hier/../KopieAblage/Model/Bildeinstellung.swift" \
  "$hier/../KopieAblage/Model/Textwerkzeuge.swift" \
  "$hier/../KopieAblage/Model/Textsatz.swift" \
  "$hier/../KopieAblage/Model/Viereck.swift" \
  "$hier/../KopieAblage/Model/Vermessung.swift" \
  "$hier/../KopieAblage/Model/Ordnung.swift" \
  "$hier/../KopieAblage/Model/Kantenschliff.swift" \
  "$hier/../KopieAblage/Model/Belegdatum.swift" \
  "$hier/../KopieAblage/Model/Fragesuche.swift" \
  "$arbeit/main.swift"
"$arbeit/modelltest"
