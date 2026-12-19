#!/bin/sh
# Baut vereinsverwaltung.zip – das Paket, das auf die DiskStation in den Ordner „web" kommt.
# Enthält NUR die Programmdateien: keine einstellungen.php, keine Testdaten.
set -e
cd "$(dirname "$0")"
rm -rf _paket vereinsverwaltung.zip
mkdir -p _paket/vereinsverwaltung
cp -r index.php style.css inc seiten _paket/vereinsverwaltung/
rm -f _paket/vereinsverwaltung/einstellungen.php
(cd _paket && TZ=UTC find vereinsverwaltung -exec touch -t 202601010000 {} + && zip -qrX ../vereinsverwaltung.zip vereinsverwaltung)
rm -rf _paket
unzip -l vereinsverwaltung.zip
