#!/bin/bash
# Prüft den Kern (Namen, Ordner, Formular, DSM-Antworten) ohne Xcode –
# macOS oder Linux (dort: SWIFTC=/pfad/swiftc).
set -e
cd "$(dirname "$0")"
ziel="$(mktemp -d)"
trap 'rm -rf "$ziel"' EXIT
"${SWIFTC:-swiftc}" -o "$ziel/pruefung" main.swift ../Fotohafen/Kern/*.swift
"$ziel/pruefung"
