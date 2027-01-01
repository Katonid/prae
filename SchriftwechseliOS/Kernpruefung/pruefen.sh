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
    # Unter Last braucht er länger als eine Sekunde.
    for _ in $(seq 1 100); do nc -z localhost 11430 2>/dev/null && nc -z localhost 11465 2>/dev/null && break; sleep 0.2; done
fi
TMPDIR="$ziel" "$ziel/pruefung" "$@"
