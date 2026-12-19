<?php
/* Stammdaten eines Mitglieds bearbeiten (tbl_mitglieder). */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$nr = (string)($_GET['nr'] ?? '');
$m = abfrage('SELECT * FROM tbl_mitglieder WHERE mitgliedsnr = ?', [$nr])[0] ?? null;
if (!$m) {
    echo hinweis('Mitglied ' . e($nr) . ' nicht gefunden.', 'fehler');
    return;
}

/** Textfelder: Spalte => [Titel, höchste Länge] – Längen wie in der Datenbank. */
$textfelder = [
    'anrede' => ['Anrede', 30], 'briefanrede' => ['Briefanrede', 50],
    'name' => ['Name', 100], 'vorname' => ['Vorname', 100],
    'personenstand' => ['Personenstand', 30], 'beruf' => ['Beruf', 50],
    'partner_vorname' => ['Vorname Partner/in', 100], 'partner_name' => ['Name Partner/in', 100],
    'adresse' => ['Straße und Hausnummer', 100], 'plz' => ['PLZ', 5], 'ort' => ['Ort', 100],
    'telefon' => ['Telefon', 20], 'mobil' => ['Mobil', 20], 'email' => ['E-Mail', 100],
    'status' => ['Status', 50],
    'inhaber_vorname' => ['Vorname Kontoinhaber', 100], 'inhaber_name' => ['Name Kontoinhaber', 100],
    'iban' => ['IBAN', 22], 'bic' => ['BIC', 20], 'mandat' => ['Mandatsreferenz', 35],
];
$jaNeinFelder = ['arbeitspflicht' => 'Arbeitspflicht', 'pacht' => 'Pacht', 'erstlastschrift' => 'Erstlastschrift'];
$datumsTextFelder = ['eintritt' => 'Eintritt', 'austritt' => 'Austritt', 'ausgestellt' => 'Mandat ausgestellt am'];

$fehler = [];
$werte = $m; // was im Formular steht

if (speichern_angefragt()) {
    $neu = [];
    foreach ($textfelder as $feld => [$titel, $laenge]) {
        $w = eingabe($feld);
        if ($feld === 'iban' || $feld === 'bic') {
            $w = strtoupper(preg_replace('/\s+/', '', $w));
            if ($w === strtoupper(preg_replace('/\s+/', '', (string)$m[$feld]))) $w = (string)$m[$feld];
        }
        if (mb_strlen($w) > $laenge) $fehler[] = "„{$titel}\" ist zu lang (höchstens $laenge Zeichen).";
        $neu[$feld] = $w;
    }
    if ($neu['name'] === '') $fehler[] = 'Der Name darf nicht leer sein.';
    // Nur prüfen, was geändert wurde – alte, unpassende Einträge sollen das Speichern nicht blockieren.
    $neuGetippt = fn(string $f) => !gleich($m[$f], $neu[$f]) && $neu[$f] !== '';
    if ($neuGetippt('plz') && !preg_match('/^\d{5}$/', $neu['plz'])) $fehler[] = 'Die PLZ muss aus 5 Ziffern bestehen.';
    if ($neuGetippt('email') && !filter_var($neu['email'], FILTER_VALIDATE_EMAIL)) $fehler[] = 'Die E-Mail-Adresse sieht nicht richtig aus.';
    if ($neuGetippt('iban') && !iban_gueltig($neu['iban'])) $fehler[] = 'Die IBAN ist nicht gültig (Prüfziffer stimmt nicht).';

    $geb = eingabe_datum('geburtstag');
    if ($geb === null) $fehler[] = 'Der Geburtstag ist kein gültiges Datum.';
    $neu['geburtstag'] = $geb === '' ? null : $geb;

    foreach ($datumsTextFelder as $feld => $titel) {
        $d = eingabe_datum($feld);
        if ($d === null) { $fehler[] = "„{$titel}\" ist kein gültiges Datum."; $neu[$feld] = eingabe($feld); continue; }
        $neu[$feld] = datum_wie_vorher($d, $m[$feld]);
    }

    foreach ($jaNeinFelder as $feld => $titel) {
        $w = eingabe($feld) === 'nein' ? 'nein' : 'ja';
        // gleiche Bedeutung → alten Wert unverändert lassen (z. B. „'ja'" mit Hochkommas)
        $neu[$feld] = ja_nein($m[$feld]) === $w ? $m[$feld] : $w;
    }

    $soll = eingabe_zahl('soll');
    if ($soll !== null && (is_nan($soll) || $soll < 0 || $soll > 999)) $fehler[] = 'Die Soll-Stunden sind keine gültige Zahl.';
    $neu['soll'] = $soll === null || is_nan($soll) ? null : number_format($soll, 2, '.', '');

    $neu['bemerkungen'] = trim((string)($_POST['bemerkungen'] ?? ''));

    // Hat jemand anders die Daten inzwischen geändert?
    $jetzt = abfrage('SELECT timestamp FROM tbl_mitglieder WHERE mitgliedsnr = ?', [$nr])[0]['timestamp'] ?? '';
    if ($jetzt !== (string)($_POST['stand'] ?? '')) {
        $fehler[] = 'Die Daten wurden inzwischen an anderer Stelle geändert. Bitte die Seite neu laden und noch einmal eintragen.';
    }

    if (!$fehler) {
        try {
            $GLOBALS['protokoll_link'] = ['seite' => 'mitglied', 'nr' => $nr];
            $anzahl = zeile_aendern('tbl_mitglieder', ['mitgliedsnr' => $nr], $m, $neu,
                'Mitglied ' . $nr . ' (' . trim($m['vorname'] . ' ' . $m['name']) . ')');
            meldung($anzahl ? "Gespeichert – $anzahl " . ($anzahl === 1 ? 'Angabe' : 'Angaben') . ' geändert.' : 'Nichts geändert.', $anzahl ? 'ok' : 'info');
            weiter(['seite' => 'mitglied', 'nr' => $nr]);
        } catch (mysqli_sql_exception $f) {
            $fehler[] = schreibfehler_text($f);
        }
    }
    $werte = array_merge($m, $neu, ['geburtstag' => eingabe('geburtstag')]);
    foreach ($datumsTextFelder as $feld => $_) $werte[$feld] = eingabe($feld);
    $werte['soll'] = eingabe('soll');
}

