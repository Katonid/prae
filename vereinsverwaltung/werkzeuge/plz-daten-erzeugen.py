#!/usr/bin/env python3
"""Baut karte/plz.tsv aus dem GeoNames-Export DE.txt.

Quelle: https://download.geonames.org/export/zip/DE.zip (CC BY 4.0, GeoNames).
Aufruf:  python3 plz-daten-erzeugen.py /pfad/DE.txt > ../karte/plz.tsv
Zeilen:  PLZ <Tab> Ort <Tab> Breite <Tab> Länge  (sortiert nach PLZ)
"""
import sys

zeilen = set()
with open(sys.argv[1], encoding="utf-8") as f:
    for z in f:
        t = z.rstrip("\n").split("\t")
        if len(t) < 11 or not t[1].isdigit():
            continue
        zeilen.add((t[1], t[2], f"{float(t[9]):.4f}", f"{float(t[10]):.4f}"))
print("# PLZ-Koordinaten: GeoNames (geonames.org), CC BY 4.0")
for plz, ort, br, la in sorted(zeilen):
    print(f"{plz}\t{ort}\t{br}\t{la}")
