<?php
/* Kasse: Guthaben aller Chips, letzte Buchungen, Artikel. */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$status = (string)($_GET['status'] ?? '');
$suche = trim((string)($_GET['q'] ?? ''));

$alle = abfrage('SELECT * FROM tbl_guthaben');
$gesperrt = [];
foreach (abfrage_still('SELECT token FROM tbl_guthaben_gesperrt') ?? [] as $g) $gesperrt[(string)$g['token']] = true;

// Chip → Mitglied, damit auf das Mitglied verwiesen werden kann
$tokenZuNr = [];
foreach (mitglieder_karte() as $nr => $m) if (trim((string)$m['token']) !== '') $tokenZuNr[(string)$m['token']] = $nr;

$statuswerte = array_values(array_unique(array_filter(array_map(fn($z) => (string)$z['status'], $alle), 'strlen')));
sort($statuswerte);

$liste = array_values(array_filter($alle, fn($z) =>
    ($status === '' || $z['status'] === $status) && passt($suche, [$z['token'], $z['name'], $z['vorname']])));
nach_namen_sortieren($liste);

if (!empty($_GET['csv'])) {
    csv_ausgeben('guthaben', ['Chip', 'Name', 'Vorname', 'Status', 'Guthaben', 'Gesperrt', 'Zuletzt geändert'],
        array_map(fn($z) => [$z['token'], $z['name'], $z['vorname'], $z['status'], zahl($z['guthaben'], 2),
            isset($gesperrt[(string)$z['token']]) ? 'ja' : '', zeitpunkt($z['timestamp'])], $liste));
}

$summe = array_sum(array_map(fn($z) => (float)$z['guthaben'], $liste));
$minus = count(array_filter($liste, fn($z) => (float)$z['guthaben'] < 0));

$produkte = [];
foreach (abfrage_still('SELECT * FROM tbl_produkte ORDER BY sort, produkt') ?? [] as $p) $produkte[(string)$p['produktnr']] = $p;
$buchungen = abfrage_still('SELECT * FROM tbl_umsatz ORDER BY timestamp DESC LIMIT 25') ?? [];
$umsatzSummen = abfrage_still('SELECT * FROM tbl_umsatz_summen ORDER BY summe DESC') ?? [];
$namen = [];
foreach ($alle as $z) $namen[(string)$z['token']] = trim($z['name'] . ', ' . $z['vorname'], ', ');

echo listenkopf('Kasse & Guthaben', count($liste) . ' Chips', [csv_knopf(['seite' => 'kasse', 'status' => $status, 'q' => $suche])]);
?>
<div class="kennzahlen">
  <div><span class="leise">Guthaben zusammen</span><b><?= euro($summe) ?></b></div>
  <?php if ($minus): ?><div class="offen"><span class="leise">im Minus</span><b><?= $minus ?></b></div><?php endif; ?>
  <?php if ($gesperrt): ?><div><span class="leise">gesperrte Chips</span><b><?= count($gesperrt) ?></b></div><?php endif; ?>
</div>

<form class="filter" method="get">
  <input type="hidden" name="seite" value="kasse">
  <input type="search" name="q" value="<?= e($suche) ?>" placeholder="Name oder Chip" aria-label="Suchen">
  <select name="status" onchange="this.form.submit()" aria-label="Status">
    <option value="">Alle</option>
    <?php foreach ($statuswerte as $s): ?><option<?= $s === $status ? ' selected' : '' ?>><?= e($s) ?></option><?php endforeach; ?>
  </select>
  <button type="submit" class="knopf">Suchen</button>
</form>

<div class="tabellenrahmen">
<table class="liste">
  <thead><tr><th>Name</th><th>Status</th><th>Chip</th><th class="zahl">Guthaben</th><th class="breit">Zuletzt geändert</th></tr></thead>
  <tbody>
  <?php foreach ($liste as $z):
      $nr = $tokenZuNr[(string)$z['token']] ?? null;
      $name = '<b>' . e($z['name']) . '</b>' . ($z['vorname'] !== '' && $z['vorname'] !== null ? ', ' . e($z['vorname']) : ''); ?>
    <tr>
      <td><?= $nr !== null ? '<a href="' . e(url(['seite' => 'mitglied', 'nr' => $nr])) . '">' . $name . '</a>' : $name ?></td>
      <td><?= e($z['status']) ?></td>
      <td><?= e($z['token']) ?><?= isset($gesperrt[(string)$z['token']]) ? ' <span class="etikett warnung">gesperrt</span>' : '' ?></td>
      <td class="zahl<?= (float)$z['guthaben'] < 0 ? ' rot' : '' ?>"><b><?= euro($z['guthaben']) ?></b></td>
      <td class="breit leise"><?= e(zeitpunkt($z['timestamp'])) ?></td>
    </tr>
  <?php endforeach; ?>
  <?php if (!$liste): ?><tr><td colspan="5" class="leise">Keine Treffer.</td></tr><?php endif; ?>
  </tbody>
</table>
</div>

<?php if ($buchungen): ?>
<section class="karte">
  <h2>Letzte Buchungen</h2>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th>Zeitpunkt</th><th>Wer</th><th>Artikel</th><th class="zahl">Preis</th></tr></thead>
    <tbody>
    <?php foreach ($buchungen as $b): ?>
      <tr><td><?= e(zeitpunkt($b['timestamp'])) ?></td><td><?= e($namen[(string)$b['token']] ?? $b['token']) ?></td>
        <td><?= e($b['anzahl']) ?> × <?= e($produkte[(string)$b['produktnr']]['produkt'] ?? $b['produktnr']) ?></td>
        <td class="zahl"><?= euro($b['preis']) ?></td></tr>
    <?php endforeach; ?>
    </tbody>
  </table></div>
</section>
<?php endif; ?>

<div class="raster">
<?php if ($umsatzSummen): ?>
<section class="karte">
  <h2>Verkauf je Artikel</h2>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th>Artikel</th><th class="zahl">Anzahl</th><th class="zahl">Summe</th></tr></thead>
    <tbody>
    <?php foreach ($umsatzSummen as $u): ?>
      <tr><td><?= e($produkte[(string)$u['produktnr']]['produkt'] ?? $u['produktnr']) ?></td>
        <td class="zahl"><?= e($u['anzahl']) ?></td><td class="zahl"><?= euro($u['summe']) ?></td></tr>
    <?php endforeach; ?>
    </tbody>
    <tfoot><tr><th>Gesamt</th><th class="zahl"><?= e(array_sum(array_column($umsatzSummen, 'anzahl'))) ?></th>
      <th class="zahl"><?= euro(array_sum(array_map(fn($u) => (float)$u['summe'], $umsatzSummen))) ?></th></tr></tfoot>
  </table></div>
</section>
<?php endif; ?>

<?php if ($produkte): ?>
<section class="karte">
  <h2>Preisliste</h2>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th>Artikel</th><th class="zahl">Preis</th></tr></thead>
    <tbody>
    <?php foreach ($produkte as $p): ?>
      <tr><td><?= e($p['produkt']) ?></td><td class="zahl"><?= euro($p['preis']) ?></td></tr>
    <?php endforeach; ?>
    </tbody>
  </table></div>
</section>
<?php endif; ?>
</div>
