# Projekt Harz live (App für iPhone, iPad und Mac)

> **Ruht seit 02.01.2027** (Ansage des Nutzers): „Webcams live“ deckt den Ort ab. Hier
> nichts mehr weiterentwickeln, keine neue Fassung, nicht installieren.

> Die übergreifenden Regeln (PR-Rhythmus, iOS-Pflichten, Bau in GitHub
> Actions) stehen in der `CLAUDE.md` im Wurzelverzeichnis und gelten hier
> genauso. Kameraquellen, Takte und Ausschlüsse: `harz-webcams/CLAUDE.md`.

- `HarzLiveiOS/`, ein natives SwiftUI-Target für iOS/iPadOS 18 und **natives
  macOS 15** (kein Catalyst: gebraucht werden Fenster-Vollbild und
  Anmeldeobjekt). Projekt/Schema `HarzLive`, Bundle-Id
  `de.familie.harzlive` — nach dem ersten Signieren nicht mehr ändern.
- **Versionierung:** Patch + Build je +1, Debug und Release. Erste Fassung
  1.0.0 (1), 31.12.2026.
- Im Auswahlmenü von `ios-apps-build.yml` („Run workflow") fehlt `HarzLive`
  noch: Der Zugang auf dem Mac mini darf keine Arbeitsabläufe ändern.
  Automatisch gebaut wird trotzdem (`welche-apps.py`).
- Keine Fremdbibliotheken, keine besonderen Rechte (Mac: Sandkasten + Netz).

## Kameras

- **Einzige Quelle ist `harz-webcams/kameras.js`.** Die App holt die Datei beim
  Start und alle sechs Stunden von GitHub Pages; eine geänderte Kamera braucht
  keine neue App-Fassung. Beigelegt ist eine Kopie für den Start ohne Netz:
  `cp harz-webcams/kameras.js HarzLiveiOS/HarzLive/kameras.js.txt` bei jeder
  neuen Fassung.
- Neue Felder in `kameras.js` müssen freiwillig bleiben, sonst kann die
  ausgelieferte App die Liste nicht mehr lesen (sie behält dann die Kopie).

## Verhalten

- **Wachhalten** (Wunsch des Nutzers): Solange die App offen ist, kein
  Ruhezustand und kein Bildschirmschoner; Schalter in den Einstellungen,
  Vorgabe an. Die Show hält immer wach. `Wachhalter.show` setzt die Bühne
  SELBST, nicht über `onChange`: Bei verdecktem Fenster rechnet SwiftUI nicht
  nach. Prüfen mit `pmset -g assertions`.
- `Buehne` ist die große Ansicht UND die Show. Das nächste Bild lädt vor;
  Kameras ohne Bild (15 s) und Fotos älter als drei Stunden (`Last-Modified`,
  das im Browser wegen CORS nicht lesbar ist) werden in der Show übersprungen.
- **Zoom** (Wunsch des Nutzers, 31.12.2026): zwei Finger bzw. Trackpad,
  Doppeltipp, vergrößert mit einem Finger verschieben. Solange vergrößert ist,
  blättert Wischen nicht und die Show wartet (`halte`).
- Fremde Player (Braunlage) laufen auch in der Übersicht von selbst (Wunsch des
  Nutzers, 31.12.2026) und nehmen nirgends eine Berührung an (`StilleWebView`),
  sonst schlucken sie Wischen und Zoom. In der Show fehlen sie. Festes
  16:9-Feld, sonst verzerrt der Player im Hochformat. `anstoss` startet das
  Video, falls der Player es nicht tut.
- Kameras mit `stoerung` (zurzeit keine) laden in der Übersicht nichts.
- Jede `Quelle` mit `stopp()` beenden, sonst lädt sie weiter.

## Fallen

- **AVPlayer nie im Hauptfaden befragen** (`currentTime()`, `pause()`): Das
  wartet auf eine Sperre in MediaToolbox. Hängt der Tondienst des Macs (am
  31.12.2026 mit „Jump Desktop Audio" als Ausgang geschehen, auch `afplay` und
  Safari standen), steht sonst die ganze App. Deshalb `Laufuhr`.
- Bei gesperrtem Mac ist kein Bild vom Fenster zu bekommen; das Protokoll zeigt
  die Wechsel: `/usr/bin/log show --last 2m --predicate 'subsystem ==
  "de.familie.harzlive"'`.
- Zum Testen ohne Übertragung auf die Macs mit `-target` statt `-scheme` bauen,
  sonst läuft die Post-Action.
- Icon: aus `harz-webcams/icon.svg`; Mac-Fassungen mit runden Ecken und Rand.

## Nicht gemessen (Stand 1.0.0)

Echtes iPhone/iPad, „Beim Anmelden öffnen" nach einem Neustart, Betrieb über
viele Stunden.
