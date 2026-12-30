#!/bin/bash
# Prüft die Tagesrechnung ohne Xcode-Projekt.
set -e
cd "$(dirname "$0")"
ziel=$(mktemp -d); trap 'rm -rf "$ziel"' EXIT
${SWIFTC:-swiftc} ../Gemeinsam/Kern/*.swift main.swift -o "$ziel/pruefung"
"$ziel/pruefung"
${SWIFTC:-swiftc} -swift-version 5 ../Gemeinsam/Geduld.swift Geduld/main.swift -o "$ziel/geduld"
"$ziel/geduld"
