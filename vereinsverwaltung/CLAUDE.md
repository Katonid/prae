# Projekt Vereinsverwaltung (PHP, läuft auf der DiskStation des Nutzers)

> Die übergreifenden Regeln (PR-Rhythmus, Sprache) stehen in der
> `CLAUDE.md` im Wurzelverzeichnis und gelten hier genauso.

- Zweck: Ansicht der MariaDB-Datenbank **`kermel`** (Vereinsverwaltung eines
  Campingplatz-/Wassersportvereins) im Browser: Mitgliederliste, einzelnes
  Mitglied mit allem Zugehörigen, Stellplätze & Pacht, Stromzähler,
  Arbeitsstunden, Kasse (Chip-Guthaben). Ersetzt eine ältere Oberfläche,
  die ein Bekannter des Nutzers gebaut hatte.
- Läuft auf einer **Synology DS420+**: Web Station (PHP 8.2, Nginx),
  MariaDB 10.11, phpMyAdmin 5.2. Der Nutzer arbeitet am iPad, ist kein
  Datenbank-Fachmann — Anleitungen Klick für Klick.
- Wird hier im Container NICHT gegen die echte Datenbank getestet (die ist
  nicht erreichbar), sondern gegen `testdaten/struktur.sql` (Struktur-Export
  des Nutzers, ohne Daten) + erfundene Daten aus
  `testdaten/testdaten-erzeugen.py`.

## Festlegungen

- **Lesen und Ändern** seit 1.1.0 (Wunsch des Nutzers 12/2026): Mitglieds-
  Stammdaten (`mitglied_bearbeiten`), Stromzähler einzeln (`zaehler`) und
  als Sammel-Ablesung (`ablesung`), Arbeitsstunden anlegen/ändern/löschen
  (`arbeitsstunde`). DB-Benutzer `vereinsansicht` braucht dafür
  `SELECT, INSERT, UPDATE, DELETE` auf `kermel.*` (kein CREATE/DROP).
  Fehlt das Recht, zeigt die Seite den passenden GRANT-Text an.
