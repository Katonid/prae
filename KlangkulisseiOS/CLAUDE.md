# Projekt Klangkulisse (Playlisten + Geräusche, native iOS-App)

> Die übergreifenden Regeln (PR-Rhythmus, iOS-Pflichten, Bau in GitHub
> Actions) stehen in der `CLAUDE.md` im Wurzelverzeichnis und gelten hier
> genauso.

- App-Code: `KlangkulisseiOS/` (ein Target, iPhone + iPad, iOS 17, SwiftUI,
  keine Fremdbibliotheken). Bundle-Id `de.familie.klangkulisse` — nach dem
  ersten Signieren nicht mehr ändern.
- Zweck (Ansage des Nutzers, 12/2026): Hintergrundmusik für ein
  **Krimi-Dinner** zu Hause. Playlisten aus Musikdateien eines
  iCloud-Ordners; starten, pausieren, stoppen, Titel weiter-/zurückspringen;
  Titelfolge auf Wunsch einblenden; das in MP3s eingebettete Titelbild
  anzeigen. Dazu die **Oberfläche der Soundboard-App** (16 Felder je Board):
  Ein Geräusch (Tür knallt, Zug fährt ab) läuft, bis man es stoppt oder es
  zu Ende ist — **währenddessen blendet die Musik aus, danach an derselben
  Stelle wieder ein.**
- Abstammung: Felder, Gesten, Board-Leiste, Bühnen-Hintergrund, Farbwahl
  und Toast stammen aus `SoundboardiOS/` (Fassung 1.1.1). Bewusst NICHT
  übernommen: Streamingdienste, Mikrofonaufnahme, Apple Watch, iCloud-Abgleich
  über einen App-Container, Export/PWA-Import, Hintergrundbilder. Der Abgleich
  zwischen Geräten läuft stattdessen über den **gemeinsamen Ordner** (1.0.2).
- **Versionierung:** Patch + Build je +1 bei jeder neuen Fassung
  (`MARKETING_VERSION` und `CURRENT_PROJECT_VERSION`, Debug und Release).
  Erste Fassung: 1.0.0 (1). Aktuell: 1.0.15 (16).
- Team `F4989GSTWS`, `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO`
  als Build-Einstellung, zusätzlich in `Config/Info.plist` (dort auch
  `UIBackgroundModes = audio`). **Keine Entitlements** (kein iCloud-Container):
  Dateien aus iCloud Drive kommen über den Dokumentenwähler
  (`fileImporter`), der keine Berechtigung braucht.

## Aufbau

- `Model/Models.swift` — `Track`, `Playlist`, `SoundPad`, `SoundBoard`,
  `PlaybackSettings`, `AppData`. Alle mit robustem `init(from:)`
  (`decodeIfPresent` + Vorgabe), damit neue Felder alte Stände nicht kippen.
- `Model/LibraryStore.swift` — `Documents/klangkulisse.json` (verzögert
  gespeichert), Dateien in `Documents/Musik/`, `Documents/Geraeusche/`,
  `Documents/Titelbilder/`. Import läuft als `Task`, Fortschritt in
  `importProgress` (Banner oben bzw. in Fenstern über `statusToast`).
- `Model/MediaImporter.swift` — Ordner durchsuchen (Unterordner
  eingeschlossen, Sortierung wie die Dateien-App), **koordiniertes Kopieren**
  (`NSFileCoordinator` lädt nicht heruntergeladene iCloud-Dateien), iCloud-
  Platzhalter `.Name.mp3.icloud` → `Name.mp3`. Metadaten über `AVURLAsset`:
  Titel/Interpret/Album, Titelbild aus `commonIdentifierArtwork`, sonst
  ID3-`APIC` / iTunes-`covr`. Titelbild auf 900 px verkleinert als JPEG.
