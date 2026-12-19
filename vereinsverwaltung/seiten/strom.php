<?php
/* Stromzählerliste: Stände, Verbrauch und Betrag je Zähler. */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$suche = trim((string)($_GET['q'] ?? ''));
$alle = abfrage('SELECT * FROM tbl_stromzaehler ORDER BY sort');
$liste = array_values(array_filter($alle, fn($z) =>
    passt($suche, [$z['platznr'], $z['zaehlernr'], $z['mitgliedsnr'], mitglied_name($z['mitgliedsnr'])])));

if (!empty($_GET['csv'])) {
    csv_ausgeben('stromzaehler', ['Platz', 'Zähler-Nr', 'Faktor', 'Stromhaus', 'Mitgliedsnr', 'Mitglied',
        'Stand alt', 'Datum alt', 'Stand neu', 'Datum neu', 'Verbrauch kWh', 'Vorjahr kWh', 'Preis/kWh', 'Betrag'],
        array_map(fn($z) => [$z['platznr'], $z['zaehlernr'], zahl($z['faktor'], 1), $z['stromhaus'], $z['mitgliedsnr'],
            mitglied_name($z['mitgliedsnr']), $z['zaehler_alt'], datum($z['datum_alt']), $z['zaehler_neu'],
            datum($z['datum_neu']), $z['kwh_neu'], $z['kwh_alt'], zahl($z['preis_kWh'], 2), zahl($z['betrag'], 2)], $liste));
}

$kwh = array_sum(array_map(fn($z) => (int)$z['kwh_neu'], $liste));
$kwhAlt = array_sum(array_map(fn($z) => (int)$z['kwh_alt'], $liste));
$betrag = array_sum(array_map(fn($z) => (float)$z['betrag'], $liste));

echo listenkopf('Stromzähler', count($liste) . ' Zähler', [
    darf('aendern') ? '<a class="knopf" href="' . e(url(['seite' => 'ablesung'])) . '">Zählerstände eintragen</a>' : '',
    csv_knopf(['seite' => 'strom', 'q' => $suche])]);
?>
<form class="filter" method="get">
  <input type="hidden" name="seite" value="strom">
  <input type="search" name="q" value="<?= e($suche) ?>" placeholder="Platz, Zähler-Nr., Name …" aria-label="Suchen">
  <button type="submit" class="knopf">Suchen</button>
</form>

<div class="tabellenrahmen">
<table class="liste">
  <thead><tr><th>Platz</th><th>Zähler-Nr.</th><th>Mitglied</th><th class="zahl">Stand alt</th><th class="zahl">Stand neu</th>
    <th class="zahl">Verbrauch</th><th class="zahl breit">Vorjahr</th><th class="zahl breit">Preis/kWh</th><th class="zahl">Betrag</th></tr></thead>
  <tbody>
  <?php foreach ($liste as $z): ?>
    <tr>
      <td><?php if (darf('aendern')): ?><a href="<?= e(url(['seite' => 'zaehler', 'zaehler' => $z['sort']])) ?>"><b><?= e($z['platznr']) ?></b></a><?php else: ?><b><?= e($z['platznr']) ?></b><?php endif; ?><?= $z['stromhaus'] !== null && $z['stromhaus'] !== '' ? '<br><span class="leise">Stromhaus ' . e($z['stromhaus']) . '</span>' : '' ?></td>
      <td><?= e($z['zaehlernr']) ?><?= (float)$z['faktor'] != 1.0 ? ' <span class="leise">×' . e(zahl($z['faktor'], 1)) . '</span>' : '' ?></td>
      <td><?= mitglied_verweis($z['mitgliedsnr']) ?></td>
      <td class="zahl"><?= e(zahl($z['zaehler_alt'])) ?><br><span class="leise"><?= e(datum($z['datum_alt'])) ?></span></td>
      <td class="zahl"><?= e(zahl($z['zaehler_neu'])) ?><br><span class="leise"><?= e(datum($z['datum_neu'])) ?></span></td>
      <td class="zahl"><b><?= e(zahl($z['kwh_neu'])) ?></b> kWh</td>
      <td class="zahl breit leise"><?= e(zahl($z['kwh_alt'])) ?> kWh</td>
      <td class="zahl breit"><?= euro($z['preis_kWh']) ?></td>
      <td class="zahl"><?= euro($z['betrag']) ?></td>
    </tr>
  <?php endforeach; ?>
  <?php if (!$liste): ?><tr><td colspan="9" class="leise">Keine Treffer.</td></tr><?php endif; ?>
  </tbody>
  <tfoot><tr><th colspan="5">Summe</th><th class="zahl"><?= e(zahl($kwh)) ?> kWh</th><th class="zahl breit"><?= e(zahl($kwhAlt)) ?> kWh</th><th class="breit"></th><th class="zahl"><?= euro($betrag) ?></th></tr></tfoot>
</table>
</div>