- **Jede Änderung wird protokolliert** — seit 1.1.1 in der DB-Tabelle
  `vv_aenderungen` (id, zeit, eintrag = JSON mit vorher/nachher), die der
  Nutzer einmal per SQL in phpMyAdmin anlegt (SQL steht auf der
  Einrichtungsseite und auf „Änderungen"). Fehlt sie, Ersatz: Datei
  `aenderungen.php` (erste Zeile PHP-Sperre); geht auch das nicht, gibt es
  eine Warnung, gespeichert wird trotzdem. Seite „Änderungen" liest beides.
  Geschrieben wird nur, was sich wirklich geändert hat (`zeile_aendern()`).
- **Lehre 1.1.1: Die App darf nie Schreibrecht im Ordner voraussetzen.**
  Auf der DiskStation des Nutzers ließ sich dem Benutzer `http` trotz
  zweimaliger ACL-Freigabe in der File Station kein Schreibrecht geben.
  Deshalb bietet die Einrichtung `einstellungen.php` als Download an, der
  Nutzer lädt sie per File Station hoch. **Lehre 1.1.3:** kein data:-Verweis
  (Safari auf dem iPad reagiert nicht darauf), sondern echter Download vom
  Server (`?einstellungsdatei=1`, Inhalt liegt in der Sitzung).
- **Lehre 1.1.2: Zip-Dateien nie mit festem Datum bauen.** OPcache in der
  Web Station prüft nur das Änderungsdatum; gleiches Datum → alte Fassung
  läuft weiter, obwohl die neuen Dateien im Ordner liegen. Hängt es doch
  einmal: Paket-Zentrum → „PHP 8.2" stoppen und wieder starten.
- **Lehre 1.3.1: Alte Fassung hängt trotz richtigem Zip.** Der Nutzer
  installierte 1.3.0 (Inhalt nachweislich richtig) und sah weiter 1.1.2.
  Ursache auf der DiskStation nicht sichtbar — OPcache (möglicherweise
  `validate_timestamps` aus) oder falsch entpackt (Unterordner
  `vereinsverwaltung_2/…`, weil das iPad die Datei umbenannt hatte).
  Seitdem: `pruefen.php` (liest `inc/start.php` als TEXT, vergleicht mit
  der laufenden `FASSUNG`, sucht Kopien in Unterordnern, Knopf
  „PHP-Zwischenspeicher leeren" = `opcache_reset()` mit Neuladen danach,
  weil PHP erst nach der Anfrage leert). `index.php` heilt sich selbst:
  weicht die Fassung im Ordner von der laufenden ab → `opcache_reset()`
  und einmal umleiten (`neu_geladen=1` verhindert Schleifen). Wirkt erst
  ab der ersten Fassung, die das enthält; `pruefen.php` ist neu und damit
  nie im Zwischenspeicher. `pruefen.php` greift nicht auf die DB zu.
  Testen: `php -d opcache.enable_cli=1 -d opcache.validate_timestamps=0 -S …`
  und vor dem ersten Aufruf ≥ 2 s warten (`file_update_protection`).
- **Prüfungen nur für geänderte Felder** (PLZ, E-Mail, IBAN): ein alter,
  unpassender Eintrag darf das Speichern anderer Angaben nie blockieren.
- **Gleichzeitige Änderung**: Mitglieder-Formular trägt den `timestamp`
  mit; hat sich die Zeile inzwischen geändert, wird nicht gespeichert.
- Chip-Token ist NICHT änderbar (gehört der Kassen-Software in der Küche);
  Guthaben werden nicht angefasst.
- **Stromzähler**: Schlüssel ist `sort` (einziger eindeutiger Index).
  Rechnung wie in den Daten des Nutzers vermutet: kWh = (neu − alt) ×
  Faktor, Betrag = kWh × Preis. „Neue Ablesung" schiebt neu → alt und
  kWh neu → kWh Vorjahr; „Korrektur" ersetzt nur den neuen Stand.
  `tbl_stromverbrauch` und `tbl_stromzaehler_alt` (Auswertungen der alten
  Oberfläche) werden NICHT mitgepflegt; die Mitgliedsseite summiert
  deshalb direkt aus `tbl_stromzaehler`.
- **Keine Zugangsdaten und keine echten Daten ins Repo** — es ist öffentlich.
  `einstellungen.php` erzeugt die Einrichtungsseite auf der DiskStation
  selbst (steht in `.gitignore`).
- **Benutzerkonten seit 1.4.0** (Wunsch des Nutzers 12/2026: Vorstand soll
  auch von außen zugreifen) — siehe Abschnitt „Benutzerkonten" unten.
  Solange `vv_benutzer` fehlt oder leer ist, gilt noch das gemeinsame
  Zugangspasswort (Hash in `einstellungen.php`).
- Nur `mysqli`, ohne `get_result`/`fetch_all` (brauchen mysqlnd — nicht
  sicher in jedem Web-Station-Profil). Platzhalter ersetzt `abfrage()`
  selbst mit `real_escape_string`.
- Verbindung: MariaDB 10 auf Synology hat Socket `/run/mysqld/mysqld10.sock`
  und Port **3307**; `db_verbinden()` probiert die Wege nacheinander und
  merkt sich den funktionierenden in `einstellungen.php`.
- Kein `.htaccess` verlassen (Web Station nutzt Nginx): jede Datei unter
  `inc/` und `seiten/` beginnt mit `if (!defined('VV')) exit;`.
- Tabellen-Verknüpfungen (Mitgliedsnr → Name) in PHP, nicht per SQL-JOIN —
  die Tabellen mischen `utf8mb3_german2_ci` und `utf8mb4_general_ci`.

## Versionierung und Auslieferung

Bei jeder neuen Fassung, ohne Nachfrage:
- `FASSUNG` in `inc/start.php`, Patch +1 (neue Funktion: Minor +1).
- `./bauen.sh` ausführen → `vereinsverwaltung.zip` neu (mit committen).
  Der Nutzer lädt es über GitHub Pages:
  https://katonid.github.io/prae/vereinsverwaltung/vereinsverwaltung.zip
  und entpackt es in der File Station im Ordner `web` (vorhandene Dateien
  überschreiben; `einstellungen.php` ist nicht im Zip und bleibt erhalten).

## Testen hier im Container

```sh
apt-get install -y mariadb-server; mkdir -p /run/mysqld; chown mysql /run/mysqld
mysqld_safe &   # kurz warten
mariadb -e "CREATE DATABASE kermel"; mariadb kermel < testdaten/struktur.sql
python3 testdaten/testdaten-erzeugen.py | mariadb kermel
mariadb -e "CREATE USER 'vereinsansicht'@'localhost' IDENTIFIED BY 'testpasswort'; GRANT SELECT, INSERT, UPDATE, DELETE ON kermel.* TO 'vereinsansicht'@'localhost'"
php -S 127.0.0.1:8099   # im Ordner vereinsverwaltung/, dann Einrichtung durchklicken
```

Falle beim Testen mit Playwright: `button[type=submit]` trifft zuerst den
Knopf „Abmelden" im Kopf — Formular-Knöpfe immer mit `main …` ansprechen.
Die Test-IBANs sind absichtlich ungültig (erfunden).

## Karte (seit 1.2.0)

- Seite `karte`: Wohnorte aller aktuellen Mitglieder (nicht der Ehemaligen)
  auf einer Leaflet-Karte; ein Punkt je Ort mit Anzahl, Antippen zeigt die
  Namen mit Verweis auf die Detailseite. `?nr=…` öffnet die Karte beim
  Mitglied (Knopf „Auf der Karte" auf der Mitgliedsseite).
- **Datenschutz-Entscheidung:** verortet wird nur über die Postleitzahl mit
  der mitgelieferten Liste `karte/plz.tsv` — keine Adresse geht an einen
  fremden Dienst. Genauigkeit daher Ortsmitte/PLZ-Gebiet, nicht Hausnummer.
  Nur die Kartenkacheln kommen von tile.openstreetmap.org (der Browser
  lädt sie; sie verraten nur den Kartenausschnitt). Die Seite sendet
  sonst `no-referrer`; die Kachelebene setzt `strict-origin-when-cross-origin`,
  weil OSM Anfragen ohne Referrer ablehnen kann.
- `karte/plz.tsv` aus GeoNames (CC BY 4.0, Hinweis steht unter der Karte),
  neu erzeugen mit `werkzeuge/plz-daten-erzeugen.py` (Anleitung im Skript).
  Leaflet 1.9.4 liegt unter `karte/leaflet/` (BSD-Lizenz), nicht vom CDN.
- Zuordnung: PLZ + gleicher Ortsname → PLZ + gleiches erstes Wort
  („Duisburg-Süd" → Duisburg) → Mitte aller Einträge der PLZ → nur Ortsname
  (ohne PLZ). Wer nicht zu verorten ist, steht unter der Karte in der Liste.
- `bauen.sh` muss den Ordner `karte` mitnehmen.

### Genaue Verortung (seit 1.3.0, Wunsch des Nutzers 12/2026)

Der Nutzer wollte ausdrücklich die genauen Wohnorte statt der PLZ-Mitte —
bewusst mit Weitergabe der Adressen (ohne Namen) an OpenStreetMap.
- Knopf „Jetzt genau verorten" auf der Karte: der **Browser** fragt
  Nominatim (`nominatim.openstreetmap.org/search`, erst strukturiert
  street/postalcode/city, dann frei `q=`), höchstens 1 Anfrage/Sekunde
  (Nutzungsregeln), und schickt das Ergebnis per POST (`aktion=koordinate`,
  Formschutz) an `?seite=karte`. Nie automatisch beim Seitenaufruf —
  immer auf Knopfdruck. Nicht vom Server aus suchen: ob die DiskStation
  ins Internet darf (curl/allow_url_fopen), ist unbekannt.
- Gespeichert in der Tabelle `vv_koordinaten` (Schlüssel = sha1 der
  Adresszeile in Kleinbuchstaben; SQL auf der Einrichtungs- und der
  Kartenseite). `breite` NULL = „nicht gefunden" (wird nicht erneut
  gesucht, außer über „Noch einmal suchen"). Geänderte Adresse → neuer
  Schlüssel → wird wieder angeboten. Veraltete Einträge löscht die
  Kartenseite selbst.
- Treffer mehr als 30 km von der PLZ-Mitte entfernt gelten als Irrtum.
- Nominatim lehnt bei zu vielen Anfragen ohne CORS-Kopf ab → im Browser
  ein `TypeError` wie bei fehlendem Netz. Deshalb 5 s warten, einmal neu
  versuchen, dann verständliche Meldung; erneutes Tippen macht mit dem
  Rest weiter.
- `[hidden]` braucht `display: none !important` in style.css — `.knopf`
  überstimmt sonst das Attribut.

## Benutzerkonten (seit 1.4.0)

- Tabelle `vv_benutzer` (SQL in `benutzer_tabelle_sql()`, auf der
  Einrichtungsseite und auf „Benutzer"). Logik in `inc/benutzer.php`.
- Rollen und Rechte stehen NUR in `ROLLEN` (inc/benutzer.php); Rechte:
  `aendern`, `bank`, `kasse`, `protokoll`, `benutzer`. Welche Seite welches
  Recht braucht: `SEITEN_RECHT` (index.php) und `MENUE_RECHT` (layout.php)
  — beide gleich halten. Links/Abschnitte auf Seiten mit `darf('…')`
  ausblenden; der Schutz selbst sitzt in index.php (403).
- Übergang: Tabelle fehlt/leer → gemeinsames Passwort, Band „Eigene
  Benutzerkonten einrichten". Erstes Konto ist immer „Verwaltung", man ist
  danach gleich damit angemeldet; ab dann gilt das gemeinsame Passwort
  nicht mehr. `benutzer_anzahl()` verschluckt NUR Fehler 1146 (Tabelle
  fehlt) — jeder andere DB-Fehler darf nie still auf das gemeinsame
  Passwort zurückfallen.
- Jede Anfrage lädt das Konto frisch: abgeschaltet oder Passwort neu
  gesetzt (Fingerabdruck `passwort_stand` in der Sitzung) → sofort
  abgemeldet. Startpasswort → `passwort_neu = 1` → jede Seite führt auf
  `passwort`, bis ein eigenes gewählt ist.
- 5 Fehlversuche → 15 Minuten gesperrt. **Sperre immer in SQL vergleichen**
  (`BENUTZER_GESPERRT`), nie mit `strtotime()` in PHP: im Test lagen PHP
  (Europe/Berlin) und MariaDB (UTC) eine Stunde auseinander, die Sperre
  wirkte dadurch nicht. Zusätzlich setzt `db_verbinden()` seit 1.4.0
  `SET time_zone` auf den Versatz von PHP.
- Das letzte aktive Verwaltungs-Konto lässt sich weder herabstufen noch
  abschalten; das eigene Konto nicht abschalten. Konten werden nie
  gelöscht (Protokoll bleibt lesbar).
- Protokoll-Einträge tragen `wer` (Anzeigename + Benutzername).
- Passwörter: mindestens 10 Zeichen, nicht den Benutzernamen enthalten.
  Testfalle: „Anna ihr langes Passwort" für Benutzer `anna` wird zu Recht
  abgelehnt. Playwright: `main form button.knopf` (sonst „Drucken" im
  Listenkopf) und `main a:has-text(…)` (der Name im Kopf ist auch ein Link).
- Zugriff von außen: Empfehlung an den Nutzer ist VPN über die FRITZ!Box
  (WireGuard), KEINE Portfreigabe für Web, phpMyAdmin oder MariaDB.
