#!/bin/bash
# Prüft den Kern gegen den örtlichen Prüfserver (erfundene Mails), ohne Xcode.
#   pruefen.sh                  alles
#   pruefen.sh --echte-server   nur: sind die Server der Anbieter erreichbar?
set -e
cd "$(dirname "$0")"
ziel="$(mktemp -d)"
trap 'rm -rf "$ziel"; [ -z "$server" ] || kill "$server" 2>/dev/null' EXIT
"${SWIFTC:-swiftc}" -swift-version 5 -D DEBUG -O -o "$ziel/pruefung" main.swift ../Schriftwechsel/Kern/*.swift ../Schriftwechsel/Dienste/AppleMail.swift
if [ "$1" != "--echte-server" ]; then
    python3 pruefserver.py > "$ziel/server.log" & server=$!
    sleep 1
fi
TMPDIR="$ziel" "$ziel/pruefung" "$@"
