#!/bin/sh
# Baut vereinsverwaltung.zip – das Paket, das auf die DiskStation in den Ordner „web" kommt.
# Enthält NUR die Programmdateien: keine einstellungen.php, keine Testdaten.
set -e
cd "$(dirname "$0")"
rm -rf _paket vereinsverwaltung.zip
mkdir -p _paket/vereinsverwaltung
cp -r index.php pruefen.php style.css inc seiten karte lib symbol _paket/vereinsverwaltung/
rm -f _paket/vereinsverwaltung/einstellungen.php
# Dateien bekommen bewusst das AKTUELLE Datum: PHP (OPcache) auf der DiskStation
# erkennt geänderte Dateien nur am Änderungsdatum. Ein festes Datum ließ dort
# nach dem Entpacken die alte Fassung weiterlaufen (Lehre 1.1.2).
touch_jetzt() { find _paket/vereinsverwaltung -exec touch {} +; }
touch_jetzt
(cd _paket && zip -qrX ../vereinsverwaltung.zip vereinsverwaltung)
# Dasselbe noch einmal mit dem Ordnernamen „vereinsdemo": in „web" entpackt,
# landet es in der Vorführ-Kopie statt in der echten Installation (1.8.1).
rm -f vereinsdemo.zip
mv _paket/vereinsverwaltung _paket/vereinsdemo
(cd _paket && zip -qrX ../vereinsdemo.zip vereinsdemo)
rm -rf _paket
unzip -l vereinsverwaltung.zip | tail -1
unzip -l vereinsdemo.zip | tail -1

# Vorführdatenbank „vereinsdemo" (20 erfundene Mitglieder) – phpMyAdmin liest
# die Zip unter „Importieren" direkt ein. Neu bauen, damit die Tabellen der
# App (vv_…) immer zur aktuellen Fassung passen.
rm -rf _demo vorfuehrdaten.zip
mkdir _demo
python3 testdaten/vorfuehrung-erzeugen.py > _demo/vorfuehrung.sql
find _demo -exec touch {} +
(cd _demo && zip -qX ../vorfuehrdaten.zip vorfuehrung.sql)
rm -rf _demo
unzip -l vorfuehrdaten.zip