- `Model/AudioEngine.swift` — Musik und Geräusche, beide `AVAudioPlayer`.
  Zusammenspiel in `effectsChanged()`: Läuft ein Feld mit
  `interruptsMusic`, wird die Musik ausgeblendet (Modus „anhalten“: danach
  `pause()`, Modus „leiser“: auf `duckLevel`). Sind keine solchen Felder
  mehr hörbar, nach 350 ms Gnadenfrist (`restoreTask`) wieder einblenden.
  Felder im Ausblenden (`stoppingPads`) zählen schon als beendet — die
  Musik kommt also schon während das Geräusch verklingt. Sperrbildschirm/
  Kontrollzentrum über `MPRemoteCommandCenter` + `MPNowPlayingInfoCenter`.
  **Nach dem Geräusch** (1.0.1, Wunsch des Nutzers): je Feld
  `afterEffect` — bisherige Musik weiter / andere Playliste von vorn
  (`afterPlaylistID`, mit `musicFadeIn` eingeblendet) / Musik bleibt aus.
  Maßgeblich ist das **zuletzt gestartete** unterbrechende Feld
  (`afterPadID`, gesetzt in `playEffect`); ausgeführt in `finishEffect()`,
  sobald kein unterbrechendes Feld mehr läuft — auch wenn vorher gar keine
  Musik lief (so kann ein Geräusch den nächsten Akt starten). Ist die
  Playliste gelöscht oder leer: weiter wie bisher. `discardEffect` löscht
  den Merker, damit Ersetzen eines Felds nichts auslöst.
  **AirPlay** (1.0.1): `AirPlayButton` (= `AVRoutePickerView`) im Player und
  in der Musik-Leiste; das Ausgabegerät beobachtet die Engine
  (`routeChangeNotification` → `outputName`, `outputIsAirPlay`) und der
  Player zeigt „Wiedergabe über: …“.
- `Model/FolderSync.swift` (1.0.2, Idee des Nutzers) — **gemeinsamer
  Ordner** statt iCloud-Container: Jedes Gerät wählt denselben Ordner
  einmal (Lesezeichen in den UserDefaults, gilt nur auf diesem Gerät).
  Stand (`AppData`) liegt als `Klangkulisse.json` im Ordner, koordiniert
  gelesen/geschrieben; Abfrage beim Start, beim Vordergrund und alle 30 s.
  Seit 1.0.7 wird **je Eintrag zusammengeführt** (siehe „Abgleich je
  Eintrag“ unten) — bis 1.0.6 gewann der ganze Stand mit dem jüngeren
  `savedAt`. **Nur inhaltliche Änderungen setzen
  `savedAt`** (Auswahl von Playliste/Board nicht — sonst erklärte sich jedes
  Gerät beim Umschalten zum neuesten Stand; Lehre aus Soundboard). Beim
  ersten Verbinden hat der Ordner Vorrang, nur lokal vorhandene Playlisten/
  Boards mit Inhalt kommen dazu. Titel/Felder merken sich `sourcePath` /
  `soundSourcePath` relativ zum Ordner; `relativePath`/`soundPath` ist der
  Name der Kopie auf dem Gerät und auf allen Geräten gleich.
  `refreshLocalCopies()` holt fehlende oder im Ordner neuere Dateien
  (Änderungsdatum der Kopie = das der Quelle), schreibt fehlende Titelbilder
  aus der Datei und räumt unbenutzte Kopien weg. **Aus dem Ordner wird nie
  gelöscht.** Auswahl im Ordner über `FolderBrowserView` (eigener
  Dateibrowser, damit die Pfade sicher im Ordner liegen); Dateien von
  außerhalb bleiben „nur auf diesem Gerät“ (Hinweis im Toast).
