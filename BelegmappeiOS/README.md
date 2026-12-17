# Belegmappe (auf dem Homescreen „Arztrechnungen")

Arztrechnungen für Privatpatienten mit Beihilfe: scannen, erkennen,
bezahlen, einreichen, erstatten. Native iOS-App für iPhone und iPad
(iOS 26, SwiftUI).

## Was sie kann

- **Scannen wie Scanner Pro:** Apples Dokumentscanner findet die
  Blattränder, löst selbst aus, zieht die Seite gerade und nimmt beliebig
  viele Seiten auf. Danach Farbe, Graustufen oder Schwarzweiß. Fotos aus
  der Mediathek werden ebenfalls entzerrt; PDFs aus E-Mails gehen über
  „Dateien".
- **Texterkennung auf dem Gerät:** Arzt bzw. Praxis, Abrechnungsstelle,
  Leistung, Behandlungszeitraum, Rechnungsdatum und -nummer, Betrag,
  Zahlungsziel, IBAN (mit Prüfsumme), BIC und der Patient, der die Person
  automatisch zuordnet. Mit Apple Intelligence als zweite Meinung. Erkannte
  Felder tragen einen Funken und werden vor dem Sichern gezeigt.
- **Personen** mit eigenem Beihilfesatz (50, 70, 80 % oder frei). Beim
  Start wird gefragt, für wen.
- **Übersicht** mit „Zu zahlen", „Fällig" und „Erstattung offen";
  sortierbar nach Dringlichkeit, Rechnungsdatum, Name, Betrag; Suche.
- **Stationen** einer Rechnung: bezahlt, bei Kasse und Beihilfe eingereicht,
  von beiden erstattet. Jedes Häkchen wird durch Gedrückthalten gesetzt und
  nur über eine Rückfrage zurückgenommen.
- **Erstattungsvergleich** gegen den erwarteten Anteil, mit Abweichung in
  Euro und Eigenanteil.
- **Archiv:** Vollständig Erledigtes wandert von selbst dorthin; mit
  Jahresbilanz.
- **Erinnerung** vor dem Zahlungsziel (Vorlauf und Uhrzeit einstellbar).
- **Überweisen:** GiroCode für die Banking-App, jedes Feld zum Kopieren.
- **Drucken und Teilen** als PDF mit sprechendem Dateinamen.
- **Als Tabelle exportieren** (Excel-Datei, öffnet auch in Numbers): alle
  Rechnungen oder eine Auswahl – offen oder Archiv, je Person, je Jahr.
  Blatt „Rechnungen" mit Stand, Erstattungen und Summen, Blatt „Übersicht"
  nach Jahr und Person.
- **Face ID** beim Öffnen; Sichtschutz im App-Umschalter.
- **iCloud:** Abgleich zwischen den Geräten und ein Ordner „Arztrechnungen" in
  iCloud Drive mit allen Rechnungen als PDF, je Person und Jahr.

## Einrichten

1. `BelegmappeiOS/Belegmappe.xcodeproj` in Xcode öffnen.
2. Ziel „Belegmappe" → Signing & Capabilities → iCloud: „iCloud Documents"
   an und den Container `iCloud.de.familie.belegmappe` anhaken (bzw. mit
   „+" genau so anlegen).
3. Auf ein Gerät bringen. Der Scanner braucht eine echte Kamera.

## Prüfen

```sh
sh BelegmappeiOS/Tests/pruefen.sh        # Leserregeln, ohne iPhone
sh BelegmappeiOS/Tests/tabelle-pruefen.sh   # Excel-Export, ohne iPhone
python3 BelegmappeiOS/scripts/make-icon.py   # App-Symbol neu zeichnen
```
