<?php
/* Einen Stromzähler bearbeiten (tbl_stromzaehler, Schlüssel: Spalte „sort"). */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$sort = (string)($_GET['zaehler'] ?? '');
$z = abfrage('SELECT * FROM tbl_stromzaehler WHERE sort = ?', [$sort])[0] ?? null;
if (!$z) {
    echo hinweis('Zähler nicht gefunden.', 'fehler');
    return;
}

$fehler = [];
$werte = $z;
if (speichern_angefragt()) {
    $neu = [
        'platznr' => eingabe('platznr'),
        'zaehlernr' => eingabe('zaehlernr'),
        'mitgliedsnr' => eingabe('mitgliedsnr'),
        'stromhaus' => eingabe('stromhaus') === '' ? null : eingabe('stromhaus'),
    ];
    if ($neu['platznr'] === '' || mb_strlen($neu['platznr']) > 10) $fehler[] = 'Bitte einen Platz angeben (höchstens 10 Zeichen).';
    if (mb_strlen($neu['zaehlernr']) > 10) $fehler[] = 'Die Zählernummer ist zu lang (höchstens 10 Zeichen).';
    if ($neu['stromhaus'] !== null && !preg_match('/^\d+$/', (string)$neu['stromhaus'])) $fehler[] = 'Stromhaus muss eine Zahl sein.';

    $zahlen = [];
    foreach (['zaehler_alt' => 'Stand alt', 'zaehler_neu' => 'Stand neu', 'kwh_alt' => 'Verbrauch Vorjahr'] as $feld => $titel) {
        $w = eingabe_zahl($feld) ?? 0.0;
        if (is_nan($w) || $w < 0 || $w > 99999999 || floor($w) != $w) $fehler[] = "„{$titel}\" muss eine ganze Zahl sein.";
        $zahlen[$feld] = is_nan($w) ? 0 : (int)$w;
    }
    $faktor = eingabe_zahl('faktor') ?? 1.0;
    $preis = eingabe_zahl('preis_kWh') ?? 0.0;
    if (is_nan($faktor) || $faktor <= 0) $fehler[] = 'Der Faktor muss eine Zahl größer 0 sein.';
    if (is_nan($preis) || $preis < 0) $fehler[] = 'Der Preis je kWh ist keine gültige Zahl.';
    foreach (['datum_alt' => 'Datum alt', 'datum_neu' => 'Datum neu'] as $feld => $titel) {
        $d = eingabe_datum($feld);
        if ($d === null) $fehler[] = "„{$titel}\" ist kein gültiges Datum.";
        $neu[$feld] = $d ?: null;
    }
    if (!$fehler && $zahlen['zaehler_neu'] < $zahlen['zaehler_alt']) {
        $fehler[] = 'Der neue Stand ist kleiner als der alte. Wurde der Zähler getauscht? Dann den alten Stand auf den Anfangsstand des neuen Zählers setzen.';
    }
    if ($neu['mitgliedsnr'] !== '' && !isset(mitglieder_karte()[$neu['mitgliedsnr']]) && trim($neu['mitgliedsnr'], '0') !== '') {
        $fehler[] = 'Diese Mitgliedsnummer gibt es nicht.';
    }

    if (!$fehler) {
        $neu += $zahlen + ['faktor' => number_format($faktor, 1, '.', ''), 'preis_kWh' => number_format($preis, 2, '.', '')];
        if (!empty($_POST['berechnen'])) {
            [$neu['kwh_neu'], $betrag] = strom_berechnen($zahlen['zaehler_alt'], $zahlen['zaehler_neu'], $faktor, $preis);
            $neu['betrag'] = number_format($betrag, 2, '.', '');
        }
        try {
            $GLOBALS['protokoll_link'] = ['seite' => 'zaehler', 'zaehler' => $sort];
            $anzahl = zeile_aendern('tbl_stromzaehler', ['sort' => $sort], $z, $neu,
                'Stromzähler Platz ' . $z['platznr'] . ($z['zaehlernr'] ? ' (Nr. ' . $z['zaehlernr'] . ')' : ''));
            meldung($anzahl ? 'Zähler gespeichert.' : 'Nichts geändert.', $anzahl ? 'ok' : 'info');
            weiter(['seite' => 'strom']);
        } catch (mysqli_sql_exception $f) {
            $fehler[] = schreibfehler_text($f);
        }
    }
    foreach ($_POST as $k => $_) $werte[$k] = eingabe((string)$k);
}
$post = $_SERVER['REQUEST_METHOD'] === 'POST';

