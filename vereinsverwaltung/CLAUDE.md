# Projekt Vereinsverwaltung (PHP, läuft auf der DiskStation des Nutzers)

> **Stand 12/2026:** Der eigentliche Vereinsserver ist **keine DiskStation**,
> sondern ein Linux-PC, der rund um die Uhr läuft (Zugriff bisher nur aus dem
> Vereinsheim). Getestet hat der Nutzer bisher auf seiner DiskStation mit der
> Datenbank `kermel`; auf dem Vereinsserver heißt sie **`verein`** (die alten
> Shell-Skripte nutzen diesen Namen). Umstellung auf `verein` erst, wenn alles
> läuft – Wunsch des Nutzers: „das soll man später machen".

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
- **Angemeldet bleiben (seit 1.8.4)**, Nutzer: „Die Passwortabfrage erscheint
  zu oft". Ursachen: PHP räumt Sitzungen nach `session.gc_maxlifetime`
  (Vorgabe 24 min) ab, und das Sitzungs-Cookie stirbt mit dem Schließen der
  Home-Bildschirm-App. Jetzt: Häkchen beim Anmelden (vorbelegt) → Cookie
  `<sitzungsname>_bleiben` für 30 Tage ab letzter Nutzung, Inhalt
  `id|ablauf|passwort_stand` + HMAC. Schlüssel aus `db_passwort` +
  `zugang_hash` + App-Ordner (keine Tabelle nötig). Ungültig bei neuem
  Passwort (Konto oder Zugangspasswort), abgeschaltetem Konto und – für den
  gemeinsamen Zugang – sobald es Konten gibt. `bleiben_wiederherstellen()`
  läuft in index.php vor `angemeldet()`; `sitzung_fuer()` zieht das Cookie
  mit; „Abmelden" löscht es. Zusätzlich `gc_maxlifetime` = SITZUNG_DAUER.
- **Passwort-Manager (1.8.4)**: Das iPad schlug bei der Anmeldung das
  *Datenbank*-Passwort aus der Einrichtung vor. Seitdem ist das Feld dort
  `type="text"` mit `-webkit-text-security: disc` (Klasse `verdeckt`), und
  Anmeldung wie Einrichtung haben ein verstecktes Feld
  `autocomplete="username"` mit „Verein"/„Vereinsdemo" (`app_kurzname()`),
  damit der Schlüsselbund das Zugangspasswort unter diesem Namen führt.
  Einen schon gespeicherten falschen Eintrag muss der Nutzer selbst in der
  Passwörter-App löschen.
- Zugriff von außen: Empfehlung an den Nutzer ist VPN über die FRITZ!Box
  (WireGuard), KEINE Portfreigabe für Web, phpMyAdmin oder MariaDB.

## Abrechnung (seit 1.5.0)

Ersetzt die Shell-Skripte unter `bin/010_beitraege` … `040_arbeitsstunden`
des Vereins (LibreOffice-Serienbrief, mailx, handgeschriebenes SEPA-XML).
Der Nutzer hat die Skripte hochgeladen; sie enthalten echte Daten und das
SMTP-Passwort → **nichts daraus ins Repo**, auch keine Vereinsdaten als
Vorgabe (Briefkopf, IBAN, Gläubiger-ID trägt der Nutzer selbst ein).

