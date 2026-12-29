# Projekt „Weißt du noch?" (DiskStation, Python + statische Webseite)

> Die übergreifenden Regeln (Sprache, PR-Rhythmus) stehen in der `CLAUDE.md`
> im Wurzelverzeichnis und gelten hier genauso.

- Auftrag (12/2026): Ein Empfänger sieht täglich die Fotos und Videos, die am
  selben Tag vor einigen Jahren entstanden sind, aus einem Album des Nutzers.
  Gewünscht: Daten auf der DiskStation, Zugang über Tailscale, Quelle ein
  geteiltes iCloud-Album, an leeren Tagen die nächstgelegenen Tage, Gerät
  iPhone/iPad.
- `abholen.py` läuft nachts im Aufgabenplaner als root und schreibt die fertige
  Seite nach `/volume1/web/erinnerungen-<zufällig>/`. Einrichtung: `ANLEITUNG.md`.
- **Keine Namen, Album-Links oder Adressen ins Repo.** Name und Link stehen
  nur in der Aufgabe auf der DiskStation.

## Festlegungen

- **Python statt PHP:** Dem Web-Benutzer ließ sich auf der DiskStation kein
  Schreibrecht geben und der OPcache hielt alte Fassungen fest (Lehren
  Vereinsverwaltung 1.1.1/1.3.1). Nur Standardbibliothek, ab Python 3.8 (DSM 7).
- **iCloud nur mit alten Alben:** Die „Öffentliche Website" gibt es bei Alben,
  die ab iOS 27 angelegt oder aktualisiert wurden, nicht mehr. Deshalb die zweite
  Quelle, der Ordner `fotos`. Die Schnittstelle (`sharedstreams`) ist von Apple
  nicht dokumentiert. Fällt sie aus, bleiben alle geholten Bilder stehen.
- **Lehre 1.0.1:** Die Album-Kennung ist NICHT nur Buchstaben und Ziffern;
  gelesen wird wie auf Apples Seite bis zum Strichpunkt. Fehlermeldungen nennen
  Länge, die letzten drei Zeichen und die gefragten Server, nie die ganze
  Kennung (der Nutzer schickt Bildschirmfotos).
- Nie mit Alben fremder Leute testen, auch nicht mit öffentlich verlinkten.
- Schutz: Tailscale + zufälliger Ordnername (`zustand.json`, bleibt für immer
  gleich, sonst ändert sich der Link) + zufällige Dateinamen.
- Dateien ohne Aufnahmedatum werden gemeldet und ausgelassen. Nie das
  Dateidatum oder Exif `DateTime` (Bearbeitung) nehmen: falscher Jahrestag.
- HEIC bleibt HEIC (Safari kann es). Käme ein Android-Gerät dazu, müsste
  umgewandelt werden.
- Welcher Tag „heute" ist, entscheidet das Gerät (`seite/tage.js`), nicht der
  Server.

## Neue Fassung

`FASSUNG` in `abholen.py` heben (Patch +1), `python3 -m unittest discover -s tests`,
`./bauen.sh`, ZIP mit einchecken und dem Nutzer mit `SendUserFile` geben.

App-Symbol: Objektiv als Uhr in Violett, vom Nutzer aus drei Entwürfen gewählt
(12/2026). **Kein Orange** ("nicht meine Farbe"), keine schlichten Flachsymbole.
Vorlage `quelle/symbol.svg`, mit `qlmanage -t -s 1024` rechnen (`sips` kann keine
SVG-Filter), dann mit `sips -z 180 180` nach `seite/objektiv-180.png`. iOS übernimmt ein neues Symbol erst, wenn die Seite neu zum
Home-Bildschirm hinzugefügt wird.
**Neues Symbol = neuer Dateiname**: iOS und Safari halten das alte sonst fest
(1.0.3: richtiges Bild im Paket, der Nutzer sah weiter das alte).

## Widget (seit 1.1.0)

