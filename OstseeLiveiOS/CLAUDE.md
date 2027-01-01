# Projekt Ostsee live (App für iPhone, iPad und Mac)

> Die übergreifenden Regeln stehen in der `CLAUDE.md` im Wurzelverzeichnis.
> Kameraquellen, Takte und Ausschlüsse: `ostsee-webcams/CLAUDE.md`.

- Webcams aus Ostholstein und von Fehmarn, dazu zwei aus Plön (Wunsch des
  Nutzers). Name „Ostsee live" ist seine Entscheidung (01.01.2027), obwohl
  ein Anbieter ostseelive.tv heißt.
- Projekt/Schema `OstseeLive`, Bundle-Id `de.familie.ostseelive` — nach dem
  ersten Signieren nicht mehr ändern. Natives macOS, kein Catalyst.
- **Versionierung:** Patch + Build je +1, Debug und Release.
- **Der Programmcode liegt in `OrteLiveKern/`** und gehört auch zu Berlin
  live. Hier stehen nur `Ostsee.swift` (Name, Farben, Hintergrund), Icon und
  die Kopie der Kameraliste. Wer am Kern ändert, baut beide Apps.
- Bei jeder neuen Fassung:
  `cp ostsee-webcams/kameras.js OstseeLiveiOS/OstseeLive/kameras.js.txt`
- Gestaltung: Meerblau, Akzent Bernstein, kein Grün. Hintergrund mit
  Fehmarnsundbrücke, Leuchtturm und Wellen.
- Icon aus `ostsee-webcams/icon.svg` (ohne runde Ecken, sonst werden sie
  weiß); Mac-Fassungen mit runden Ecken und Rand.
- Im Auswahlmenü von `ios-apps-build.yml` fehlt `OstseeLive`: Der Zugang auf
  dem Mac darf keine Arbeitsabläufe ändern. Gebaut wird trotzdem.