- **Zentrale Werte** (Wunsch des Nutzers: „alles einstellbar"): Seite
  `preise`, Tabelle `vv_werte` (schluessel/wert), Logik `inc/werte.php`.
  Feste Werte in `WERTE` (Gruppe, Titel, Art, Vorgabe, Erklärung).
  Beitrag **je Mitgliedsstatus** (`beitrag:<status>`), Jahrespacht **je
  Objektart** (`pacht:<objekt>`) – beide Listen kommen aus der DB. Leerer
  Beitrag = Status wird nicht abgerechnet; Personenstand „Kind" zahlt nie
  (wie bisher). Stand 12/2026: Fächer/Torsender 12 €, Strom 0,50 €/kWh,
  Fehlstunde 25 €; die alten Beiträge (234/143/65/12) gelten NICHT mehr.
  Strompreis und Pacht lassen sich per Häkchen in `tbl_stromzaehler`
  (Betrag neu gerechnet) bzw. `tbl_stellplaetze.jahrespacht` übertragen.
  Nach einem Eingabefehler bleiben die Eingaben im Formular (Sitzung) –
  vorher waren sie weg, am iPad sehr ärgerlich.
- **Lauf** = eingefrorene Momentaufnahme (`vv_abrechnung` +
  `vv_abrechnung_posten`, JSON in `daten`): Beträge, Anschrift, Bankdaten,
  Texte. Spätere Preisänderungen ändern einen Lauf nie. Ein nicht
  verworfener Lauf je Art und Jahr (`FOR UPDATE`). Verwerfen nur, solange
  keine Mail raus und Erstlastschrift nicht erledigt ist.
- **Alte Tabellen bleiben unberührt** (`tbl_beitraege`, `tbl_abbuchung` …),
  damit das alte Verfahren ein Jahr parallel laufen kann. Einzige Änderung
  an Mitgliedern: „Erstlastschrift erledigt" (nur Mitglieder dieses Laufs,
  per `zeile_aendern` protokolliert) – mit Warnung wegen Parallelbetrieb.
- Partner: fehlt das Mandat, aber ein anderes Mitglied hat dieselbe IBAN
  mit Mandat → dessen Mandat (wie qry_02). Lastschriften je IBAN+Mandat
  zusammengefasst (wie bisher je IBAN). Ohne gültige IBAN/Mandat/
  Mandatsdatum → Brief bittet um Überweisung.
- **PDF**: FPDF 1.86 unter `lib/fpdf/` (nur fpdf.php + Helvetica; Lizenz
  frei), Text nach Windows-1252. Adressfeld DIN 5008, Falzmarken. Briefe
  werden bei jedem Abruf neu erzeugt – die App schreibt keine Dateien
  (Lehre 1.1.1). `bauen.sh` muss `lib` mitnehmen.
- **E-Mail**: eigener SMTP-Client `inc/postausgang.php` (mail() kann sich
  nicht anmelden). 587 = STARTTLS, 465 = SSL, Zertifikat wird geprüft;
  ohne Verschlüsselung wird nie angemeldet (außer Test auf localhost).
  Erst Probe-Mails (3 Stück an `testadresse`), dann echter Versand in
  Schritten zu `MAILS_JE_SCHRITT`, die Seite macht per JS weiter.
  Unzustellbar → „Stattdessen als Brief". Passwort steht in `vv_werte`,
  nie im Formular, nie im Protokoll.
- **SEPA** pain.008.001.02, FRST und RCUR als getrennte Dateien. Gegen das
  offizielle XSD geprüft (`xmllint --schema`, Schema von iso20022.org).
  Zeichen auf SEPA-Zeichensatz gekürzt; fehlende BIC → `NOTPROVIDED`.
- **Lehre 1.5.1: Keine PHP-Erweiterung voraussetzen außer mysqli und
  mbstring.** 1.5.0 brach auf der DiskStation mit „Call to undefined function
  iconv()" ab – im Container war iconv da. Seitdem ohne `iconv`,
  `XMLWriter` und `ctype_*` (eigene Umwandlung nach Windows-1252/SEPA-
  Zeichensatz, SEPA als Text mit `SepaText`). `openssl` braucht der
  Mailversand; fehlt es, sagt die App, wo man es einschaltet. **Vor jeder
  Fassung testen mit**
  `php -n -d extension=mysqlnd -d extension=mysqli -d extension=mbstring -S 127.0.0.1:8099`
  (nur fest eingebaute Erweiterungen + mysqli + mbstring) und danach im
  Serverprotokoll nach „Error" suchen.
- Protokoll-Verweis (`$GLOBALS['protokoll_link']`) ist immer ein **Array**
  für `url()`, kein fertiger Text (1.5.0 hatte Text → „Änderungen" brach ab;
  die Seite verträgt seit 1.5.1 beides).
