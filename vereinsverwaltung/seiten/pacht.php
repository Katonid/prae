<?php
/* Alle Stellplätze mit Belegung, dazu die Pachtabrechnung je Mitglied. */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$belegung = (string)($_GET['belegung'] ?? '');
$suche = trim((string)($_GET['q'] ?? ''));

$alle = abfrage('SELECT * FROM tbl_stellplaetze ORDER BY sort, platznr');
$belegungen = array_values(array_unique(array_filter(array_map(fn($z) => (string)$z['belegung'], $alle), 'strlen')));
sort($belegungen);

$liste = array_values(array_filter($alle, fn($z) =>
    ($belegung === '' || $z['belegung'] === $belegung)
    && passt($suche, [$z['platznr'], $z['terasse'], $z['objekt'], $z['eignung'], $z['mitgliedsnr'],
                      mitglied_name($z['mitgliedsnr']), $z['bemerkung']])));

if (!empty($_GET['csv'])) {
    csv_ausgeben('stellplaetze', ['Platz', 'Terrasse', 'Stand', 'Art', 'Eignung', 'Belegung', 'Mitgliedsnr', 'Mitglied',
        'Jahrespacht', 'Anteil', 'Monate', 'Bemerkung'],
        array_map(fn($z) => [$z['platznr'], $z['terasse'], $z['stand'], $z['objekt'], $z['eignung'], $z['belegung'],
            $z['mitgliedsnr'], mitglied_name($z['mitgliedsnr']), zahl($z['jahrespacht'], 2), zahl($z['anteil_pacht'], 4),
            $z['anteil_monate'], $z['bemerkung']], $liste));
}

$pacht = abfrage_still('SELECT * FROM tbl_pacht') ?? [];
usort($pacht, fn($a, $b) => strcmp(umlaute_weg(mitglied_name($a['mitgliedsnr'])), umlaute_weg(mitglied_name($b['mitgliedsnr']))));

$anzahlBelegt = count(array_filter($alle, fn($z) => $z['belegung'] !== 'frei'));
echo listenkopf('Stellplätze & Pacht', count($alle) . ' Plätze, davon ' . $anzahlBelegt . ' belegt',
    [csv_knopf(['seite' => 'pacht', 'belegung' => $belegung, 'q' => $suche])]);
?>
<form class="filter" method="get">
  <input type="hidden" name="seite" value="pacht">
  <input type="search" name="q" value="<?= e($suche) ?>" placeholder="Platz, Name, Terrasse …" aria-label="Suchen">
  <select name="belegung" onchange="this.form.submit()" aria-label="Belegung">
    <option value="">Alle Plätze</option>
    <?php foreach ($belegungen as $b): ?><option<?= $b === $belegung ? ' selected' : '' ?>><?= e($b) ?></option><?php endforeach; ?>
  </select>
  <button type="submit" class="knopf">Suchen</button>
</form>

<div class="tabellenrahmen">
<table class="liste">
  <thead><tr><th>Platz</th><th>Terrasse</th><th>Art</th><th class="breit">Eignung</th><th>Belegung</th><th>Mitglied</th>
    <th class="zahl">Jahrespacht</th><th class="zahl">Anteil</th><th class="breit">Bemerkung</th></tr></thead>
  <tbody>
  <?php foreach ($liste as $z): ?>
    <tr class="<?= $z['belegung'] === 'frei' ? 'frei' : '' ?>">
      <td><b><?= e($z['platznr']) ?></b></td><td><?= e($z['terasse']) ?></td><td><?= e($z['objekt']) ?></td>
      <td class="breit"><?= e($z['eignung']) ?></td><td><?= e($z['belegung']) ?></td>
      <td><?= mitglied_verweis($z['mitgliedsnr']) ?></td>
      <td class="zahl"><?= euro($z['jahrespacht']) ?></td>
      <td class="zahl"><?= (float)$z['anteil_pacht'] != 1.0 || (int)$z['anteil_monate'] !== 12 ? e(zahl($z['anteil_pacht'], 2)) . ' · ' . e($z['anteil_monate']) . ' Mon.' : '' ?></td>
      <td class="breit"><?= e($z['bemerkung']) ?></td>
    </tr>
  <?php endforeach; ?>
  <?php if (!$liste): ?><tr><td colspan="9" class="leise">Keine Treffer.</td></tr><?php endif; ?>
  </tbody>
</table>
</div>

<?php if ($pacht): ?>
<h2>Pachtabrechnung je Mitglied</h2>
<div class="tabellenrahmen">
<table class="liste">
  <thead><tr><th>Mitglied</th><th>Gepachtet</th><th class="zahl">Gesamt</th></tr></thead>
  <tbody>
  <?php $summe = 0.0;
  foreach ($pacht as $p):
      $summe += (float)$p['gesamt'];
      $teile = [];
      for ($i = 1; $i <= 4; $i++) {
          if (trim((string)$p["platznr_$i"]) === '' && (float)$p["summe_$i"] == 0.0) continue;
          $teile[] = e(trim($p["objekt_$i"] . ' ' . $p["platznr_$i"])) . ' <span class="leise">' . euro($p["summe_$i"]) . '</span>';
      } ?>
    <tr><td><?= mitglied_verweis($p['mitgliedsnr'], true) ?></td><td><?= implode('<br>', $teile) ?></td><td class="zahl"><?= euro($p['gesamt']) ?></td></tr>
  <?php endforeach; ?>
  </tbody>
  <tfoot><tr><th colspan="2">Summe (<?= count($pacht) ?> Mitglieder)</th><th class="zahl"><?= euro($summe) ?></th></tr></tfoot>
</table>
</div>
<?php endif; ?>
