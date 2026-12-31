#!/bin/bash
# Baut harz-live.zip für den eigenen Webspace. Nach jeder neuen Fassung laufen lassen.
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/harz-live"
cp index.html app.js show.js kameras.js style.css icon.svg icon-klein.svg favicon.ico icon-180.png icon-192.png icon-512.png manifest.webmanifest LIESMICH.txt "$tmp/harz-live/"
rm -f harz-live.zip
(cd "$tmp" && zip -qrX harz-live.zip harz-live)
mv "$tmp/harz-live.zip" .