- **Ordner einlesen** (1.0.3, nach Meldung des Nutzers): Auf dem zweiten
  Gerät fehlten alle 69 Titel, weil sie auf dem ersten ohne `sourcePath`
  geladen worden waren (vor dem Verbinden oder über den Dokumentenwähler,
  dessen Pfad nicht zum Lesezeichen passte) — ohne Pfad kann kein anderes
  Gerät die Datei holen. Abhilfe in zwei Teilen: `relativePath(of:)` macht
  sich bei abweichendem Pfad am **Ordnernamen** fest und prüft, ob die
  Datei dort liegt; und `FolderSync.linkWithFolder()` (vor jedem
  `refreshLocalCopies`) liest den Ordner rekursiv ein
  (`MediaImporter.audioPaths`) und gibt Titeln/Feldern ohne Pfad den ersten
  Treffer gleichen **Dateinamens** (Groß/klein egal). Danach `saveNow`, damit
  die anderen Geräte den Pfad bekommen.
  **Verknüpfte Ordner:** `Playlist.linkedFolders` (gesetzt von „Ganzen
  Ordner hinzufügen“ bzw. jedem Ordner aus dem Dokumentenwähler, der im
  gemeinsamen Ordner liegt; „“ = der Ordner selbst). Neue Audiodateien darin
  (Unterordner eingeschlossen) hängt der Abgleich **hinten** an, sortiert wie
  die Dateien-App — nur wenn kein Titel sie schon hat, sie nicht in
  `excludedPaths` stehen (beim Löschen eines Titels eingetragen, damit er
  nicht wiederkommt) und kein Geräuschfeld sie benutzt. Polling (30 s)
  liest den Ordner nicht ein, nur Start, Vordergrund, „Jetzt abgleichen“
  und übernommene Stände. Hängen zwei Geräte gleichzeitig an, gewinnt seit
  1.0.7 die jüngere Fassung der Playliste — keine Doppelten. Im Playlisten-Editor
  Abschnitt „Gemeinsamer Ordner“: verknüpfte Ordner (wischen = lösen),
  Vorschlag „Mit … verknüpfen“ (`commonSourceFolder`), entfernte wieder
  aufnehmen.
  **Gelöschtes kommt nie von selbst wieder** (1.0.6, Frage des Nutzers):
  Bis 1.0.5 landete ein Pfad nur in `excludedPaths`, wenn die Playliste
  beim Löschen schon verknüpft war — wer erst löschte und dann über den
  Vorschlag verknüpfte, bekam die Titel zurück. Jetzt: jedes Löschen eines
  Titels mit `sourcePath` trägt ein; Lösen eines Ordners behält die Liste;
  und `FolderSync.linkExistingFolder` (der Vorschlags-Knopf) schließt beim
  Verknüpfen alles aus, was **schon im Ordner liegt, aber nicht in der
  Playliste steht** — angehängt wird nur, was danach dazukommt. Zurückholen
  nur ausdrücklich: „n weggelassene Titel aus dem Ordner aufnehmen“ oder
  „Ganzen Ordner hinzufügen“ (nimmt alles, löscht die Ausschlüsse der
  geladenen Pfade).
- **Abgleich je Eintrag** (1.0.7, nach wiederholter Beschwerde des Nutzers:
  neuere Einstellungen von einem älteren Gerät überschrieben). Ursachen
  bis 1.0.6: (1) Der GANZE Stand mit dem jüngeren `savedAt` gewann, und
  Hintergrundarbeit (Lautheit messen ab 1.0.5, Pfade reparieren, Ordner
  verknüpfen) setzte `savedAt` auf „jetzt“ — ein Gerät mit altem Stand
  erklärte sich so beim Start zum neuesten. (2) `pushNow` schrieb blind,
  ohne vorher zu lesen. (3) iCloud hatte die neueste `Klangkulisse.json`
  oft noch nicht heruntergeladen. (4) `adopt` verwarf ein ausstehendes
  verzögertes Speichern.
  Jetzt: `Playlist.modifiedAt`, `SoundBoard.modifiedAt` (Name/Farbe/
  Sichtbarkeit/Anordnung der Felder), `SoundPad.modifiedAt`,
  `AppData.settingsModifiedAt`, `playlistOrderModifiedAt`,
  `boardOrderModifiedAt`, Löschvermerke `deletedPlaylists`/`deletedBoards`
  (90 Tage). **Gestempelt wird zentral in `saveNow` per Vergleich mit
  `baseline`** (`stampChanges`) — keine Stempel an einzelnen
  Änderungsstellen. Was zählt, legt `StateMerge.signature` fest: Lautheit
  und Ordnerpfade NICHT (die füllt `StateMerge.filled` beim Zusammenführen
  von der anderen Seite auf). `StateMerge.merge`: je Eintrag gewinnt der
  jüngere Stempel, Gleichstand mit verschiedenem Inhalt entscheidet seit
  1.0.13 der Inhalt (`prefersFirst`, kleinere sortierte JSON gewinnt –
  auf allen Geräten gleich; vorher „lokal“ = mögliches ewiges
  Gegenseitig-Überschreiben); Reihenfolge von der Seite mit der
  jüngeren Anordnung, Fremdes hinter seinen Vorgänger. Alte Stände bekommen
  beim Laden/Zusammenführen einmalig `savedAt` als Stempel
  (`materialized`) — danach ist `savedAt` bedeutungslos.
  `FolderSync.mergeFile` liest, führt zusammen (auch mit
  `NSFileVersion`-Konfliktfassungen, die danach aufgelöst werden) und
  schreibt in EINEM `coordinate(writingItemAt:options: .forMerging)`;
  vorher bis 5 s warten, bis iCloud die Datei `current` hat. Unlesbare
  Datei → nichts schreiben. `syncNow` ruft zuerst
  `store.flushPendingSave()`, übernimmt das Ergebnis nur, wenn sich der
  Stand inzwischen nicht geändert hat (sonst bis zu 3 Runden), und
  `pushSoon` ist jetzt ein Abgleich. Auswahl (Playliste/Board) bleibt
  immer gerätelokal.
