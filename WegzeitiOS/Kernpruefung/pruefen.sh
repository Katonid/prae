#!/bin/bash
# Prüft den Kern (GPX lesen, Reglerachse) ohne Xcode – macOS oder Linux.
set -e
cd "$(dirname "$0")"
ziel="$(mktemp -d)"
trap 'rm -rf "$ziel"' EXIT
"${SWIFTC:-swiftc}" -O -o "$ziel/pruefung" main.swift ../Wegzeit/Kern/*.swift
"$ziel/pruefung"