$statuswerte = array_column(abfrage('SELECT DISTINCT status FROM tbl_mitglieder WHERE status <> "" ORDER BY status'), 'status');
$t = fn(string $feld, string $zusatz = '') => feld($feld, $textfelder[$feld][0], $werte[$feld], $textfelder[$feld][1],
    in_array($feld, ['email'], true) ? 'email' : (in_array($feld, ['telefon', 'mobil'], true) ? 'tel' : 'text'), $zusatz);
$jn = fn(string $feld) => auswahl($feld, $jaNeinFelder[$feld], ja_nein($werte[$feld]) === 'nein' ? 'nein' : 'ja', ['ja' => 'ja', 'nein' => 'nein']);
$dt = fn(string $feld, string $titel) => feld($feld, $titel, $_SERVER['REQUEST_METHOD'] === 'POST' ? $werte[$feld] : datum_fuer_eingabe($werte[$feld]), 10, 'date');
?>
<div class="mitgliedkopf">
  <h1><?= e(trim($m['vorname'] . ' ' . $m['name'])) ?> bearbeiten</h1>
  <span class="marke-nr">Nr. <?= e($nr) ?></span>
</div>
<?php foreach ($fehler as $f) echo '<div class="hinweis fehler">' . (str_contains($f, '<pre') ? $f : e($f)) . '</div>'; ?>

<form method="post" class="bearbeiten" novalidate>
  <?= formschutz_feld() ?>
  <input type="hidden" name="stand" value="<?= e($m['timestamp']) ?>">
  <div class="raster">
    <section class="karte">
      <h2>Persönliches</h2>
      <div class="zweispaltig"><?= $t('anrede') ?><?= $t('briefanrede') ?></div>
      <div class="zweispaltig"><?= $t('vorname', 'required') ?><?= $t('name', 'required') ?></div>
      <?= $dt('geburtstag', 'Geburtstag') ?>
      <div class="zweispaltig"><?= $t('personenstand') ?><?= $t('beruf') ?></div>
      <div class="zweispaltig"><?= $t('partner_vorname') ?><?= $t('partner_name') ?></div>
    </section>
    <section class="karte">
      <h2>Kontakt</h2>
      <?= $t('adresse') ?>
      <div class="plz-ort"><?= $t('plz', 'inputmode="numeric" pattern="\d{5}"') ?><?= $t('ort') ?></div>
      <div class="zweispaltig"><?= $t('telefon') ?><?= $t('mobil') ?></div>
      <?= $t('email', 'autocapitalize="off"') ?>
    </section>
    <section class="karte">
      <h2>Mitgliedschaft</h2>
      <?= $t('status', 'list="statusliste"') ?>
      <datalist id="statusliste"><?php foreach ($statuswerte as $s) echo '<option value="' . e($s) . '">'; ?></datalist>
      <div class="zweispaltig"><?= $dt('eintritt', 'Eintritt') ?><?= $dt('austritt', 'Austritt') ?></div>
      <div class="zweispaltig"><?= $jn('arbeitspflicht') ?><?= feld('soll', 'Soll-Stunden', $_SERVER['REQUEST_METHOD'] === 'POST' ? $werte['soll'] : zahl_fuer_eingabe($werte['soll']), 8, 'text', 'inputmode="decimal"') ?></div>
      <?= $jn('pacht') ?>
      <p class="leise">Chip (Token): <?= e($m['token'] ?: '–') ?> – wird in der Kasse vergeben und ist hier nicht änderbar.</p>
    </section>
    <section class="karte">
      <h2>Bankverbindung</h2>
      <div class="zweispaltig"><?= $t('inhaber_vorname') ?><?= $t('inhaber_name') ?></div>
      <?= $t('iban', 'autocapitalize="characters" spellcheck="false"') ?>
      <?= $t('bic', 'autocapitalize="characters" spellcheck="false"') ?>
      <div class="zweispaltig"><?= $t('mandat') ?><?= $dt('ausgestellt', 'Mandat ausgestellt am') ?></div>
      <?= $jn('erstlastschrift') ?>
    </section>
  </div>
  <section class="karte">
    <h2>Bemerkungen</h2>
    <textarea name="bemerkungen" rows="4"><?= e($werte['bemerkungen']) ?></textarea>
  </section>
  <div class="aktionen">
    <button type="submit" class="knopf">Speichern</button>
    <a class="knopf leicht" href="<?= e(url(['seite' => 'mitglied', 'nr' => $nr])) ?>">Abbrechen</a>
  </div>
</form>
