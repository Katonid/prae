#!/bin/sh
# Baut vereinsverwaltung.zip – das Paket, das auf die DiskStation in den Ordner „web" kommt.
# Enthält NUR die Programmdateien: keine einstellungen.php, keine Testdaten.
set -e
cd "$(dirname "$0")"
rm -rf _paket vereinsverwaltung.zip
mkdir -p _paket/vereinsverwaltung
cp -r index.php pruefen.php style.css inc seiten karte lib _paket/vereinsverwaltung/
rm -f _paket/vereinsverwaltung/einstellungen.php
# Dateien bekommen bewusst das AKTUELLE Datum: PHP (OPcache) auf der DiskStation
# erkennt geänderte Dateien nur am Änderungsdatum. Ein festes Datum ließ dort
# nach dem Entpacken die alte Fassung weiterlaufen (Lehre 1.1.2).
touch_jetzt() { find _paket/vereinsverwaltung -exec touch {} +; }
touch_jetzt
(cd _paket && zip -qrX ../vereinsverwaltung.zip vereinsverwaltung)
rm -rf _paket
unzip -l vereinsverwaltung.zip
