<?php
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$fehler = '';
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    if (!formschutz_ok()) {
        $fehler = 'Die Seite war zu lange offen. Bitte noch einmal versuchen.';
    } elseif (anmelden_versuchen((string)($_POST['passwort'] ?? ''))) {
        header('Location: ' . ($_SERVER['REQUEST_URI'] ?? './'));
        exit;
    } else {
        $fehler = 'Das Passwort stimmt nicht.';
    }
}

ob_start(); ?>
<div class="karte schmal">
  <h1>Anmelden</h1>
  <?php if ($fehler) echo hinweis(e($fehler), 'fehler'); ?>
  <form method="post">
    <?= formschutz_feld() ?>
    <label>Zugangspasswort
      <input type="password" name="passwort" autocomplete="current-password" autofocus required>
    </label>
    <button type="submit" class="knopf">Anmelden</button>
  </form>
</div>
<?php
seite_ausgeben('Anmelden', (string)ob_get_clean(), '', false);
