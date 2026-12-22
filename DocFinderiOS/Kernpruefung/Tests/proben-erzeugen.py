#!/usr/bin/env python3
"""Erzeugt die Testdokumente (alles erfunden, nichts Privates).

Braucht python-docx, openpyxl, python-pptx, reportlab, Pillow, pypdf und
LibreOffice (für DOC/XLS/PPT/ODT/ODS/ODP/RTF — echte Dateien aus einem echten
Programm, nicht von Hand nachgebaut). Die Ergebnisse liegen im Repo; neu
ausführen muss man das nur, wenn sich Proben ändern."""
import datetime, io, os, subprocess, sys, tempfile
import docx, openpyxl, pptx
from PIL import Image, ImageDraw, ImageFont
from reportlab.pdfgen import canvas
from reportlab.lib.utils import ImageReader
from pypdf import PdfReader, PdfWriter

Z = os.path.join(os.path.dirname(os.path.abspath(__file__)), "KernTests", "Proben")
os.makedirs(Z, exist_ok=True)
ziel = lambda n: os.path.join(Z, n)

d = docx.Document()
d.add_heading("Mietvertrag Ahornweg", 1)
d.add_paragraph("Die Kaltmiete für die Wohnung in der Großen Bleiche beträgt 842,50 Euro. Müller übernimmt die Schlüssel.")
t = d.add_table(rows=1, cols=2); t.cell(0, 0).text = "Zählerstand"; t.cell(0, 1).text = "Quittenbaum"
d.sections[0].header.paragraphs[0].text = "Kopfzeilenwort Hausverwaltung"
d.save(ziel("vertrag.docx"))

w = openpyxl.Workbook(); b = w.active; b.title = "Umsatz 2024"
b.append(["Artikel", "Betrag", "Datum"]); b.append(["Zimtsterne", 1234.5, datetime.date(2024, 3, 12)])
b["C2"].number_format = "DD.MM.YYYY"
b2 = w.create_sheet("Lager"); b2.append(["Kaffeemühle", 7])
for i in range(1200): b2.append([f"Regalplatz Nummer {i} mit Übergröße äöü – €", i])
w.save(ziel("tabelle.xlsx"))

p = pptx.Presentation()
for titel, text in [("Fotosynthese", "Blattgrün wandelt Licht"), ("Zellatmung", "Mitochondrien liefern Energie")]:
    f = p.slides.add_slide(p.slide_layouts[1]); f.shapes.title.text = titel; f.placeholders[1].text = text
p.slides[1].notes_slide.notes_text_frame.text = "Notizwort Kreislauf erklären"
p.save(ziel("folien.pptx"))

def wandeln(quelle, *formate):
    for f in formate:
        subprocess.run(["soffice", "--headless", f"-env:UserInstallation=file://{tempfile.gettempdir()}/lo-proben",
                        "--convert-to", f, "--outdir", Z, ziel(quelle)], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
wandeln("vertrag.docx", "doc", "odt", "rtf")
wandeln("tabelle.xlsx", "xls", "ods")
wandeln("folien.pptx", "ppt", "odp")

schrift = lambda g: ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf", g)
def blatt(zeilen):
    bild = Image.new("L", (1240, 1754), 250); z = ImageDraw.Draw(bild)
    for i, s in enumerate(zeilen): z.text((130, 180 + i * 70), s, fill=25, font=schrift(38))
    return bild
scan = blatt(["Stadtwerke Beispielstadt", "Bescheid über Abfallgebühren", "Kassenzeichen 4711-0815", "", "Sehr geehrte Damen und Herren,",
              "die Gebühr für die Papiertonne beträgt", "ab Januar 38,20 Euro im Quartal."])
scan.save(ziel("bescheid.png"), optimize=True)
puffer = io.BytesIO(); scan.convert("RGB").save(puffer, "JPEG", quality=60); puffer.seek(0)
c = canvas.Canvas(ziel("gemischt.pdf"), pagesize=(595, 842), invariant=1)
c.setFont("Times-Roman", 14)
for i, s in enumerate(["Diese Seite hat eingebetteten Text zur Kranken-", "versicherung und zum Beitragsbescheid.",
                       "Das Aktenzeichen lautet Rosenkohl 77."]): c.drawString(70, 760 - i * 20, s)
c.showPage(); c.drawImage(ImageReader(puffer), 0, 0, 595, 842); c.showPage()
c.setFont("Times-Roman", 14); c.drawString(70, 760, "Dritte Seite mit dem Stichwort Leuchtturm und noch etwas Text dazu."); c.showPage()
c.save()
s = PdfWriter(clone_from=PdfReader(ziel("gemischt.pdf"))); s.encrypt("geheim", algorithm="RC4-128"); s.write(ziel("gesperrt.pdf"))
print("\n".join(f"{os.path.getsize(ziel(n)):>8} {n}" for n in sorted(os.listdir(Z))))