- **Überlagern mit Garantie** (1.0.8, Wunsch des Nutzers): Je Feld
  „Musik unterbrechen / Überlagern“ (Segment; Modell weiterhin
  `interruptsMusic`). Überlagernde Felder senken die Musik über
  `overlayFactor` (steckt in `targetMusicVolume`, damit jeder Rückweg ihn
  beachtet) so weit, dass das Geräusch um `settings.overlayHeadroom` dB
  (Vorgabe 8, Regler 3–20) lauter ist: aus den gemessenen Lautheiten samt
  Musikregler, Feldregler und Angleichungsfaktor; ohne Messwert pauschal
  um den Abstand. `updateOverlay()` läuft am Ende jedes `effectsChanged`
  (absenken in 0,25 s, zurück in ≤ 2 s); nichts, solange die Musik für ein
  unterbrechendes Geräusch gehalten wird. Untergrenze 0,03.
  **AirPlay-Lautstärke / Lautstärketasten** (1.0.8 → 1.0.9, Wunsch des
  Nutzers): Beim Nutzer erreicht die **Systemlautstärke** den AirPlay-
  Lautsprecher nicht (Tasten wirkungslos, `MPVolumeView` aus 1.0.8 ohne
  Funktion — Bildschirmfoto 12/2026); nur die Player-Lautstärke
  (`AVAudioPlayer.volume`) kommt an. Deshalb seit 1.0.9:
  `AudioEngine.masterVolume` (UserDefaults, gerätelokal) wirkt auf Musik
  UND Geräusche; KVO auf `AVAudioSession.outputVolume` → bei AirPlay je
  Tastendruck ±1/16. Nähert sich die Systemlautstärke einem Ende (< 0,2 /
  > 0,8), setzt `SystemVolume.set(0.5)` sie über den Regler eines
  unsichtbaren `MPVolumeView` (`HiddenSystemVolume`, nur bei AirPlay im
  Fenster; unterdrückt zugleich die Systemanzeige) zurück, damit weitere
  Drücke ankommen; `ignoreUntil` verhindert, dass das als Tastendruck
  zählt. Sichtbar: `AirPlayVolumeRow` = Regler „Gesamt n %“ statt des
  wirkungslosen Systemreglers. Der Regler im Player bleibt die
  Musiklautstärke im Verhältnis zu den Geräuschen.
