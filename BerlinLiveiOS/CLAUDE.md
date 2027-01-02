# Projekt Berlin live (App für iPhone, iPad und Mac)

> **Ruht seit 02.01.2027** (Ansage des Nutzers): „Webcams live“ deckt den Ort ab. Hier
> nichts mehr weiterentwickeln, keine neue Fassung, nicht installieren.

> Übergreifende Regeln: `CLAUDE.md` im Wurzelverzeichnis. Quelltext und Fallen:
> `OrteLiveKern/CLAUDE.md`. Kameras: `berlin-webcams/CLAUDE.md`.

- Hier liegt nur das Berliner: `Orte.swift` (`Ort.alle = [.berlin]`), Icon,
  beigelegte Kameraliste, Xcode-Projekt. Ein natives SwiftUI-Target für iOS 18
  und macOS 15 (kein Catalyst). Projekt/Schema `BerlinLive`, Bundle-Id
  `de.familie.berlinlive` — nach dem ersten Signieren nicht mehr ändern.
- **Versionierung:** Patch + Build je +1, Debug und Release; auch dann, wenn sich
  nur `OrteLiveKern/` geändert hat. Erste Fassung 1.0.0 (1), 01.01.2027.
- Bei jeder neuen Fassung: `python3 scripts/webcam-listen.py`
  (legt `berlin.js.txt` bei). Farben und Skyline: `OrteLiveKern/Orte/Berlin.swift`.
- Derselbe Ort steckt auch in **Webcams live** (`WebcamsLiveiOS/`).
- Gestaltung: Nachtblau bis Violett, Akzent Bernstein `#ffc14d`, kein Grün.
  Icon: Fernsehturm als Objektiv, Vorlage `berlin-webcams/icon.svg`.
- Im Auswahlmenü von `ios-apps-build.yml` fehlt `BerlinLive`: Der Zugang auf dem
  Mac mini darf keine Arbeitsabläufe ändern. Automatisch gebaut wird trotzdem.

## Nicht gemessen (Stand 1.0.0)

iPhone-Simulator und echte Geräte (Zugriff war nicht freigegeben, das iPhone-Layout
ist nur über ein schmales Mac-Fenster gesehen), Kameras bei Nacht, Werbung bei
YouTube über längere Zeit, Betrieb über viele Stunden.
