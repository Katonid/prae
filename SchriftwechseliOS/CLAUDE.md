# Projekt Schriftwechsel (Mails mit einer Person als durchgehender Verlauf)

> Die übergreifenden Regeln (PR-Rhythmus, iOS-Pflichten, Bau in GitHub
> Actions) stehen in der `CLAUDE.md` im Wurzelverzeichnis und gelten hier
> genauso.

- Natives SwiftUI-Target für iOS/iPadOS 18 und macOS 15 (kein Catalyst),
  keine Fremdbibliotheken. Projekt/Schema `Schriftwechsel`, Bundle-Id
  `de.familie.schriftwechsel`. **Nicht mehr ändern:** Daran hängt auch die
  Zugriffsgruppe des geteilten Schlüsselbunds.
- **Versionierung:** Patch + Build je +1, Debug und Release. Erste Fassung
  1.0.0 (1), 01.01.2027.
- Im Auswahlmenü von `ios-apps-build.yml` („Run workflow") fehlt die App: Der
  Zugang auf dem Mac mini darf keine Arbeitsabläufe ändern. Automatisch gebaut
  wird trotzdem (`welche-apps.py`).

## Wünsche des Nutzers

- In erster Linie **Recherche**: alle Mails mit einer ausgesuchten Person hin
  und her in EINER zeitlichen Liste, mehrere Konten zusammen, umfassende Suche.
  Antworten und neu Schreiben gehören dazu.
- Konten schnell aus Apple Mail übernehmen (nur am Mac möglich).
- Konten nicht neu eintippen (1.0.3): Auf dem iPad sind alle in Apple Mail, auf
  dem Mac nicht. iPadOS gibt sie nicht heraus; deshalb füllt die Passwörter-App
  Adresse und Passwort zusammen aus (`textContentType` .username/.password).
- Auf dem Mac angelegte Konten erscheinen auf den anderen Geräten.

- **Mails einzeln als PDF** (1.0.1): alle oder ausgesuchte eines Verlaufs, mit
  vorangestelltem Datum `yyyy-MM-TT`, in einen wählbaren Ordner; Anhänge als
  Dateien dazu (abschaltbar). Aus derselben Auswahl auch drucken.

- **Threads von Hand** (1.0.6): einzelne Mails eines Verlaufs zu benannten
  Threads zusammenstellen, um die Übersicht zu behalten.
- Die Auswahl bleibt nach Sichern und Drucken bestehen (1.0.6), damit man aus
  derselben Auswahl erst PDFs erzeugen und dann drucken kann.
- Verlauf als EIN PDF mit ersichtlicher Abfolge (1.0.6).
- **Benachrichtigen** je Verlauf (1.0.7), auf Wunsch nur zu bestimmten Threads
  oder Stichwörtern.

## Aufbau

- `Kern/`: ohne Oberfläche, von `Kernpruefung/` mitübersetzt. IMAP und SMTP
  selbst geschrieben (Network.framework), SQLite mit FTS5.
- `Dienste/`: `Zentrale` (Zustand), `Schluesselbund`, `AppleMail` (nur macOS).
- **Lesen verändert auf dem Server nichts** (EXAMINE, BODY.PEEK). Geschrieben
  wird nur die Kopie in „Gesendet" nach dem Versand (Gmail tut es selbst) und
  beim Wiederherstellen aus dem Papierkorb.
- **Apple Mail vor der Abfrage fertig starten lassen** (1.0.2): Startet erst die
  Abfrage Mail, kommt -1708 zurück („versteht den Befehl nicht").
- Dieselbe Mail in mehreren Ordnern wird über die Message-ID zu einer. Ihr
  Text geht an alle Kopien, sonst stimmt die Ausschlusssuche nicht.
- **Papierkorb** (1.0.5, Vorgabe an): markiert wird nur, was in KEINEM anderen
  Ordner mehr liegt. Zurück geht es in den Posteingang bzw. zu „Gesendet", der
  alte Ordner ist nicht bekannt. Vorher die Löschmarke entfernen; ohne UIDPLUS
  nie EXPUNGE (träfe fremde Mails).
- Bei Google „Alle Nachrichten" statt aller Ordner. Spam und Entwürfe nie.
- **Serverdaten** stehen in `Anbieter.alle` (`Kern/Konto.swift`). Bekannte
  Domains erkennt die App an der Adresse, eigene (STRATO, IONOS …) am
  Maileintrag der Domain (`Anbietersuche`, MX). Neue Anbieter mit
  `pruefen.sh --echte-server` prüfen.
- **Microsoft-Konten gehen nicht:** keine Passwort-Anmeldung mehr, nötig wäre
  OAuth mit einer bei Microsoft angemeldeten App.

## Konten auf allen Geräten

- Je Konto ein Eintrag (Konto + Passwort als JSON) im **iCloud-Schlüsselbund**,
  dazu das Passwort örtlich. Kein CloudKit. Regeln: `Kern/Kontenabgleich.swift`.
- Gelöscht wird nur auf einen ausdrücklichen Vermerk hin, nie, weil ein Eintrag
  fehlt. Dasselbe Postfach doppelt angelegt: Die kleinste Kennung gewinnt.
- **Neue Felder in `Konto` nur als Optional** (oder mit eigenem `init(from:)`):
  Sonst sind gespeicherte Konten nicht mehr lesbar.
- Der Mac braucht `keychain-access-groups` und deshalb ein Signierprofil. Das
  legt nur Xcode mit angemeldeter Apple-ID an (beim ersten Bau dort); auf der
  Befehlszeile scheitert der signierte Mac-Bau bis dahin mit „No Accounts".
- Threads (`Kern/Thema.swift`) gehen denselben Weg, je Thread ein Eintrag; es
  gilt die jüngste Änderung. Sie halten Mails über die Message-ID fest. Ein
  Thread ohne Mails gilt als gelöscht.
- Favoriten und zusammengefasste Personen werden nicht übertragen.

## Benachrichtigen

- Regeln gelten auf allen Geräten (`Kern/Meldung.swift`, `Meldung.vereint`), über
  den iCloud-Schlüsselbund wie Konten und Threads. Eine Mail gehört zu einem
  Thread, wenn sie auf eine seiner Mails verweist oder denselben Betreff hat;
  dazu Stichwörter (ohne Zitat) und Ausschlusswörter.
- **Push ohne eigenen Server (1.0.8):** Der Mac hält je Konto eine Leitung offen
  (IMAP IDLE, `horchen`) und legt für eine neue Mail einen Eintrag in die private
  CloudKit-Datenbank (`Dienste/Wolke.swift`). Zwei Abos schicken daraus Push:
  `neue-mail` sichtbar, `gelesen` still. Ohne laufenden Mac bleibt nur
  `BGAppRefreshTask`, und iOS weckt nach Gutdünken.
- Der Name des Eintrags ist der SHA-256 der Message-ID. Er ist die Sperre gegen
  doppelte Meldungen: Wer ihn zuerst anlegt, meldet; die anderen bekommen Push.
- Gelesen heißt: angetippt, weggewischt, Verlauf geöffnet oder Mail in einem
  anderen Programm gelesen. `meldungenAbgleichen` räumt danach überall auf; der
  stille Push stößt es nur an, denn er kann ausbleiben.
- Reihenfolge in `einrichten`: erst der Eintrag „einrichtung“, dann die Abos.
  Ohne bekannte Eintragsart antwortet iCloud mit 503 und sperrt 25 Minuten.
- Prüfen gegen die echte iCloud: signierter Debug-Bau mit `-pruefwolke`.
- Vor TestFlight/App Store: Schema in der CloudKit-Konsole nach „Production“
  übertragen. Alle Geräte müssen in derselben Umgebung laufen.
- Die Rechte (`Config/*.entitlements`) verlangen ein eigenes Profil statt des
  Platzhalter-Profils; einmal in Xcode ⌘R für iOS und für den Mac.
- Im Hintergrund zuerst nur der Posteingang (`nurEingang`); dabei nie `behalte`
  aufrufen, das löschte alle anderen Ordner.
- `Melder` bleibt `@MainActor`: Ohne das stürzte die App beim Antippen ab.
- Anderswo Gelesenes wird nicht gemeldet. Die Tabelle `gemeldet` merkt sich,
  worüber entschieden ist.
- Prüfen: an `ich@beispiel.de` über den Prüfserver verschickte Mails kommen im
  Posteingang an.

## Als PDF sichern und drucken

- `Kern/Mailpdf.swift`: A4 aus dem TEXT der Mail samt Zitat (CoreText), nicht
  aus dem HTML. Gestaltung und Bilder fehlen.
- `Kern/Verlaufspdf.swift`: ein Dokument für alle, nummeriert an einer
  Zeitleiste, ohne Zitate. Fehlt ein Text, entsteht keines (Lücken fielen nicht
  auf).
- Anhänge heißen wie das PDF ihrer Mail plus eigener Name.
- Gedruckt wird dasselbe PDF, alle Mails in einem Auftrag, ohne Anhänge. Der Mac
  braucht dafür `com.apple.security.print`.
- Dateiname „2026-11-13 Absender - Betreff.pdf", Datum nach Ortszeit.
  Vorhandene Dateien werden nie überschrieben, sondern „(2)" angehängt.
- „Alle Mails zu diesem Betreff" vergleicht den Betreff ohne Re:/AW:/WG:.

## Prüfen

- `Kernpruefung/pruefen.sh`: alles gegen einen erfundenen Mailserver.
  `--echte-server`: nur, ob die Server der Anbieter erreichbar sind.
- Oberfläche ohne echtes Konto: `python3 Kernpruefung/pruefserver.py 11430
  11465 1200`, dann die App (Debug) mit `-pruefkonto` starten.
- `-pruefschluesselbund` (Debug): Nimmt der Schlüsselbund dieses Baus Einträge
  an? Schreibt nichts nach iCloud.
- Mit `-target` statt `-scheme` bauen, sonst läuft die Post-Action.

## Noch nicht geprüft (01.01.2027)

Anmeldung an einem echten Konto, echte Abfrage von Apple Mail, Übertragung der
Konten zwischen zwei Geräten, Schlüsselbund und Aussehen der Mac-App,
Original-Ansicht, Anhänge öffnen, Drucken und PDF-Sichern am Mac.
