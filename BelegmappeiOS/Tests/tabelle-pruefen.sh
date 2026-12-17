#!/bin/sh
# Baut die Beispiel-Arbeitsmappe aus Tests/TabelleTest.swift und prüft sie:
# Zip lesbar, jedes XML wohlgeformt, openpyxl (falls da) liest Blätter,
# Formeln und Formate. Mit LibreOffice (falls da) zusätzlich als PDF
# gerendert, zum Ansehen: $arbeit/test.pdf
set -e
hier="$(cd "$(dirname "$0")" && pwd)"
arbeit="$(mktemp -d)"
cp "$hier/TabelleTest.swift" "$arbeit/main.swift"
"${SWIFTC:-swiftc}" -O -o "$arbeit/tabelletest" \
  "$hier/../Belegmappe/Model/Grundtypen.swift" \
  "$hier/../Belegmappe/Model/Rechnung.swift" \
  "$hier/../Belegmappe/Dienste/Tabellenexport.swift" \
  "$arbeit/main.swift"
"$arbeit/tabelletest" "$arbeit/test.xlsx"
python3 -I - "$arbeit/test.xlsx" <<'PY'
import sys, zipfile, xml.dom.minidom
pfad = sys.argv[1]
for f in (pfad, pfad + ".leer.xlsx"):
    z = zipfile.ZipFile(f)
    assert z.testzip() is None, f
    for n in z.namelist():
        xml.dom.minidom.parseString(z.read(n))
try:
    import openpyxl
except ImportError:
    print("openpyxl fehlt — nur Zip und XML geprüft"); sys.exit(0)
wb = openpyxl.load_workbook(pfad)
assert wb.sheetnames == ["Rechnungen", "Übersicht"], wb.sheetnames
ws = wb["Rechnungen"]
assert ws["A4"].value == "Person" and ws["G4"].value == "Betrag"
assert ws["G10"].value == "=SUM(G5:G9)", ws["G10"].value
assert abs(sum(ws.cell(r, 7).value for r in range(5, 10)) - 687.65) < 0.001
assert ws["B5"].number_format == "dd.mm.yyyy"
assert ws.freeze_panes == "B5" and ws.auto_filter.ref == "A4:U9"
assert ws["J8"].value == "Überfällig" and ws["J6"].value == "Erledigt"
assert ws["H6"].font.i, "angenommenes Zahlungsziel kursiv"
assert ws["T6"].value.startswith("Beihilfe hat 2,56")
assert ws["U4"].value == "Versicherung" and ws["U5"].value == "Krankheit", ws["U5"].value
print("Tabelle geprüft: alles in Ordnung")
PY
if command -v soffice >/dev/null 2>&1; then
  (cd "$arbeit" && timeout 120 soffice --headless --convert-to pdf test.xlsx >/dev/null 2>&1 && echo "Ansicht: $arbeit/test.pdf") || true
fi