- **Logo und Unterschrift (seit 1.6.0)**: als `jpg;BASE64`/`png;BASE64` in
  `vv_werte` (`bild_logo`, `bild_unterschrift`), hochgeladen auf `preise`.
  Braucht `wert MEDIUMTEXT` – ältere Tabellen haben TEXT (64 KB); dann zeigt
  die Seite das `ALTER TABLE` an (`werte_spalte_reicht()`). Beim Hochladen
  wird das Bild probehalber in ein PDF gesetzt (FPDF kann z. B. kein
  16-Bit-PNG). `VereinsPdf` (inc/pdfbild.php) liest Bilder aus dem Speicher
  (`getimagesizefromstring`, `php://memory`) – keine Datei, keine
  Erweiterung. Logo links oder rechts (dann rutscht der Briefkopf darunter),
  höchstens 30 mm hoch; Unterschrift höchstens 20 mm. Bilder werden wie die
  Texte im Lauf eingefroren.
- **Einzelnen Brief bearbeiten (seit 1.7.0, Wunsch des Nutzers: „wie in einer
  Textverarbeitung")**: Direkt im PDF tippen geht nicht (am iPad schon gar
  nicht) – stattdessen `?seite=abrechnung&lauf=…&bearbeiten=<posten>`: alle
  Texte des Briefs (`BRIEF_TEXTE`: Betreff, Anrede, Text vor/nach den
  Beträgen, ergänzender Absatz, Gruß) als Textfelder, Platzhalter schon
  ersetzt. Gespeichert wird nur, was von der Vorlage abweicht (`texte` im
  JSON des Postens; der ergänzende Absatz bleibt in `zusatz` wie seit
  1.6.0). `brief_texte()` = Vorlage + Änderungen, `brief_seite()` nimmt nur
  noch das. „Vorschau ansehen" = POST mit `formtarget="_blank"`, liefert
  das PDF ohne zu speichern (Formschutz-Token bleibt gültig, er wechselt
  nicht je Anfrage). Beträge, Anschrift, Bankdaten nie änderbar. Gesperrt,
  sobald die Mail an das Mitglied raus ist (auch im UPDATE geprüft).
  „Zurück zum Standardtext" löscht `texte` und `zusatz`. Zu langer Text →
  Eingaben bleiben (Sitzung `brief_eingabe`).
- `hinweis()` nimmt `<div>` statt `<p>`, sobald der Text `<pre>`/Listen
  enthält – sonst reißt der Browser den Kasten auseinander (SQL stand
  außerhalb der roten Meldung).
