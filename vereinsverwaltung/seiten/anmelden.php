<?php
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$fehler = '';
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    if (!formschutz_ok()) {
        $fehler = 'Die Seite war zu lange offen. Bitte noch einmal versuchen.';
    } elseif (($fehler = anmelden_versuchen((string)($_POST['benutzername'] ?? ''), (string)($_POST['passwort'] ?? ''), !empty($_POST['bleiben']))) === '') {
        header('Location: ' . ($_SERVER['REQUEST_URI'] ?? './'));
        exit;
    }
}

ob_start(); ?>
<div class="karte schmal">
  <h1>Anmelden</h1>
  <?php if ($fehler) echo hinweis(e($fehler), 'fehler'); ?>
  <form method="post">
    <?= formschutz_feld() ?>
    <?php if (konten_aktiv()): ?>
    <label>Benutzername
      <input type="text" name="benutzername" value="<?= e((string)($_POST['benutzername'] ?? '')) ?>" autocomplete="username"
             autocapitalize="none" autocorrect="off" spellcheck="false" autofocus required>
    </label>
    <label>Passwort
      <input type="password" name="passwort" autocomplete="current-password" required>
    </label>
    <?php else: ?>
    <?php /* Unsichtbarer Name für den Passwort-Manager: so speichert und schlägt das
       iPad das Zugangspasswort unter „Verein"/„Vereinsdemo" vor – nicht das
       Datenbank-Passwort aus der Einrichtung (1.8.4). */ ?>
    <input type="text" name="benutzername" value="<?= e(app_kurzname()) ?>" autocomplete="username" hidden>
    <label>Zugangspasswort
      <input type="password" name="passwort" autocomplete="current-password" autofocus required>
    </label>
    <?php endif; ?>
    <label class="schalter bleiben"><input type="checkbox" name="bleiben" value="1"<?= ($_SERVER['REQUEST_METHOD'] !== 'POST' || !empty($_POST['bleiben'])) ? ' checked' : '' ?>>
      Auf diesem Gerät angemeldet bleiben (<?= BLEIBEN_TAGE ?> Tage)</label>
    <p class="klein leise">Nur auf eigenen Geräten. „Abmelden" beendet es.</p>
    <button type="submit" class="knopf">Anmelden</button>
  </form>
</div>
<?php
seite_ausgeben('Anmelden', (string)ob_get_clean(), '', false);
