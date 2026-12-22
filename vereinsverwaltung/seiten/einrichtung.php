<?php
/*
 * Ersteinrichtung: läuft nur, solange es noch keine einstellungen.php gibt.
 * Prüft die Datenbank-Zugangsdaten und schreibt danach die Datei.
 * Zum Ändern einfach einstellungen.php in der File Station löschen.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

// Einstellungsdatei als echter Download vom Server (Safari auf dem iPad
// ignoriert eingebettete data:-Downloads, Lehre 1.1.3).
if (isset($_GET['einstellungsdatei'])) {
    $entwurf = (string)($_SESSION['einstellungen_entwurf'] ?? '');
    if ($entwurf === '') {
        header('Location: ./');
        exit;
    }
    while (ob_get_level() > 0) ob_end_clean();
    header('Content-Type: application/octet-stream');
    header('Content-Disposition: attachment; filename="einstellungen.php"');
    header('Content-Length: ' . strlen($entwurf));
    header('Cache-Control: no-store');
    echo $entwurf;
    exit;
}

$fehler = [];
$werte = [
    'db_benutzer' => trim((string)($_POST['db_benutzer'] ?? 'vereinsansicht')),
    'db_passwort' => (string)($_POST['db_passwort'] ?? ''),
    'db_name' => trim((string)($_POST['db_name'] ?? '')),
];
$fertigText = null;

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $zugang = (string)($_POST['zugang'] ?? '');
    if (!formschutz_ok()) $fehler[] = 'Die Seite war zu lange offen. Bitte noch einmal absenden.';
    if ($werte['db_benutzer'] === '' || $werte['db_name'] === '') $fehler[] = 'Bitte Datenbank-Benutzer und Datenbank angeben.';
    if (mb_strlen($zugang) < 8) $fehler[] = 'Das Zugangspasswort braucht mindestens 8 Zeichen.';
    if ($zugang !== (string)($_POST['zugang2'] ?? '')) $fehler[] = 'Die beiden Zugangspasswörter stimmen nicht überein.';

    if (!$fehler) {
        try {
            [$db, $weg] = db_verbinden($werte['db_benutzer'], $werte['db_passwort'], $werte['db_name']);
            $db->query('SELECT COUNT(*) FROM tbl_mitglieder')->free();
            $inhalt = "<?php\n// Erzeugt von der Einrichtung am " . date('d.m.Y H:i') . ".\n"
                . "// Zum Neu-Einrichten diese Datei löschen und die Seite neu laden.\n"
                . 'return ' . var_export($werte + [
                    'db_weg' => $weg,
                    'zugang_hash' => password_hash($zugang, PASSWORD_DEFAULT),
                ], true) . ";\n";
            if (@file_put_contents(EINSTELLUNGEN_DATEI, $inhalt, LOCK_EX) === false) {
                $_SESSION['einstellungen_entwurf'] = $inhalt;
                $fertigText = 'schreibrecht';
            } else {
                @chmod(EINSTELLUNGEN_DATEI, 0640);
                session_regenerate_id(true);
                $_SESSION['angemeldet'] = true;
                header('Location: ./');
                exit;
            }
        } catch (Throwable $f) {
            $fehler[] = $f instanceof DatenbankFehler || $f instanceof mysqli_sql_exception
                ? DatenbankFehler::erklaeren($f)
                : $f->getMessage();
        }
    }
}

ob_start(); ?>
<div class="karte">
  <h1>Einrichtung</h1>
  <p>Diese Seite erscheint nur einmal. Danach meldest du dich mit dem Zugangspasswort an.</p>

  <?php foreach ($fehler as $f) echo hinweis(e($f), 'fehler'); ?>
  <?php if (!class_exists('mysqli')) echo hinweis('In der Web Station ist die PHP-Erweiterung <b>mysqli</b> nicht eingeschaltet. '
      . 'Web Station → Skriptsprachen-Einstellungen → PHP-Profil bearbeiten → Erweiterungen → „mysqli" anhaken.', 'fehler'); ?>

  <?php if ($fertigText !== 'schreibrecht'): ?>
  <form method="post" autocomplete="off">
    <?= formschutz_feld() ?>
    <fieldset>
      <legend>Datenbank</legend>
      <label>Datenbank-Benutzer
        <input name="db_benutzer" value="<?= e($werte['db_benutzer']) ?>" required autocomplete="off" autocapitalize="off" autocorrect="off" spellcheck="false">
      </label>
      <label>Passwort dieses Benutzers
        <?php /* Bewusst kein type="password": sonst bot der Passwort-Manager des iPads
           dieses Datenbank-Passwort später bei jeder Anmeldung an (1.8.4). */ ?>
        <input type="text" class="verdeckt" name="db_passwort" value="" autocomplete="off" autocapitalize="off" autocorrect="off" spellcheck="false" data-1p-ignore data-lpignore="true">
      </label>
      <label>Datenbank
        <input name="db_name" value="<?= e($werte['db_name']) ?>" required autocapitalize="off" autocorrect="off" spellcheck="false">
        <span class="klein leise">Der Name, wie er in phpMyAdmin links in der Liste steht – für die Vorführung <b>vereinsdemo</b>.</span>
      </label>
    </fieldset>
    <fieldset>
      <legend>Zugang zur Vereinsverwaltung</legend>
      <input type="text" name="zugang_name" id="zugang-name" value="Verein" autocomplete="username" hidden>
      <label>Zugangspasswort (mind. 8 Zeichen)
        <input type="password" name="zugang" minlength="8" required autocomplete="new-password">
      </label>
      <label>Zugangspasswort wiederholen
        <input type="password" name="zugang2" minlength="8" required autocomplete="new-password">
      </label>
    </fieldset>
    <button type="submit" class="knopf">Prüfen und speichern</button>
  </form>
  <script>
  // Name für den Passwort-Manager passend zur Datenbank (Vorführung → „Vereinsdemo")
  (function () {
    var db = document.querySelector('input[name=db_name]'), n = document.getElementById('zugang-name');
    if (!db || !n) return;
    var f = function () { n.value = /demo/i.test(db.value) ? 'Vereinsdemo' : 'Verein'; };
    db.addEventListener('input', f); f();
  })();
  </script>
  <?php endif; ?>