- **Neues Gerät bekommt den Stand** (1.0.10, Meldung des Nutzers: drittes
  Gerät verbunden, keine Playlisten). Ursache: Liegt `Klangkulisse.json`
  auf dem neuen Gerät nur als iCloud-Platzhalter (`.Klangkulisse.json.icloud`),
  scheiterte `Data(contentsOf:)` im reinen Schreib-Koordinator, die Datei
  galt als „nicht da“ — und das Gerät schrieb seinen LEEREN Stand hinein
  (die alten Geräte stellen ihn beim nächsten Abgleich wieder her, weil
  ohne Löschvermerk nichts verloren geht). Jetzt: `coordinate(readingItemAt:
  …, writingItemAt: …)` (das Lesen lässt iCloud erst herunterladen);
  Platzhalter da, Datei nicht → nichts schreiben, `nil`; unlesbar → nichts
  schreiben. `needsFirstMerge` (UserDefaults, fehlt = true) bleibt gesetzt,
  bis ein Abgleich gelingt; solange fallen leere Vorgaben dieses Geräts
  heraus (`dropEmptyLocal`). Nach dem Verbinden bei „lädt noch“ alle 5 s
  erneut (2 min). Einstellungen zeigen „Im Ordner: n Playlisten, m Boards“
  bzw. „wird noch von iCloud geladen …“ (`remoteInfo`).
- **Nie über eine unlesbare Datei schreiben** (1.0.11, Nutzer: neues Gerät
  zeigt trotz 1.0.10 nichts, JSON liegt im Ordner). Vermutete Ursache:
  Das Gerät sah die Datei, konnte sie aber nicht lesen — bis 1.0.10 galt
  „`fileExists` falsch, kein Platzhalter“ als „nicht da“, und es schrieb
  alle 30 s seinen leeren Stand hinein (die alten Geräte stellten ihn
  wieder her: Pingpong). Ohne Swift hier nicht nachstellbar (Laden einer
  Toolchain wurde in der Sitzung abgelehnt). Jetzt `readState`: „nicht da“
  NUR, wenn `contentsOfDirectory` gelingt und weder Datei noch Platzhalter
  darin stehen; liest `readURL` und die Original-URL; jeder andere Fall ist
  `.failed(Grund)` → nichts schreiben, Grund in `FolderSync.problem` und
  in den Einstellungen (orange, markierbar), Dekodierfehler mit Pfad
  (`describe`). Listen dekodieren tolerant (`Lenient<T>`): ein kaputter
  Eintrag fällt weg statt den Stand zu kippen. Knopf „Stand aus dem Ordner
  übernehmen …“ (`replaceWithFolderState`) ersetzt den Gerätestand ohne
  Zusammenführen.
- **Titelbild je Playliste** (1.0.12, Frage des Nutzers): `Playlist.cover`
  = JPEG (600 px) **im Stand selbst** (base64 in der JSON) — so wandert es
  ohne eigene Datei mit dem Abgleich, und `stampChanges` stempelt es wie
  jede Änderung. Wahl im Playlisten-Editor (`CoverPicker`: `PhotosPicker`,
  braucht keine Fotos-Berechtigung, oder eigener `fileImporter` für
  Bilddateien). Angezeigt im Player, solange kein Titel läuft, und als
  Ersatz bei Titeln ohne eigenes Bild (`artwork(for:in:)`, auch
  Sperrbildschirm und Titelfolge).
- **Alle Titel einer Playliste laden** (1.0.4, Wunsch des Nutzers):
  `FolderSync.loadPlaylist(_:)` = `refreshLocalCopies(onlyPlaylist:)`
  (ohne Geräuschfelder, setzt `missingCount` nicht) unter dem
  `syncing`-Riegel, Meldung „n Titel geladen / m nicht gefunden“. Kopiert
  wird seitdem überall **vier Dateien gleichzeitig** (`withTaskGroup`,
  `perform` ist `nonisolated static`). Knöpfe: gelber Streifen „n Titel
  fehlen · Alle laden“ über der Titelfolge (nur wenn etwas fehlt) und
  „Alle Titel aufs Gerät laden“ im Playlisten-Editor.
