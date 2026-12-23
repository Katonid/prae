# Projekt Wegzeit (GPX-Dateien ansehen und zeitlich abfahren)

> Die übergreifenden Regeln (PR-Rhythmus, iOS-Pflichten, Bau in GitHub
> Actions) stehen in der `CLAUDE.md` im Wurzelverzeichnis und gelten hier
> genauso.

- **Auftrag** (Ansage des Nutzers, 12/2026): „eine kleine, schmale iOS-App,
  in die ich GPX-Daten einlesen kann" — Karte mit wählbaren Ansichten und
  ein Schieberegler, der den Punkt nach der zeitlichen Abfolge über den
  Track führt. **Klein bleiben**: nichts anbauen, was nicht verlangt ist.
- Ordner `WegzeitiOS/`, Projekt/Schema `Wegzeit`, Bundle-Id
  `de.familie.wegzeit` (nach dem ersten Signieren nicht mehr ändern). Der
  Name ist ein Vorschlag, den der Nutzer nicht ausgesucht hat; ändern über
  `INFOPLIST_KEY_CFBundleDisplayName` und den Titel in `HauptView`.
- **Versionierung:** Patch + Build je +1 bei jeder neuen Fassung (Debug und
  Release). Erste Fassung: 1.0.0 (1); iCloud: 1.0.1 (2).
- **iOS 18**, nicht 26: Der Mac mini läuft mit macOS 15.7, und Catalyst mit
  iOS 18 startet dort. Keine Schnittstellen ab iOS 26 ohne `#available`.
- Mac Catalyst mit eigener Rechte-Datei (`Config/Wegzeit-Mac.entitlements`;
  iOS: `Config/Wegzeit.entitlements`). Post-Action für den Mac mini ist eingetragen.
- **iCloud seit 1.0.1 (2)** (Ansage des Nutzers, 12/2026: ein importierter
  Track soll sich „auch auf all meine anderen Geräte über die iCloud
  verteilen"). Siehe „iCloud".

## Aufbau

- `Wegzeit/Kern/` (GPX lesen, Reglerachse) kommt ohne MapKit und SwiftUI aus
  und wird mit `Kernpruefung/pruefen.sh` geprüft, auch unter Linux
  (`SWIFTC=/pfad/swiftc`). Nach jeder Änderung am Kern laufen lassen.
- `Verlauf.achse` = Reglerstellung je Punkt: Sekunden seit dem Start, ohne
  Uhrzeiten in der Datei Meter. Zwischen zwei Abschnitten (`trkseg`) bleibt
  der Punkt stehen — wo nicht aufgezeichnet wurde, wird kein Weg behauptet.
- „Pausen überspringen" nimmt Lücken ab 10 Minuten aus der Achse; der
  Schalter erscheint nur, wenn es solche Lücken gibt.
- Mehrere Tracks: „Alle Tracks" nur, wenn sie sich zeitlich nicht
  überlappen (sonst spränge der Punkt zwischen zwei Geräten hin und her).
- **Uhrzeiten in der Zeitzone des STARTorts** (`CLGeocoder`, ohne Netz die
  des Geräts); weicht sie vom Gerät ab, steht sie neben dem Datum. Ein
  Wechsel der Zone unterwegs wird nicht berücksichtigt.
- Karte ist eine `MKMapView`, weil SwiftUIs `Map` keine freien Kacheln
  zeigt. Bauweise der Kacheln aus dem Routenplaner; der Lizenzhinweis auf
  der Karte ist Pflicht.
- Abgeschnittene Dateien werden bis zur Bruchstelle gezeigt. Der Parser
  meldet das Abbrechen nicht überall als Fehler — deshalb zählen auch die
  offenen Marken (`pfad`).
- **Satellit und Hybrid bleiben auf `elevationStyle: .flat`.** Mit
  `.realistic` zeichnet MapKit die Tracklinie dort um ein Mehrfaches zu dick
  (im Simulator bei gleichem Track verglichen; Zeichenart und Ebene der
  Linie waren ohne Einfluss). Preis: kein plastisches Gelände beim Kippen.

## iCloud (1.0.1)

- Bauweise wie „Kopie & Ablage": Dateien in iCloud Drive (`CloudDocuments`),
  Behälter `iCloud.de.familie.wegzeit`, sichtbarer Ordner „Wegzeit". Kein
  CloudKit, kein Schlüssel-Wert-Speicher — nur Rechte, die die App-Id trägt.
  Abgeglichen werden nur die GPX-Dateien, nicht Kartenansicht und Regler.
- Einmalig in Xcode: Ziel → Signing & Capabilities → iCloud → „iCloud
  Documents", Container anhaken bzw. anlegen. Der Bau in GitHub Actions
  sagt darüber nichts.
- `Ablage` zeigt erst den Ordner auf dem Gerät und schaltet um, sobald der
  Behälter gefunden ist. **Erst umschalten, dann umziehen** — sonst bliebe
  liegen, was währenddessen eingelesen wird. Ohne iCloud bleibt alles auf dem
  Gerät; der Grund steht unter der Dateiliste, und bei jeder Rückkehr in die
  App wird neu gesucht.
- Namen vergibt `Kern/Ablageplatz.swift`: gleicher Name und gleicher Inhalt
  = dieselbe Datei, sonst „Name 2". Wurde dieselbe Datei auf zwei Geräten
  eingelesen, bevor die Wolke dem zweiten bekannt war, kann sie doppelt
  erscheinen (iCloud benennt dann selbst um).
- **Nicht gemessen:** der Abgleich zwischen echten Geräten. Der Simulator hat
  kein iCloud und prüft nur den Weg ohne.
