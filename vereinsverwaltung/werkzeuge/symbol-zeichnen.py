# Zeichnet das App-Symbol (Segelboot auf dem Wasser) als SVG: symbol.svg und symbol-demo.svg
# (mit gelbem DEMO-Band). Danach: node werkzeuge/symbol-rendern.js <ordner> 32,180,192
# und die PNGs nach symbol/ kopieren. Aufruf: python3 werkzeuge/symbol-zeichnen.py <ordner>
import sys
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
open(sys.argv[1] + '/symbol.svg', 'w').write(svg(False))
open(sys.argv[1] + '/symbol-demo.svg', 'w').write(svg(True))
