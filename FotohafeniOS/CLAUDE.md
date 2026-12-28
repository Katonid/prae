# Projekt Fotohafen (Fotos vom iPhone auf die DiskStation)

> Die übergreifenden Regeln (PR-Rhythmus, iOS-Pflichten, Bau in GitHub
> Actions) stehen in der `CLAUDE.md` im Wurzelverzeichnis und gelten hier
> genauso.

- **Auftrag** (Ansage des Nutzers, 12/2026): Ersatz für die kostenpflichtige
  „DS Photo“-App. Bilder aus der Mediathek auf die DiskStation, Live Photos
  als Standbild UND kurzes Video, Abgleich auch im Hintergrund.
- **Zwei feste Zusagen** (Ansage des Nutzers, 12/2026):
  1. Was schon auf der DiskStation liegt, wird **nicht noch einmal
     übertragen** — auch wenn eine andere App es dort abgelegt hat.
  2. **Startdatum bzw. Zeitraum** ist einstellbar; alte Bilder gehen nie
     ungefragt hinaus. Vorgabe ist „ab heute“.
- Ordner `FotohafeniOS/`, Projekt/Schema `Fotohafen`, Bundle-Id
  `de.familie.fotohafen` (nach dem ersten Signieren nicht mehr ändern). Der
  Name ist ein Vorschlag, den der Nutzer nicht ausgesucht hat.
- **Versionierung:** Patch + Build je +1 (Debug und Release). Erste Fassung:
  1.0.0 (1). iOS 18, weil der Mac mini mit macOS 15.7 läuft; Mac Catalyst.
- iOS braucht **keine** Rechte-Datei; nur die Mac-Fassung hat eine.

## Prüfen

- `Fotohafen/Kern/` kommt ohne Apple-Bibliotheken aus:
  `Kernpruefung/pruefen.sh` (Linux: `SWIFTC=/pfad/swiftc`).
- `Probe/probe.sh` lässt die App im Simulator gegen `Probe/diskstation.py`
  laufen (selbst ausgestelltes Zertifikat, Sitzung läuft alle 7
  Übertragungen ab, fremde und umbenannte Bilder, Live Photo). Von Hand:
  „Actions“ → „Fotohafen prüfen“. **Nach jeder Änderung an `Dienste/`.**
- Die Nachbildung beantwortet Fragen so, wie Synologys Handbuch es
  beschreibt. Eine echte DiskStation hat sie nicht ersetzt.

## Aufbau

- **Nur die dokumentierte File-Station-Schnittstelle** (DSM 6 und 7), nicht
  das undokumentierte `SYNO.Foto.*`. Synology Photos liest `/home/Photos`
  und `/photo` von selbst ein. QuickConnect ist nicht dokumentiert und fehlt
  mit Absicht; dafür gibt es zwei Adressen (Heimnetz, unterwegs).
- `Bote` ist die Hintergrund-`URLSession`. Sie kann nur fertige Dateien
  schicken, deshalb schreibt `Bestand.vorbereiten` den ganzen Formularrumpf
  in `Ausgang/` — direkt aus der Mediathek, damit ein großes Video nicht
  doppelt Platz braucht. Vorrat: 60 Dateien oder 2 GB.
- Die Sitzung (`_sid`) steht in der Adresse und kann ablaufen, bevor iOS
  sendet. Fehler 106/107/119 → neu anmelden, dieselbe Datei noch einmal.
- **Nach einer abgelehnten Anmeldung nie von selbst weiterprobieren**
  (`zugangGesperrt`): DSM sperrt sonst die Adresse des Geräts.
- **Überschrieben wird nur die eigene, erneut bearbeitete Fassung.** Sonst
  geht jede Übertragung ohne `overwrite`; Fehler 1805 heißt dann „liegt
  schon da“ und führt zu einem neuen Vergleich.
- Standbild und Video tragen immer denselben Namen; bei Namensgleichheit
  weicht das ganze Paar auf „_1“ aus (`Ziel.waehlen`).
- `Einstellungen.laden` legt Gespeichertes über die Vorgaben. Neue Felder
  brauchen einen Vorgabewert, sonst nichts.

## Schon Vorhandenes erkennen (`Kern/Abgleich.swift`)

Vor der ersten Übertragung liest `bestandEinlesen` alle Vergleichsordner samt
Unterordnern in die Merkliste (danach höchstens einmal am Tag, im Hintergrund
seltener). Scheitert das, wird **nichts** gesendet. Als vorhanden gilt:

1. gleiche Größe und (gleicher bzw. enthaltener Name oder gleiche
   Aufnahmezeit),
2. gleicher Name und gleiche Aufnahmezeit bei anderer Größe — von einer
   anderen App umgewandelt (HEIC → JPG) oder verkleinert,
3. nur gleiche Größe: dann entscheidet die Prüfsumme, die die DiskStation
   selbst berechnet (`SYNO.FileStation.MD5`).

Die Zeit darf um ganze Stunden abweichen (Ortszeit als Weltzeit abgelegt).
**Grenze:** umgewandelt UND ohne die Aufnahmezeit als Dateizeit gespeichert
ist nicht zu erkennen. Fehlt zu einem gefundenen Standbild nur das Video,
kommt es in denselben Ordner daneben.

## Hintergrund

- Wann iOS die App weckt, entscheidet iOS. Verlässlich wird es über den
  Kurzbefehl „Fotos sichern“ (Automation: Ladegerät, WLAN); Anleitung in der
  App unter Einstellungen → „Zuverlässig im Hintergrund“.
- „Jetzt sichern“ läuft ab iOS 26 als `BGContinuedProcessingTask` weiter.
- **`PHBackgroundResourceUploadExtension` (iOS 26.1) bewusst nicht benutzt:**
  In iOS 27 schon wieder abgelöst, läuft nicht im Simulator, und in Apples
  Forum stehen Meldungen, dass sie mit eingeschalteten iCloud-Fotos nie
  startet (Stand 12/2026).
- **Nicht gemessen:** eine echte DiskStation, das Wecken durch iOS auf einem
  echten Gerät, Zwei-Faktor-Anmeldung, Originale aus iCloud.