</div>

<?php if ($fertigText === 'schreibrecht'): ?>
<div class="karte">
  <h2>Fast geschafft – Datei selbst ablegen</h2>
  <p class="hinweis ok">Die Verbindung zur Datenbank klappt. Nur darf der Web-Server die Einstellungsdatei nicht
     selbst in den Ordner schreiben. Das ist nicht schlimm – du legst sie einfach selbst ab:</p>
  <ol>
    <li><a class="knopf" href="?einstellungsdatei=1">Einstellungsdatei herunterladen</a>
        <br><span class="leise">Safari fragt kurz nach – „Laden" tippen. Die Datei landet in der Dateien-App unter
        „Downloads" und heißt <b>einstellungen.php</b>.</span></li>
    <li>DSM → <b>File Station</b> → Ordner <b>web</b> → Ordner <b>vereinsverwaltung</b> öffnen.</li>
    <li><b>Hochladen</b> → <b>Hochladen – Überspringen</b> → die Datei <b>einstellungen.php</b> aus „Downloads" wählen.</li>
    <li>Diese Seite neu laden – jetzt erscheint die Anmeldung mit deinem Zugangspasswort.</li>
    <li>Danach die Datei in der Dateien-App unter „Downloads" löschen (sie enthält das Datenbank-Passwort).</li>
  </ol>
</div>
<?php endif; ?>

<div class="karte">
  <h2>Noch keinen Datenbank-Benutzer?</h2>
  <p>Am sichersten ist ein eigener Benutzer, der nur Daten lesen und ändern darf – aber keine Tabellen anlegen oder löschen. So geht's in phpMyAdmin:</p>
  <ol>
    <li>phpMyAdmin öffnen, oben auf den Reiter <b>SQL</b> tippen (nicht in einer Datenbank, sondern auf der Startseite).</li>
    <li>Diesen Text hineinkopieren und <b>dein-passwort</b> an beiden Stellen durch ein eigenes Passwort ersetzen:</li>
  </ol>
  <pre class="code">CREATE USER 'vereinsansicht'@'localhost' IDENTIFIED BY 'dein-passwort';
CREATE USER 'vereinsansicht'@'127.0.0.1' IDENTIFIED BY 'dein-passwort';
GRANT SELECT, INSERT, UPDATE, DELETE ON kermel.* TO 'vereinsansicht'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON kermel.* TO 'vereinsansicht'@'127.0.0.1';
CREATE TABLE IF NOT EXISTS kermel.vv_aenderungen (
  id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  zeit DATETIME NOT NULL,
  eintrag MEDIUMTEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE IF NOT EXISTS kermel.vv_koordinaten (
  schluessel CHAR(40) NOT NULL PRIMARY KEY,
  adresse VARCHAR(255) NOT NULL,
  breite DECIMAL(9,6) NULL,
  laenge DECIMAL(9,6) NULL,
  zeit DATETIME NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE IF NOT EXISTS kermel.vv_benutzer (
  id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  benutzername VARCHAR(30) NOT NULL UNIQUE,
  anzeigename VARCHAR(100) NOT NULL,
  rolle VARCHAR(20) NOT NULL,
  passwort_hash VARCHAR(255) NOT NULL,
  passwort_neu TINYINT(1) NOT NULL DEFAULT 1,
  aktiv TINYINT(1) NOT NULL DEFAULT 1,
  fehlversuche INT NOT NULL DEFAULT 0,
  gesperrt_bis DATETIME NULL,
  letzte_anmeldung DATETIME NULL,
  angelegt DATETIME NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE IF NOT EXISTS kermel.vv_werte (
  schluessel VARCHAR(150) NOT NULL PRIMARY KEY,
  wert MEDIUMTEXT NOT NULL,
  geaendert DATETIME NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE IF NOT EXISTS kermel.vv_abrechnung (
  id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  art VARCHAR(20) NOT NULL,
  jahr INT NOT NULL,
  briefdatum DATE NOT NULL,
  abbuchung DATE NOT NULL,
  angelegt DATETIME NOT NULL,
  angelegt_von VARCHAR(150) NOT NULL DEFAULT '',
  daten MEDIUMTEXT NOT NULL,
  probe_gesendet DATETIME NULL,
  sepa_erstellt DATETIME NULL,
  erst_erledigt DATETIME NULL,
  verworfen DATETIME NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE IF NOT EXISTS kermel.vv_abrechnung_posten (
  id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
  lauf INT NOT NULL,
  mitgliedsnr VARCHAR(10) NOT NULL,
  summe DECIMAL(10,2) NOT NULL,
  versand VARCHAR(10) NOT NULL,
  mail_gesendet DATETIME NULL,
  mail_fehler VARCHAR(255) NULL,
  daten MEDIUMTEXT NOT NULL,
  INDEX (lauf)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
<?= e(str_replace(einstellungen()['db_name'] ?? 'kermel', 'kermel', rundmail_tabellen_sql())) ?></pre>
  <ol start="3">
    <li>Auf <b>OK</b> tippen. Danach oben bei „Datenbank-Benutzer" <b>vereinsansicht</b> und dieses Passwort eintragen.</li>
  </ol>
</div>
<?php
seite_ausgeben('Einrichtung', (string)ob_get_clean(), '', false);
