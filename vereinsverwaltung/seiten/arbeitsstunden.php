<?php
/* Arbeitsstunden aller Mitglieder für ein Jahr: Soll, geleistet, offen. */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$jahre = array_map(fn($z) => (int)$z['jahr'],
    abfrage('SELECT DISTINCT YEAR(datum) AS jahr FROM tbl_arbeitsstunden WHERE datum IS NOT NULL ORDER BY jahr DESC'));
$jahr = (int)($_GET['jahr'] ?? ($jahre[0] ?? date('Y')));
$nurOffen = !empty($_GET['offen']);
$suche = trim((string)($_GET['q'] ?? ''));

$summen = [];
foreach (abfrage('SELECT mitgliedsnr, SUM(stunden) AS summe, COUNT(*) AS anzahl FROM tbl_arbeitsstunden
                  WHERE YEAR(datum) = ? GROUP BY mitgliedsnr', [$jahr]) as $z) {
    $summen[(string)$z['mitgliedsnr']] = $z;
}

$liste = [];
foreach (abfrage('SELECT mitgliedsnr, name, vorname, status, arbeitspflicht, soll FROM tbl_mitglieder') as $m) {
    $pflicht = ja_nein($m['arbeitspflicht']) !== 'nein';
    $soll = $pflicht ? (float)$m['soll'] : 0.0;
    $ist = (float)($summen[(string)$m['mitgliedsnr']]['summe'] ?? 0);
    $m += ['pflicht' => $pflicht, 'soll_h' => $soll, 'ist' => $ist, 'offen' => max(0.0, $soll - $ist),
           'eintraege' => (int)($summen[(string)$m['mitgliedsnr']]['anzahl'] ?? 0)];
    if ($nurOffen && $m['offen'] <= 0) continue;
    if (!passt($suche, [$m['mitgliedsnr'], $m['name'], $m['vorname']])) continue;
    $liste[] = $m;
}
nach_namen_sortieren($liste);

if (!empty($_GET['csv'])) {
    csv_ausgeben('arbeitsstunden-' . $jahr, ['Nr', 'Name', 'Vorname', 'Status', 'Arbeitspflicht', 'Soll', 'Geleistet', 'Offen', 'Einträge'],
        array_map(fn($m) => [$m['mitgliedsnr'], $m['name'], $m['vorname'], $m['status'], $m['pflicht'] ? 'ja' : 'nein',
            stunden($m['soll_h']), stunden($m['ist']), stunden($m['offen']), $m['eintraege']], $liste));
}

$gesamtIst = array_sum(array_column($liste, 'ist'));
$gesamtOffen = array_sum(array_column($liste, 'offen'));
$mitOffen = count(array_filter($liste, fn($m) => $m['offen'] > 0));

echo listenkopf('Arbeitsstunden ' . $jahr, $mitOffen . ' Mitglieder mit offenen Stunden',
    [csv_knopf(['seite' => 'arbeitsstunden', 'jahr' => $jahr, 'offen' => $nurOffen ? 1 : '', 'q' => $suche])]);
?>
<form class="filter" method="get">
  <input type="hidden" name="seite" value="arbeitsstunden">
  <select name="jahr" onchange="this.form.submit()" aria-label="Jahr">
    <?php foreach ($jahre ?: [$jahr] as $j): ?><option<?= $j === $jahr ? ' selected' : '' ?>><?= $j ?></option><?php endforeach; ?>
  </select>
  <input type="search" name="q" value="<?= e($suche) ?>" placeholder="Name oder Nr." aria-label="Suchen">
  <label class="schalter"><input type="checkbox" name="offen" value="1"<?= $nurOffen ? ' checked' : '' ?> onchange="this.form.submit()"> nur offene</label>
  <button type="submit" class="knopf">Anzeigen</button>
</form>

<div class="kennzahlen">
  <div><span class="leise">Geleistet</span><b><?= e(stunden($gesamtIst)) ?> Std.</b></div>
  <div class="<?= $gesamtOffen > 0 ? 'offen' : 'erfuellt' ?>"><span class="leise">Noch offen</span><b><?= e(stunden($gesamtOffen)) ?> Std.</b></div>
</div>

<div class="tabellenrahmen">
<table class="liste">
  <thead><tr><th>Nr</th><th>Name</th><th class="zahl">Soll</th><th class="zahl">Geleistet</th><th class="zahl">Offen</th><th>Stand</th></tr></thead>
  <tbody>
  <?php foreach ($liste as $m):
      $anteil = $m['soll_h'] > 0 ? min(1, $m['ist'] / $m['soll_h']) : 1; ?>
    <tr class="<?= $m['pflicht'] ? '' : 'frei' ?>">
      <td class="zahl"><?= e($m['mitgliedsnr']) ?></td>
      <td><a href="<?= e(url(['seite' => 'mitglied', 'nr' => $m['mitgliedsnr'], 'jahr' => $jahr])) ?>#arbeitsstunden"><b><?= e($m['name']) ?></b>, <?= e($m['vorname']) ?></a></td>
      <td class="zahl"><?= $m['pflicht'] ? e(stunden($m['soll_h'])) : '<span class="leise">keine Pflicht</span>' ?></td>
      <td class="zahl"><?= e(stunden($m['ist'])) ?></td>
      <td class="zahl"><?= $m['offen'] > 0 ? '<b class="rot">' . e(stunden($m['offen'])) . '</b>' : '' ?></td>
      <td><?php if ($m['pflicht']): ?><span class="balken" title="<?= round($anteil * 100) ?> %"><span style="width: <?= round($anteil * 100) ?>%"></span></span><?php endif; ?></td>
    </tr>
  <?php endforeach; ?>
  <?php if (!$liste): ?><tr><td colspan="6" class="leise">Keine Treffer.</td></tr><?php endif; ?>
  </tbody>
</table>
</div>
<p class="leise">Soll und Arbeitspflicht stammen aus der Mitgliedertabelle, die geleisteten Stunden aus den Einträgen des gewählten Jahres.</p>
