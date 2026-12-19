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

- **Nur lesend** (Fassung 1.0.x). Änderungen macht der Nutzer weiter in
  phpMyAdmin. Empfohlen ist ein eigener DB-Benutzer `vereinsansicht` mit
  nur `SELECT` auf `kermel.*` (Anleitung steht auf der Einrichtungsseite).
- **Keine Zugangsdaten und keine echten Daten ins Repo** — es ist öffentlich.
  `einstellungen.php` erzeugt die Einrichtungsseite auf der DiskStation
  selbst (steht in `.gitignore`).
- Anmeldung mit EINEM Zugangspasswort (Hash in `einstellungen.php`).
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
- `FASSUNG` in `inc/start.php`, Patch +1.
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
mariadb -e "CREATE USER 'vereinsansicht'@'localhost' IDENTIFIED BY 'testpasswort'; GRANT SELECT ON kermel.* TO 'vereinsansicht'@'localhost'"
php -S 127.0.0.1:8099   # im Ordner vereinsverwaltung/, dann Einrichtung durchklicken
```