- **Nach jedem Merge prüfen, ob GitHub Pages wirklich die neue Zip
  ausliefert** (`unzip -p … inc/start.php | grep FASSUNG`). 1.5.1: der
  Pages-Lauf scheiterte bei GitHub („Deployment failed, try again later"),
  der Nutzer installierte zweimal die alte 1.5.0. Ein Neustart DESSELBEN
  Laufs scheitert an doppeltem Artefakt → frischen Lauf anstoßen:
  `gh api -X POST repos/Katonid/prae/actions/workflows/pages.yml/dispatches -f ref=main`.
- Rechte: Seiten `abrechnung` und `preise` brauchen `kasse`.
- Test im Container: `aiosmtpd` mit STARTTLS (selbst signiert) auf Port
  2587, PHP mit `-d openssl.cafile=…/cert.pem`. Falle: aiosmtpd antwortet
  bei falschem Passwort nur mit `AuthResult(success=False, handled=False)`,
  sonst hängt die Verbindung 30 s.
- Noch offen: Pacht, Strom, Arbeitsstunden (Stunden werden laut Nutzer
  „an anderer Stelle berechnet" – später klären), Ablage der PDFs in den
  Mitgliedsordnern (`/home/verwaltung/0010_Mitglieder/<nr>/`, Dateiname
  `<datum>__<nr>__Beitragsabrechnung.pdf`, wie `brief_dateiname()`).
- **Zugesagt, noch offen (Nutzer 12/2026, „erst später")**: Briefe im Layout
  des alten Vereins-Serienbriefs nachbauen. Der Nutzer schickt das Muster
  (PDF oder .odt) und das Logo; die **Unterschrift NICHT** an Claude, nur
  geschwärzt – das echte Bild lädt er in der App hoch. Dazu ein Abschnitt
  „Vorstand" unter „Preise & Vereinsdaten" (je Amt ein Feld: 1./2. Vorsitz,
  Kassenwart/in, Schriftführer/in … nach dem echten Briefkopf) und
  Platzhalter wie `{vorsitz_1}` in Briefkopf, Fußzeile, Gruß und Rundmail,
  damit ein Vorstandswechsel nur ein Feld ist. Alte Läufe behalten die
  damaligen Namen/Unterschrift (eingefroren). Ins Repo nur das Layout, keine
  Vereinsdaten. Schrift: Helvetica (≈ Arial); andere nur mit Schriftdatei
  und passender Lizenz.

## Rundmail (seit 1.8.0)

Wunsch des Nutzers 12/2026: Rundmails an einen auswählbaren Kreis, statt
„Supermailer". Seite `rundmail`, Logik `inc/rundmail.php`, Recht `rundmail`
(Rollen Kasse und Verwaltung).
- Tabellen `vv_rundmail` (Entwurf: Betreff, Text, Absender-Name,
  „Antworten an", Auswahl als JSON, Anhang als Base64 in MEDIUMTEXT – die
  App schreibt keine Dateien) und `vv_rundmail_empfaenger` (beim Speichern
  des Entwurfs ermittelt; `aktiv` = angehakt). SQL auf der Seite selbst und
  auf der Einrichtungsseite.
- Auswahl: aktuelle/ehemalige/beide Mitglieder, Status (aus beiden
  Tabellen), „nur mit Pacht", Kinder nur auf Wunsch. **Gleiche Adresse =
  eine Mail** (Paare): `vorname` „Hans und Erika" für den Platzhalter,
  `anzeige` „Hans Beispiel, Erika Muster" für die Liste. Ohne gültige
  Adresse → eigene Liste (Briefpost).
- Ablauf: Entwurf → Empfänger abwählen → Probe an `testadresse` →
  Versand. Ein Schritt arbeitet höchstens `RUNDMAIL_SEKUNDEN_JE_SCHRITT`
  (20 s), `sleep(rundmail_pause)` zwischen zwei Mails, dann lädt die Seite
  per JS mit Countdown neu („Anhalten"-Verweis). Stundengrenze
  `rundmail_je_stunde` über alle Rundmails (`gesendet` der letzten Stunde);
  erreicht → Seite wartet bis zur nächsten freien Minute. `GET_LOCK`
  verhindert doppelten Versand aus zwei Fenstern. 3 Fehler in Folge →
  Halt; Fehlgeschlagene „noch einmal versuchen".
- Nach Versandbeginn nichts mehr änderbar; „Als Vorlage nehmen" (ohne
  Anhang). Verwerfen nur vor dem Versand.
- `Postausgang::senden()` hat seit 1.8.0 `$optionen` (name, antwort_an →
  Reply-To), Anhänge mit Dateiart nach Endung (`dateiart()`, ohne fileinfo),
  Umlaute im Dateinamen umgeschrieben. **Zeilenumbrüche**: vor
  `quoted_printable_encode` auf CRLF bringen – mit bloßem LF wurde der
  ganze Text zu einer Zeile mit `=0A` (betraf auch die Abrechnungsmails).
- Ehrlich gesagt an den Nutzer: Spam-Einstufung hängt vor allem an SPF/DKIM/
  DMARC der Domain bei IONOS und am Versand über deren Server – nicht an der
  Pause. Die Pause schont vor allem die Versandgrenze des Anbieters.
- Test: `rundmail.js` im Notizordner (Stundengrenze 4, kaputt@example.org
  wird vom Testserver abgelehnt). Im Test-Skript keine Mails löschen (rm
  wird geblockt) – neue Dateien gegen eine gemerkte Liste vergleichen.

## Vorführdatenbank „vereinsdemo" (12/2026)

Wunsch des Nutzers: eine Datei zum Einlesen, um dem Vorstand die App mit
erfundenen Daten zu zeigen. `testdaten/vorfuehrung-erzeugen.py` erzeugt SQL,
`bauen.sh` packt es als `vorfuehrdaten.zip` (phpMyAdmin liest Zip direkt;
Download über Pages: …/vereinsverwaltung/vorfuehrdaten.zip).
- Legt die **eigene** Datenbank `vereinsdemo` an (DROP + CREATE aller
  Tabellen: struktur.sql + alle vv_-Tabellen, deren SQL per php aus der App
  geholt wird – passt so immer zur Fassung). `kermel`/`verein` bleiben
  unberührt. Erneutes Einlesen = Vorführung zurückgesetzt.
- 20 Mitglieder (0101–0120) in 11 Haushalten: Familien mit Kindern, Paare
  (eins mit gemeinsamer Adresse, eins unverheiratet), Singles, Ehrenmitglied,
  passiv mit Briefpost, ermäßigt, Jugend, ohne IBAN (Überweisung), neue
  Mitglieder mit Erstlastschrift; ein Ehemaliger. Parzellen A01–A09 mit
  Strom, Bootsplatz, freie Plätze, Fächer, Torsender, Arbeitsstunden voll/
  teilweise/gar nicht, Küchenverkäufe.
- Alles erfunden: example.org, BLZ 12345678 (gültige Prüfziffer, keine
  Bank), Gläubiger-ID der Bundesbank-Beispiel, Verein „Musterhafen",
  Mailversand nicht eingerichtet. Am Ende GRANT für `vereinsansicht` an
  localhost und 127.0.0.1 – fehlt einer der beiden Benutzer, meldet
  phpMyAdmin dort einen Fehler, die Daten sind dann aber schon drin.
- Vorführen mit einer **zweiten App-Kopie** (eigener Ordner im `web`,
  Einrichtung mit Datenbank `vereinsdemo`), damit die echte Einrichtung
  bleibt, wie sie ist.
- **Lehre 1.8.1:** Der Nutzer sah in `vereinsdemo` die echten Mitglieder:
  Im Einrichtungsformular stand `kermel` vorausgefüllt und blieb stehen.
  Seitdem ist das Feld leer (Pflichtfeld, Hinweis „für die Vorführung
  vereinsdemo"). Außerdem teilten sich beide Kopien auf demselben Server
  die Anmeldung (Cookie `vereinsverwaltung`) – jetzt Cookie-Name je Ordner
  (`vv_` + sha1 des App-Ordners; einmaliges Abmelden beim Umstieg). Die
  Fußzeile nennt die Datenbank; `vv_werte.vorfuehrung = 1` (setzt nur die
  Vorführ-SQL) zeigt das gelbe Band „Vorführung – alle Daten erfunden".
- **Arbeitsweise ab 1.8.1 (mit dem Nutzer vereinbart):** neue Fassungen
  erst als `vereinsdemo.zip` (Ordner im Zip heißt `vereinsdemo`) in `web`
  entpacken und dort ausprobieren, danach `vereinsverwaltung.zip` für die
  echte Installation. **Falle:** `vereinsverwaltung.zip` landet immer in
  `web/vereinsverwaltung` – nie für die Vorführung nehmen. `bauen.sh` baut
  beide aus denselben Dateien. Jeder Ordner behält seine eigene
  `einstellungen.php` (nicht im Zip). Braucht eine Fassung neue Tabellen,
  in `kermel` das angezeigte SQL ausführen; `vereinsdemo` bekommt sie durch
  erneutes Einlesen von `vorfuehrdaten.zip`.

## App-Symbol (seit 1.8.2)

Wunsch des Nutzers: ein passendes Symbol, wenn er die App am iPad zum
Home-Bildschirm hinzufügt. **Echte App seit 1.8.3: Sonne mit Strahlen
und „SuN" in Rot auf blauem Himmel** (Nutzer: „Wir segeln ja nicht" – das
Segelboot aus 1.8.2 passte nicht; Farbe der Schrift vom Nutzer gewählt).
Die Vorführung (`ist_vorfuehrung()`) behält das Segelboot (fiktiver Verein
„Musterhafen", vom Nutzer für gut befunden) mit gelbem „DEMO"-Band unten und den Namen „Vereinsdemo" statt „Verein"
(`apple-mobile-web-app-title`) – damit beide auf dem Home-Bildschirm nicht
zu verwechseln sind. PNGs in `symbol/` (180 = apple-touch-icon, 192, 32),
volle Fläche ohne Transparenz (iOS rundet selbst). Neu zeichnen:
`werkzeuge/symbol-zeichnen.py` (SVG) + `werkzeuge/symbol-rendern.js`
(Playwright). `bauen.sh` muss `symbol` mitnehmen. Ein schon angelegtes
Home-Symbol ändert iOS nicht nachträglich – löschen und neu hinzufügen.
