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
- Auf dem Mac angelegte Konten erscheinen auf den anderen Geräten.

## Aufbau

- `Kern/`: ohne Oberfläche, von `Kernpruefung/` mitübersetzt. IMAP und SMTP
  selbst geschrieben (Network.framework), SQLite mit FTS5.
- `Dienste/`: `Zentrale` (Zustand), `Schluesselbund`, `AppleMail` (nur macOS).
- **Lesen verändert auf dem Server nichts** (EXAMINE, BODY.PEEK). Einziges
  Schreiben: die Kopie in „Gesendet" nach dem Versand (Gmail tut es selbst).
- Dieselbe Mail in mehreren Ordnern wird über die Message-ID zu einer. Ihr
  Text geht an alle Kopien, sonst stimmt die Ausschlusssuche nicht.
- Bei Google „Alle Nachrichten" statt aller Ordner. Spam und Entwürfe nie.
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
- Übertragen werden nur Konten, nicht Favoriten oder zusammengefasste Personen.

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
Original-Ansicht, Anhänge öffnen und sichern.
