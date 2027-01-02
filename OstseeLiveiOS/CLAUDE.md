# Projekt Ostsee live (App für iPhone, iPad und Mac)

> **Ruht seit 02.01.2027** (Ansage des Nutzers): „Webcams live“ deckt den Ort ab. Hier
> nichts mehr weiterentwickeln, keine neue Fassung, nicht installieren.

> Die übergreifenden Regeln stehen in der `CLAUDE.md` im Wurzelverzeichnis.
> Kameraquellen, Takte und Ausschlüsse: `ostsee-webcams/CLAUDE.md`.

- Webcams aus Ostholstein und von Fehmarn, dazu zwei aus Plön (Wunsch des
  Nutzers). Name „Ostsee live" ist seine Entscheidung (01.01.2027), obwohl
  ein Anbieter ostseelive.tv heißt.
- Projekt/Schema `OstseeLive`, Bundle-Id `de.familie.ostseelive` — nach dem
  ersten Signieren nicht mehr ändern. Natives macOS, kein Catalyst.
- **Versionierung:** Patch + Build je +1, Debug und Release.
- **Der Programmcode liegt in `OrteLiveKern/`** und gehört auch zu Berlin
  live. Hier stehen nur `Orte.swift` (`Ort.alle = [.ostsee]`), Icon und die Kopie
  der Kameraliste; Farben und Hintergrund in `OrteLiveKern/Orte/Ostsee.swift`.
  Wer am Kern ändert, baut alle seine Apps.
- Derselbe Ort steckt auch in **Webcams live** (`WebcamsLiveiOS/`).
- Bei jeder neuen Fassung: `python3 scripts/webcam-listen.py`
- Gestaltung: Meerblau, Akzent Bernstein, kein Grün. Hintergrund mit
  Fehmarnsundbrücke, Leuchtturm und Wellen.
- Icon aus `ostsee-webcams/icon.svg` (ohne runde Ecken, sonst werden sie
  weiß); Mac-Fassungen mit runden Ecken und Rand.
- Im Auswahlmenü von `ios-apps-build.yml` fehlt `OstseeLive`: Der Zugang auf
  dem Mac darf keine Arbeitsabläufe ändern. Gebaut wird trotzdem.
