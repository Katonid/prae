<?php
/* Eigenes Passwort ändern – Pflicht nach der Anmeldung mit einem Startpasswort. */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$ich = aktueller_benutzer();
if (!$ich || !$ich['id']) {
    echo listenkopf('Passwort ändern');
    echo hinweis('Noch gibt es keine eigenen Konten – alle nutzen das gemeinsame Passwort. '
        . '<a href="' . e(url(['seite' => 'benutzer'])) . '">Eigene Benutzerkonten einrichten →</a>');
    return;
}
$pflicht = (int)$ich['passwort_neu'] === 1;
$fehler = '';

if (speichern_angefragt()) {
    $alt = (string)($_POST['alt'] ?? '');
    $neu = (string)($_POST['neu'] ?? '');
    if (!password_verify($alt, $ich['passwort_hash'])) {
        sleep(1);
        $fehler = 'Das bisherige Passwort stimmt nicht.';
    } elseif ($neu === $alt) {
        $fehler = 'Bitte ein anderes als das bisherige Passwort wählen.';
    } else {
        $fehler = passwort_fehler($neu, (string)($_POST['neu2'] ?? ''), $ich['benutzername']);
    }
    if ($fehler === '') {
        ausfuehren('UPDATE vv_benutzer SET passwort_hash = ?, passwort_neu = 0 WHERE id = ?',
            [password_hash($neu, PASSWORD_DEFAULT), $ich['id']]);
        protokollieren('geändert', 'vv_benutzer', 'Benutzerkonto ' . $ich['benutzername'], ['passwort' => '(bisheriges)'], ['passwort' => 'selbst geändert']);
        sitzung_fuer(benutzer_laden((int)$ich['id'])); // andere Geräte mit dem alten Passwort sind damit abgemeldet
        meldung('Dein neues Passwort gilt ab sofort.');
        weiter(['seite' => 'mitglieder']);
    }
}

echo listenkopf($pflicht ? 'Willkommen, ' . $ich['anzeigename'] : 'Passwort ändern');
if ($pflicht) {
    echo hinweis('Du bist mit einem Startpasswort angemeldet. Bitte wähle jetzt ein eigenes Passwort – erst danach geht es weiter.');
}
if ($fehler) echo hinweis(e($fehler), 'fehler');
?>
<form method="post" class="karte bearbeiten">
  <?= formschutz_feld() ?>
  <input type="text" name="benutzername" value="<?= e($ich['benutzername']) ?>" autocomplete="username" hidden>
  <div class="zweispaltig">
    <?= feld('alt', $pflicht ? 'Startpasswort' : 'Bisheriges Passwort', '', 200, 'password', 'required autocomplete="current-password"') ?>
    <span></span>
    <?= feld('neu', 'Neues Passwort (mindestens ' . PASSWORT_MINDESTLAENGE . ' Zeichen)', '', 200, 'password', 'required autocomplete="new-password"') ?>
    <?= feld('neu2', 'Neues Passwort wiederholen', '', 200, 'password', 'required autocomplete="new-password"') ?>
  </div>
  <p class="leise">Tipp: Ein langer Satz ist sicherer und leichter zu merken als ein kurzes Wort mit Sonderzeichen, z. B. „Unser Steg hat 42 Liegeplätze".</p>
  <p class="aktionen"><button class="knopf">Passwort speichern</button></p>
</form>