- **Gleiche Lautstärke** (1.0.5, Wunsch des Nutzers: alle Titel und
  Geräusche auf gleichem Ausgabepegel): `Model/LoudnessMeter.swift` misst
  die integrierte Lautheit nach **ITU-R BS.1770** (K-Filter mit
  Koeffizienten je Abtastrate nach libebur128, 400-ms-Blöcke mit 75 %
  Überlappung, Schwellen −70 LUFS / −10 LU) — gegengeprüft: 997-Hz-Sinus
  voll ausgesteuert auf einem Kanal = −3,01 LUFS. Ergebnis in
  `Track.loudness` / `SoundPad.soundLoudness` (nil = ungemessen,
  −99 = nicht messbar), **wandert mit dem Stand**, gemessen wird also nur
  einmal. Messung im Hintergrund, eins nach dem anderen
  (`measureLevelsIfNeeded`: beim Start, nach Import, Geräusch-Zuweisung,
  Abgleich und übernommenem Stand; `levelTried` verhindert Endlosschleifen
  bei unlesbaren Dateien). Im Ordner ersetzte Dateien verlieren ihren Wert.
  Wiedergabe: Faktor `10^((Ziel − Lautheit)/20)`, **höchstens 1** —
  `AVAudioPlayer` kann nicht lauter als das Original; leisere Dateien
  laufen voll, die Einstellungen zählen sie („n Dateien leiser als der
  Zielpegel“). Deshalb Zielpegel wählbar (−23/−20/−16 LUFS, Vorgabe −20).
  Anheben ginge nur mit Umbau auf `AVAudioEngine` + Verstärker — bewusst
  nicht gemacht. Faktor steckt in `targetMusicVolume` und
  `effectVolume(_:)`; `applyLevels()` zieht laufende Player nach.
- **Zufall je Playliste** (1.0.2, Wunsch des Nutzers): `Playlist.shuffle`;
  `PlaybackSettings.shuffle` (bis 1.0.1 global) bleibt nur zum Dekodieren
  stehen und wird nicht mehr gelesen. Reihenfolge schnell festlegen:
  `TrackOrderSheet` (Knopf „Reihenfolge“ in der Titelfolge) — Liste mit
  `.environment(\.editMode, .constant(.active))`, damit die Ziehgriffe
  sofort da sind, plus Mischen/Sortieren/Umkehren als feste Folge.
- `Views/` — `ContentView` (Umschalter Musik/Geräusche), `MusicView`,
  `NowPlayingCard`, `TrackListView` (+ `MiniPlayerBar`), `SoundboardView`,
  `PadView`, `PadEditorView`, `PlaylistEditorView`, `SettingsView`,
  `Components` (Titelbild, Farbwahl, Emoji-Feld, Musik-Laden-Knöpfe, Toast).

## Fallen

- **Kein Takt an der Engine** (1.0.13, Nutzer: Akku leer, Gerät heiß, auch
  im Hintergrund). Bis 1.0.12 zählte ein 4-Hz-Timer `AudioEngine.tick`
  hoch — ein `@Published` der Engine, also zeichnete sich viermal pro
  Sekunde JEDE Ansicht neu, die die Engine beobachtet: die Titelfolge mit
  allen Zeilen, und jede Zeile prüfte per `fileExists`, ob ihre Datei da
  ist (plus der Streifen „n fehlen“) — Hunderte Dateizugriffe pro Sekunde,
  auch im Hintergrund. Jetzt: `PlaybackClock` (eigenes Objekt
  `engine.clock`), beobachtet NUR von `MusicProgress`, `MiniStatusText`
  und `PadProgress`; Timer läuft nur bei sichtbarer App
  (`setUIVisible` über `scenePhase`), Toleranz 0,1 s. `engine.tick` zählt
  nur noch echte Zustandswechsel (`changed()`). `isAvailable`
  zwischengespeichert (`availability`, geleert beim Kopieren/Aufräumen).
  `sameContent` ignoriert `savedAt`. Neue Fortschrittsanzeigen immer an
  `clock` hängen, nie an die Engine.

