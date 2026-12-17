#!/usr/bin/env python3
"""Zeichnet das App-Symbol der Belegmappe (1024 x 1024, ohne Transparenz).

Aufruf:  python3 BelegmappeiOS/scripts/make-icon.py

Dasselbe Zeichen wie beim Start der App (`Markenzeichen`): drei
aufgefächerte Blätter, das vordere weiß mit Zeilen, unten rechts ein
grünes Siegel mit Häkchen — auf einem diagonalen Verlauf von Petrol nach
Violett. Auf dem Homescreen misst ein Symbol vierzig Bildpunkte; dort
trägt es eine FARBE und eine FORM (Lehre aus dem Reisebuch 1.0.20), also
kräftiger Grund, ein großes weißes Blatt, ein kräftiger Punkt. Alles
bleibt zwischen 120 und 904 — näher an der Ecke schneidet iOS weg.
"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

N = 1024
S = 4  # Überabtastung gegen Treppen
G = N * S

def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

PETROL = (8, 128, 133)
VIOLETT = (92, 69, 204)
TINTE = (23, 28, 69)
MINZE = (41, 189, 143)
KORALLE = (250, 112, 79)

# Verlauf diagonal
grund = Image.new("RGB", (G, G))
px = grund.load()
for y in range(0, G, S):
    for x in range(0, G, S):
        t = (x + y) / (2 * G)
        c = mix(PETROL, VIOLETT, t)
        c = mix(c, TINTE, max(0, (y / G) - 0.55) * 0.6)
        for dy in range(S):
            for dx in range(S):
                px[x + dx, y + dy] = c

def blatt(w, h, farbe, winkel, mitte, schatten=False):
    ebene = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    d = ImageDraw.Draw(ebene)
    x0, y0 = mitte[0] - w / 2, mitte[1] - h / 2
    d.rounded_rectangle([x0, y0, x0 + w, y0 + h], radius=w * 0.11, fill=farbe)
    ebene = ebene.rotate(winkel, center=(mitte[0], y0 + h), resample=Image.BICUBIC)
    if schatten:
        s = Image.new("RGBA", (G, G), (0, 0, 0, 0))
        sd = ImageDraw.Draw(s)
        sd.rounded_rectangle([x0, y0 + 30 * S, x0 + w, y0 + h + 30 * S], radius=w * 0.11, fill=(0, 0, 0, 110))
        s = s.filter(ImageFilter.GaussianBlur(28 * S))
        return s, ebene
    return None, ebene

w, h = 470 * S, 600 * S
mitte = (500 * S, 505 * S)
bild = grund.convert("RGBA")
for farbe, winkel, versatz in [((255, 255, 255, 80), 15, -70), ((255, 255, 255, 140), -9, 60)]:
    _, e = blatt(w, h, farbe, winkel, (mitte[0] + versatz * S, mitte[1]))
    bild = Image.alpha_composite(bild, e)
s, e = blatt(w, h, (255, 255, 255, 255), 0, mitte, schatten=True)
bild = Image.alpha_composite(bild, s)
bild = Image.alpha_composite(bild, e)

d = ImageDraw.Draw(bild)
x0, y0 = mitte[0] - w / 2, mitte[1] - h / 2
rand = 62 * S
# Kopfzeile in Petrol, dann graue Zeilen
d.rounded_rectangle([x0 + rand, y0 + rand, x0 + rand + 210 * S, y0 + rand + 34 * S], radius=17 * S, fill=PETROL)
for i, breite in enumerate([330, 330, 300, 200]):
    yy = y0 + rand + (90 + i * 62) * S
    d.rounded_rectangle([x0 + rand, yy, x0 + rand + breite * S, yy + 24 * S], radius=12 * S, fill=(210, 214, 228))
# Betragsbalken unten rechts in Koralle
d.rounded_rectangle([x0 + w - rand - 150 * S, y0 + h - rand - 40 * S, x0 + w - rand, y0 + h - rand - 8 * S],
                    radius=16 * S, fill=KORALLE)

# Siegel mit Häkchen
cx, cy, r = 745 * S, 735 * S, 150 * S
zacken = []
for i in range(24):
    a = i / 24 * 2 * math.pi
    rr = r if i % 2 == 0 else r * 0.86
    zacken.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
sch = Image.new("RGBA", (G, G), (0, 0, 0, 0))
ImageDraw.Draw(sch).polygon([(x, y + 18 * S) for x, y in zacken], fill=(0, 0, 0, 90))
sch = sch.filter(ImageFilter.GaussianBlur(16 * S))
bild = Image.alpha_composite(bild, sch)
d = ImageDraw.Draw(bild)
d.polygon(zacken, fill=MINZE)
d.ellipse([cx - r * 0.93, cy - r * 0.93, cx + r * 0.93, cy + r * 0.93], outline=(255, 255, 255, 255), width=10 * S)
haken = [(cx - 62 * S, cy + 2 * S), (cx - 16 * S, cy + 48 * S), (cx + 66 * S, cy - 46 * S)]
d.line(haken, fill=(255, 255, 255, 255), width=34 * S, joint="curve")
for p in [haken[0], haken[2]]:
    d.ellipse([p[0] - 17 * S, p[1] - 17 * S, p[0] + 17 * S, p[1] + 17 * S], fill=(255, 255, 255, 255))

fertig = bild.convert("RGB").resize((N, N), Image.LANCZOS)
ziel = os.path.join(os.path.dirname(__file__), "..", "Belegmappe", "Assets.xcassets", "AppIcon.appiconset", "AppIcon1024.png")
fertig.save(ziel)
print("geschrieben:", os.path.normpath(ziel))
