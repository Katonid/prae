<?php
/*
 * Ersteinrichtung: läuft nur, solange es noch keine einstellungen.php gibt.
 * Prüft die Datenbank-Zugangsdaten und schreibt danach die Datei.
 * Zum Ändern einfach einstellungen.php in der File Station löschen.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$fehler = [];
$werte = [
    'db_benutzer' => trim((string)($_POST['db_benutzer'] ?? 'vereinsansicht')),
    'db_passwort' => (string)($_POST['db_passwort'] ?? ''),
    'db_name' => trim((string)($_POST['db_name'] ?? 'kermel')),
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
                $fehler[] = 'Die Verbindung zur Datenbank klappt, aber die Datei „einstellungen.php" '
                    . 'lässt sich nicht speichern. Der Web-Server darf in den Ordner nicht schreiben – '
                    . 'siehe Hinweis unten.';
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

  <form method="post" autocomplete="off">
    <?= formschutz_feld() ?>
    <fieldset>
      <legend>Datenbank</legend>
      <label>Datenbank-Benutzer
        <input name="db_benutzer" value="<?= e($werte['db_benutzer']) ?>" required autocapitalize="off" autocorrect="off" spellcheck="false">
      </label>
      <label>Passwort dieses Benutzers
        <input type="password" name="db_passwort" value="" autocomplete="new-password">
      </label>
      <label>Datenbank
        <input name="db_name" value="<?= e($werte['db_name']) ?>" required autocapitalize="off" autocorrect="off" spellcheck="false">
      </label>
    </fieldset>
    <fieldset>
      <legend>Zugang zur Vereinsverwaltung</legend>
      <label>Zugangspasswort (mind. 8 Zeichen)
        <input type="password" name="zugang" minlength="8" required autocomplete="new-password">
      </label>
      <label>Zugangspasswort wiederholen
        <input type="password" name="zugang2" minlength="8" required autocomplete="new-password">
      </label>
    </fieldset>
    <button type="submit" class="knopf">Prüfen und speichern</button>
  </form>
</div>

<?php if ($fertigText === 'schreibrecht'): ?>
<div class="karte">
  <h2>Schreibrecht für den Ordner geben</h2>
  <ol>
    <li>DSM öffnen → <b>File Station</b> → Ordner <b>web</b>.</li>
    <li>Den Ordner <b>vereinsverwaltung</b> antippen und halten → <b>Eigenschaften</b> → Reiter <b>Berechtigung</b>.</li>
    <li><b>Erstellen</b> → Benutzer oder Gruppe: <b>http</b> → bei „Schreiben" alles anhaken → <b>Fertig</b> → <b>Speichern</b>.</li>
    <li>Hier die Felder noch einmal ausfüllen und absenden.</li>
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
GRANT SELECT, INSERT, UPDATE, DELETE ON kermel.* TO 'vereinsansicht'@'127.0.0.1';</pre>
  <ol start="3">
    <li>Auf <b>OK</b> tippen. Danach oben bei „Datenbank-Benutzer" <b>vereinsansicht</b> und dieses Passwort eintragen.</li>
  </ol>
</div>
<?php
seite_ausgeben('Einrichtung', (string)ob_get_clean(), '', false);