- **Akku, zweiter Durchgang** (1.0.14, Nutzer bat um gründliche Prüfung
  statt weiterer halbfertiger Fassungen). Gefunden und behoben:
  (1) `isIdleTimerDisabled = true` beim Start – Bildschirm blieb an,
  solange die App offen war, auch ohne Wiedergabe. Jetzt
  `AudioEngine.updateIdleTimer()` (in `changed()` und `setUIVisible`):
  nur bei Wiedergabe, sichtbarer App und Schalter `keepScreenAwake`
  (UserDefaults, Einstellungen „Bildschirm an, solange etwas läuft“).
  (2) Dauer-Animationen `.symbolEffect(.variableColor.iterative)` an den
  Wellen-Symbolen (Titelfolge, Playlistenliste, Feld) entfernt – sie
  liefen den ganzen Abend und halten ProMotion-Bildschirme auf 120 Hz.
  (3) Lautheitsmessung speicherte je zehn Werte als Nutzeränderung →
  `pushSoon` → ganze JSON in den Ordner → iCloud-Upload → alle Geräte
  übernahmen und lasen den Ordner neu ein. Jetzt
  `scheduleSave(markUserChange: false)`; die Werte wandern beim
  nächsten 30-s-Abgleich. (4) Übernommener Stand ruft
  `refreshLocalCopies` (Ordner rekursiv einlesen) nur noch, wenn sich
  `FolderSync.fileKey` ändert (Pfade, Titelbilder, verknüpfte Ordner).
  (5) Neuer kopieren erst ab 2 s Datumsabstand.
  Bewusst so gelassen: AirPlay-Streaming selbst, 30-s-Abfrage im
  Vordergrund, einmalige Messung neuer Dateien (volle Dekodierung).

- **Störgeräusche beim Abspielen** (1.0.15, Nutzer: „regelmäßig nach
  einiger Zeit Geräuschmüll“, ohne sagen zu können, wobei). Ohne Gerät
  nicht nachstellbar. Geprüft: Zwei Playlisten-Titel KÖNNEN sich nicht
  überlagern – es gibt nur `musicPlayer`, jeder Wechsel geht durch
  `load()`, das den alten stoppt. Abgesichert gegen die plausiblen
  Ursachen: (1) `audioPlayerDecodeErrorDidOccur` fehlte – beschädigte
  Stelle → jetzt Protokoll + nächster Titel. (2)
  `mediaServicesWereResetNotification` fehlte – danach sind alle Player
  kaputt → `rebuildAfterMediaReset()`. (3) Während der Wiedergabe keine
  Lautheitsmessung (volle Dekodierung) und nur EINE Datei gleichzeitig
  kopieren (AirPlay teilt das WLAN mit iCloud-Downloads; „Alle laden“
  bleibt bei vier). (4) Dateien, die in einem Player stecken
  (`engine.filesInUse`), ersetzt `refreshLocalCopies` nicht.
  **Wiedergabe-Protokoll** (`Model/PlaybackLog.swift`, threadsicher,
  400 Einträge, `Documents/wiedergabe-protokoll.json`, gebündelt
  gespeichert): Titel geladen/zu Ende, Pause/Stopp, Geräusche,
  Ausgabewechsel mit Grund, Unterbrechungen, Mediendienst-Neustart,
  Dekodierfehler, Kopieren, Messen, übernommene Stände. Anzeige:
  Einstellungen → „Wiedergabe-Protokoll“ (`PlaybackLogView`, Teilen,
  Leeren). Meldet der Nutzer wieder Störgeräusche, zuerst nach dem
  Protokoll um die Uhrzeit fragen.

- **`MPMediaItemArtwork` nur in `nonisolated` Funktion bauen**
  (`AudioEngine.makeArtwork`). Das System ruft den Bild-Block auf einem
  Hintergrund-Thread; ein im Main-Actor gebauter Block erbt dessen Isolation
  und stürzt dort ab.
- **Nur ein `fileImporter` je Ansicht.** `MusicImportButtons` hängt ihn an
  den ersten Knopf und wechselt den Dateityp (`.folder` / `.audio`); ein
  Modifier an einer `Group` gälte für jedes Kind einzeln.
- **Eine App kann das AirPlay-Ziel nicht selbst festlegen** — nur die
  Systemliste öffnen. Über AirPlay kommt der Ton um bis zu zwei Sekunden
  verzögert an; Musik und Geräusche bleiben untereinander gleichzeitig,
  aber der Knall folgt dem Tipp spürbar später. Dem Nutzer so gesagt
  (12/2026); nicht mit `.longFormAudio`-Richtlinie „verbessern“, die
  puffert noch mehr.
- Audiositzung **ohne** `.mixWithOthers` (anders als Soundboard): Nur so
  erscheinen Titel und Knöpfe auf dem Sperrbildschirm.
