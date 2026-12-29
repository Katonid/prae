# Weißt du noch? – Einrichtung

Die DiskStation holt jede Nacht die Fotos ab und schreibt daraus eine kleine
Webseite. Geöffnet wird sie über Tailscale, sie steht also nicht offen im Internet.
Voraussetzung: DSM 7, Web Station und das Paket Tailscale (angemeldet).

## 1. Programm auf die DiskStation legen

1. **Systemsteuerung → Freigegebener Ordner → Erstellen**, Name: `erinnerungen`.
2. In der **File Station** `weisst-du-noch.zip` in diesen Ordner hochladen.
3. Rechtsklick auf die Datei → **Extrahieren → Hier extrahieren**.
   Danach gibt es `erinnerungen/weisst-du-noch/abholen.py`.

## 2. Woher die Fotos kommen

**Weg A: geteiltes iCloud-Album.** Geht nur mit einem geteilten Album, das *vor*
iOS 27 / macOS 27 angelegt und seitdem nicht „aktualisiert" wurde. In der
Fotos-App das Album öffnen, die Einstellungen des geteilten Albums aufrufen und
**Öffentliche Website** einschalten. Der Link beginnt mit
`https://www.icloud.com/sharedalbum/#`. Neue Bilder kommen von selbst nach.
Wer diesen Link kennt, kann das Album ansehen – also nicht weitergeben.

Fehlt der Schalter „Öffentliche Website", ist es ein neues Album. Dann Weg B.

**Weg B: Ordner `fotos`.** Album in der Fotos-App am Mac öffnen, alles markieren,
**Ablage → Exportieren → Unbearbeitetes Original exportieren** und die Dateien in
`erinnerungen/weisst-du-noch/fotos` legen. Das ist die volle Qualität. Neue Bilder
legt man einfach dazu. Live-Fotos bestehen aus zwei Dateien gleichen Namens (Bild und
`.mov`); beide im selben Ordner lassen, dann bewegt sich das Foto. Beide Wege gehen auch zusammen.

## 3. Nächtliche Aufgabe anlegen

**Systemsteuerung → Aufgabenplaner → Erstellen → Geplante Aufgabe →
Benutzerdefiniertes Skript**

- Allgemein: Name `Erinnerungen`, Benutzer **root**
- Zeitplan: täglich, 03:20 Uhr
- Aufgabeneinstellungen, benutzerdefiniertes Skript – Weg B:

      python3 /volume1/erinnerungen/weisst-du-noch/abholen.py --name "Vorname"

  Weg A, alles in einer Zeile:

      python3 /volume1/erinnerungen/weisst-du-noch/abholen.py --name "Vorname" --album "https://www.icloud.com/sharedalbum/#…"

Die Aufgabe markieren und **Ausführen** drücken. Danach steht in
`erinnerungen/weisst-du-noch/Link.txt` der fertige Link. Beim ersten Mal kann es
dauern. Was passiert ist, zeigt **Aktion → Ergebnis anzeigen** (vorher unter
**Einstellungen** einen Ordner für die Ausgabe wählen).

## 4. Zugang über Tailscale

1. <https://console.tailscale.com/admin/machines> öffnen, bei der DiskStation auf
   **⋯ → Share → Copy invite link**. Den Link verschicken.
2. **Wichtig:** Ohne eigene Regeln erreicht der Eingeladene *alle* Dienste der
   DiskStation, auch die DSM-Anmeldung. Unter **Access controls** deshalb die
   Standardregel `{"src": ["*"], "dst": ["*"], "ip": ["*"]}` ersetzen durch:

       {"src": ["autogroup:member"], "dst": ["*"], "ip": ["*"]},
       {"src": ["autogroup:shared"], "dst": ["*"], "ip": ["tcp:80"]},

   Sieht der Abschnitt dort anders aus, nichts ändern und erst nachfragen.

## 5. Auf dem iPhone des Empfängers

1. **Tailscale** aus dem App Store laden und mit eigenem Konto anmelden.
2. Den Einladungslink öffnen und annehmen; Tailscale einschalten.
3. Den Link aus `Link.txt` in **Safari** öffnen, dann
   **Teilen → Zum Home-Bildschirm**.

Tailscale muss beim Ansehen eingeschaltet sein. Öffnet sich die Seite nicht, in der
Tailscale-App nachsehen, welche Adresse die DiskStation dort hat; sie kann in
seltenen Fällen von der in `Link.txt` abweichen.

## 6. Widget (wenn gewünscht)

In `Link.txt` steht auch die Adresse der Widget-Seite. Auf dem iPhone in Safari
öffnen und den Schritten folgen; gebraucht wird die kostenlose App Scriptable.
Das Widget zeigt nur Fotos aus dem iCloud-Album (Originale aus dem Ordner `fotos`
sind für Widgets zu groß) und holt neue Bilder nur bei eingeschaltetem Tailscale.

## 7. Hintergrundbild für den Sperrbildschirm (wenn gewünscht)

Die Aufgabe legt jede Nacht das Foto des Tages als `hintergrund.jpg` ab. In
`Link.txt` steht die Adresse der Einrichtungsseite (`hintergrund.html`). Auf dem
iPhone in Safari öffnen und die Schritte dort befolgen. Genommen werden nur Fotos im
JPEG-Format, Hochformat zuerst. Die Aufgabe muss nach Mitternacht laufen.

## 8. Geschichten erzählen

**Geschrieben:** Im geteilten Album beim Hinzufügen eines Fotos einen Text eingeben. Er
steht am nächsten Morgen wie handgeschrieben beim Foto.

**Gesprochen:** In der App Sprachmemos aufnehmen und die Aufnahme nach dem Tag des
Fotos benennen, dahinter gern ein Titel: `2019-12-29 Am Strand` oder
`29.12.2019 Am Strand`. Dann über **Teilen** in den Ordner
`erinnerungen/weisst-du-noch/stimmen` auf der DiskStation legen. Der Tag steht in der
Fotos-App, wenn man das Foto nach oben schiebt. Eine Aufnahme gehört zu allen Fotos
ihres Tages; ohne Foto von diesem Tag ist sie nicht zu hören (steht im Ergebnis der
Aufgabe). Zum Löschen die Datei aus dem Ordner nehmen.

Mit dem Zusatz `--von "Papa"` in der Aufgabe steht dort „Papa erzählt“, ohne ihn
„Die Geschichte dazu“.

## 9. Eine weitere Person

Jede Person bekommt eine eigene Seite mit eigenem geheimen Link; das Programm gibt es
nur einmal. Im Aufgabenplaner eine **zweite** Aufgabe anlegen (Benutzer **root**,
täglich 03:40 Uhr) und die erste unverändert lassen. Skript, alles in einer Zeile:

    python3 /volume1/erinnerungen/weisst-du-noch/abholen.py --person zweite --name "Vorname" --album "https://www.icloud.com/sharedalbum/#…"

`zweite` ist der Name des Unterordners: ein Wort, danach nicht mehr ändern (sonst gibt
es einen neuen Link). Beim ersten Ausführen entsteht `weisst-du-noch/zweite` mit
`Link.txt` und eigenen Ordnern `fotos` und `stimmen`. Dann Abschnitt 4 (Einladung) und
5 für diese Person.

## Neue Fassung einspielen

Neues ZIP an dieselbe Stelle hochladen, extrahieren und Überschreiben wählen, dann
die Aufgabe einmal ausführen. `zustand.json` nie löschen: Darin steht der geheime
Ordnername, sonst ändert sich der Link.