$auswahl = array_values(mitglieder_karte());
nach_namen_sortieren($auswahl);
$mitglieder = ['' => '– niemand –'];
foreach ($auswahl as $a) $mitglieder[$a['mitgliedsnr']] = $a['name'] . ', ' . $a['vorname'] . ' (' . $a['mitgliedsnr'] . ')';
if ($z['mitgliedsnr'] !== '' && !isset($mitglieder[$z['mitgliedsnr']])) $mitglieder[$z['mitgliedsnr']] = $z['mitgliedsnr'];
?>
<div class="mitgliedkopf"><h1>Stromzähler Platz <?= e($z['platznr']) ?></h1></div>
<?php foreach ($fehler as $f) echo '<div class="hinweis fehler">' . (str_contains($f, '<pre') ? $f : e($f)) . '</div>'; ?>

<form method="post" class="bearbeiten" novalidate id="zaehlerform">
  <?= formschutz_feld() ?>
  <div class="raster">
    <section class="karte">
      <h2>Zähler</h2>
      <div class="zweispaltig"><?= feld('platznr', 'Platz', $werte['platznr'], 10) ?><?= feld('zaehlernr', 'Zähler-Nr.', $werte['zaehlernr'], 10) ?></div>
      <?= auswahl('mitgliedsnr', 'Mitglied', $werte['mitgliedsnr'], $mitglieder) ?>
      <div class="zweispaltig"><?= feld('faktor', 'Faktor', $post ? $werte['faktor'] : zahl_fuer_eingabe($werte['faktor']), 8, 'text', 'inputmode="decimal"') ?>
        <?= feld('stromhaus', 'Stromhaus', $werte['stromhaus'], 2, 'text', 'inputmode="numeric"') ?></div>
      <?= feld('preis_kWh', 'Preis je kWh (€)', $post ? $werte['preis_kWh'] : zahl_fuer_eingabe($werte['preis_kWh']), 8, 'text', 'inputmode="decimal"') ?>
    </section>
    <section class="karte">
      <h2>Stände</h2>
      <div class="zweispaltig"><?= feld('zaehler_alt', 'Stand alt', $werte['zaehler_alt'], 9, 'text', 'inputmode="numeric"') ?>
        <?= feld('datum_alt', 'abgelesen am', $post ? $werte['datum_alt'] : datum_fuer_eingabe($werte['datum_alt']), 10, 'date') ?></div>
      <div class="zweispaltig"><?= feld('zaehler_neu', 'Stand neu', $werte['zaehler_neu'], 9, 'text', 'inputmode="numeric"') ?>
        <?= feld('datum_neu', 'abgelesen am', $post ? $werte['datum_neu'] : datum_fuer_eingabe($werte['datum_neu']), 10, 'date') ?></div>
      <?= feld('kwh_alt', 'Verbrauch Vorjahr (kWh)', $werte['kwh_alt'], 9, 'text', 'inputmode="numeric"') ?>
      <label class="schalter"><input type="checkbox" name="berechnen" value="1"<?= !$post || !empty($_POST['berechnen']) ? ' checked' : '' ?>> Verbrauch und Betrag neu berechnen</label>
      <p class="vorschau" id="vorschau">Bisher: <?= e(zahl($z['kwh_neu'])) ?> kWh · <?= euro($z['betrag']) ?></p>
    </section>
  </div>
  <div class="aktionen">
    <button type="submit" class="knopf">Speichern</button>
    <a class="knopf leicht" href="<?= e(url(['seite' => 'strom'])) ?>">Abbrechen</a>
  </div>
</form>
<script>
// Vorschau: so wird gerechnet, wenn „neu berechnen" angehakt ist
(function () {
  const f = document.getElementById('zaehlerform'), v = document.getElementById('vorschau');
  const zahl = n => {
    let w = String(f.elements[n].value).replace(/\s/g, '');
    if (w.includes(',')) w = w.replace(/\./g, '').replace(',', '.');
    return parseFloat(w) || 0;
  };
  const zeigen = () => {
    if (!f.elements.berechnen.checked) return;
    const kwh = Math.round((zahl('zaehler_neu') - zahl('zaehler_alt')) * (zahl('faktor') || 1));
    const betrag = Math.round(kwh * zahl('preis_kWh') * 100) / 100;
    v.textContent = 'Neu: ' + kwh.toLocaleString('de-DE') + ' kWh · ' + betrag.toLocaleString('de-DE', { minimumFractionDigits: 2 }) + ' €';
  };
  f.addEventListener('input', zeigen);
  zeigen();
})();
</script>
