#!/bin/sh
# Baut weisst-du-noch.zip – das Paket für die DiskStation. Nur Programmdateien:
# keine Fotos, kein zustand.json, kein Link.
set -e
cd "$(dirname "$0")"
rm -rf _paket weisst-du-noch.zip
mkdir -p _paket/weisst-du-noch/fotos _paket/weisst-du-noch/stimmen
cp -r abholen.py seite ANLEITUNG.md _paket/weisst-du-noch/
echo "Hier kommen die Fotos und Videos hinein, gern auch in Unterordnern." > _paket/weisst-du-noch/fotos/hier-hinein.txt
echo "Hier kommen die Sprachnachrichten hinein. Der Name beginnt mit dem Tag des Fotos: 2019-12-29 Am Strand.m4a" > _paket/weisst-du-noch/stimmen/hier-hinein.txt
find _paket -name '.DS_Store' -delete
(cd _paket && zip -qrX ../weisst-du-noch.zip weisst-du-noch)
rm -rf _paket
unzip -l weisst-du-noch.zip