Läuft in der App Scriptable. `seite/widget.html` setzt aus Adresse, `tage.js` und
`widget.js` ein kopierfertiges Skript zusammen; der Nutzer sucht keine Dateien.
`widget.js` darf nur Bilder bis 2600 Pixel laden (Speichergrenze von iOS), Originale
aus dem Ordner `fotos` zeigt es deshalb nicht. Test: `tests/widget-test.sh` (jsc).
Die Startseite vergleicht ihre Fassung mit `daten.json` und lädt sich bei
Abweichung einmal selbst neu.

## Gestaltung (seit 1.2.0)

Wunsch des Nutzers (12/2026): „Das Grün ist zu bieder, alles sehr nüchtern. Mehr
Wow-Effekt!" Farbwelt der Objektivuhr (Nachtviolett, Glasblau, Rosa); nie zurück zu
Petrol oder Orange. Festlegungen:
- Auftakt: Das erste Foto öffnet sich wie eine Blende, die Jahreszahl zählt zurück.
  Lädt das Bild nicht, erscheint der Text nach 5 Sekunden trotzdem.
- `.licht`: Hintergrund aus dem Bild, 32 x 32 Punkte weichgezeichnet (schnell genug
  für ältere iPhones; nie das große Bild selbst weichzeichnen).
- Jahreszahlen weiterer Jahre sind mit dem Foto gefüllt, mit hellem Schleier.
- Rückblick: Fotos 5 s, Videos bis zum Ende, jede Berührung hält an.
- „Bewegung reduzieren" schaltet alles ab. Text muss auf rein weißen Fotos lesbar
  bleiben und bei Hochformat über der unteren Leiste enden.

## Hintergrundbild (seit 1.3.0)

`hintergrund.jpg` = Foto des Tages, vom nächtlichen Lauf geschrieben; Apples
Kurzbefehle-App setzt es per Automation als Sperrbildschirm (`seite/hintergrund.html`).
**Einzige Stelle, an der der Server „heute" bestimmt**: Die Aufgabe muss nach
Mitternacht laufen. `tagesabstand()` ist die Rechnung aus `tage.js` noch einmal, bei
Änderungen beide anpassen. Nur JPEG, Hochformat zuerst. Ohne passendes Foto wird die
Datei gelöscht, damit nichts Entferntes sichtbar bleibt.

## Geschichten (seit 1.4.0)

Mehrwert gegenüber Apples Rückblicken: Der Absender erzählt. Texte kommen aus den
Bildunterschriften des Albums und stehen auf der Startseite in Handschrift.
Sprachnachrichten: Ordner `stimmen`, Zuordnung nur über das Datum im Dateinamen, je Tag,
nicht je Foto. `--von` nie vorbelegen oder raten, wer zu wem gehört. Eine Stimme läuft
beim Blättern weiter und hält an, sobald ein Video startet. Vorgeschlagen, aber
nicht beauftragt: Antworten des Empfängers, Briefe für später, Damals/Heute.

## Live-Fotos (seit 1.5.0)

Ordner `fotos`: Bild + gleichnamige `.mov` = ein Eintrag mit `film`. Der Film liegt
unsichtbar über dem Bild und blendet sich beim Abspielen ein; Startseite stumm und
einmal, große Ansicht per Tipp mit Ton. Beim iCloud-Album meldet der Lauf nur, ob es
Hinweise auf Live-Filme gibt (nicht dokumentiert). Bildunterschriften werden bei jedem
Lauf neu gelesen, auch für schon geladene Fotos.

## Mehrere Personen (seit 1.6.0)

`--person <wort>` = eigener Unterordner mit `zustand.json`, `Link.txt`, `fotos`,
`stimmen` und eigenem geheimen Web-Ordner, je Person eine eigene Aufgabe. Ohne den
Zusatz bleibt alles im Programmordner: Die erste Person darf nie umziehen, sonst ändert
sich ihr Link. Namen der Personen stehen auch hier nicht im Repo.
