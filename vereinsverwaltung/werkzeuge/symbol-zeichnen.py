# Zeichnet die App-Symbole als SVG: symbol.svg (Sonne mit „SuN") und symbol-demo.svg
# (Segelboot mit gelbem DEMO-Band). Danach: node werkzeuge/symbol-rendern.js <ordner> 32,180,192
# und die PNGs nach symbol/ kopieren. Aufruf: python3 werkzeuge/symbol-zeichnen.py <ordner>
import sys
def sonne():
    """Symbol der echten App (seit 1.8.3, Wunsch des Nutzers): Sonne mit
    Strahlen und „SuN" in Rot auf blauem Himmel. Der Verein segelt nicht –
    das Segelboot bleibt nur der Vorführung (fiktiver Verein „Musterhafen")."""
    import math
    cx, cy = 512, 512
    s = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
<defs>
 <linearGradient id="g" x1="0" y1="0" x2="0.3" y2="1"><stop offset="0" stop-color="#3a8ee0"/><stop offset="1" stop-color="#14497f"/></linearGradient>
 <radialGradient id="k" cx="0.4" cy="0.35" r="0.75"><stop offset="0" stop-color="#ffe27a"/><stop offset="1" stop-color="#ffb52e"/></radialGradient>
</defs>
<rect width="1024" height="1024" fill="url(#g)"/>
"""
    for i in range(12):
        a = 2 * math.pi * i / 12 - math.pi / 2
        b = math.pi / 12 * 0.42
        r1, r2 = 300, (440 if i % 2 == 0 else 395)
        pts = [(cx + r1 * math.cos(a - b), cy + r1 * math.sin(a - b)), (cx + r2 * math.cos(a), cy + r2 * math.sin(a)),
               (cx + r1 * math.cos(a + b), cy + r1 * math.sin(a + b))]
        s += '<path d="M%.1f %.1f L%.1f %.1f L%.1f %.1f Z" fill="#ffc93c" stroke="#ffc93c" stroke-width="18" stroke-linejoin="round"/>\n' % (
            *pts[0], *pts[1], *pts[2])
    s += """<circle cx="512" cy="512" r="262" fill="url(#k)"/>
<text x="512" y="584" font-family="Helvetica, Arial, sans-serif" font-weight="800" font-size="212" letter-spacing="-2" fill="#c8102e" text-anchor="middle">SuN</text>
</svg>
"""
    return s


def svg(demo):
    oben, unten = ("#2b7bd0", "#0f3a6e")
    s = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
<defs>
 <linearGradient id="g" x1="0" y1="0" x2="0.35" y2="1"><stop offset="0" stop-color="{oben}"/><stop offset="1" stop-color="{unten}"/></linearGradient>
 <linearGradient id="segel" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#dfeaf7"/></linearGradient>
 <clipPath id="r"><rect width="1024" height="1024"/></clipPath>
</defs>
<g clip-path="url(#r)">
<rect width="1024" height="1024" fill="url(#g)"/>
<circle cx="760" cy="250" r="92" fill="#ffd36b"/>
<!-- Großsegel und Vorsegel -->
<path d="M500 190 L500 680 L245 680 Z" fill="url(#segel)"/>
<path d="M530 250 L770 680 L530 680 Z" fill="#ffffff" opacity="0.82"/>
<rect x="500" y="180" width="30" height="520" rx="8" fill="#ffffff"/>
<!-- Rumpf -->
<path d="M205 705 L825 705 Q800 800 705 800 L325 800 Q235 800 205 705 Z" fill="#ffffff"/>
<!-- Wellen -->
<path d="M0 790 Q85 750 170 790 T340 790 T510 790 T680 790 T850 790 T1020 790 T1190 790 L1190 1024 L0 1024 Z" fill="#5fa3e6" opacity="0.55"/>
<path d="M-60 860 Q25 820 110 860 T280 860 T450 860 T620 860 T790 860 T960 860 T1130 860 L1130 1024 L-60 1024 Z" fill="#9cc8f2" opacity="0.6"/>
'''
    if demo:
        s += '''<rect x="0" y="872" width="1024" height="152" fill="#ffc531"/>
<text x="512" y="985" font-family="Helvetica, Arial, sans-serif" font-weight="800" font-size="112" letter-spacing="18" fill="#4a3000" text-anchor="middle">DEMO</text>
'''
    return s + '</g>\n</svg>\n'
open(sys.argv[1] + '/symbol.svg', 'w').write(sonne())
open(sys.argv[1] + '/symbol-demo.svg', 'w').write(svg(True))
