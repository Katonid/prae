<?php
/* Gesamtliste der Mitglieder mit Suche, Status-Filter und CSV-Ausgabe. */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$suche = trim((string)($_GET['q'] ?? ''));
$status = (string)($_GET['status'] ?? '');
$ehemalige = !empty($_GET['ehemalige']);
$sortierung = ($_GET['sort'] ?? '') === 'nr' ? 'nr' : 'name';

$tabelle = $ehemalige ? 'tbl_mitglieder_ehemalig' : 'tbl_mitglieder';
$alle = abfrage("SELECT mitgliedsnr, token, anrede, name, vorname, geburtstag, adresse, plz, ort,
                        telefon, mobil, email, status, eintritt, austritt, pacht, arbeitspflicht
                 FROM `$tabelle`");

$statuswerte = array_values(array_unique(array_filter(array_map(fn($z) => (string)$z['status'], $alle), 'strlen')));
sort($statuswerte);

$liste = array_values(array_filter($alle, fn($z) =>
    ($status === '' || $z['status'] === $status)
    && passt($suche, [$z['mitgliedsnr'], $z['name'], $z['vorname'], $z['ort'], $z['adresse'],
                      $z['telefon'], $z['mobil'], $z['email'], $z['token']])));

if ($sortierung === 'nr') {
    usort($liste, fn($a, $b) => strnatcmp((string)$a['mitgliedsnr'], (string)$b['mitgliedsnr']));
} else {
    nach_namen_sortieren($liste);
}

if (!empty($_GET['csv'])) {
    csv_ausgeben($ehemalige ? 'ehemalige-mitglieder' : 'mitglieder',
        ['Nr', 'Anrede', 'Name', 'Vorname', 'Adresse', 'PLZ', 'Ort', 'Telefon', 'Mobil', 'E-Mail',
         'Geburtstag', 'Eintritt', 'Austritt', 'Status', 'Pacht', 'Arbeitspflicht'],
        array_map(fn($z) => [$z['mitgliedsnr'], $z['anrede'], $z['name'], $z['vorname'], $z['adresse'],
            $z['plz'], $z['ort'], $z['telefon'], $z['mobil'], $z['email'], datum($z['geburtstag']),
            datum($z['eintritt']), datum($z['austritt']), $z['status'], ja_nein($z['pacht']),
            ja_nein($z['arbeitspflicht'])], $liste));
}

$parameter = ['seite' => 'mitglieder', 'q' => $suche, 'status' => $status,
              'ehemalige' => $ehemalige ? 1 : '', 'sort' => $sortierung === 'nr' ? 'nr' : ''];

echo listenkopf($ehemalige ? 'Ehemalige Mitglieder' : 'Mitglieder',
    count($liste) . ' von ' . count($alle), [csv_knopf($parameter)]);
?>
<form class="filter" method="get">
  <input type="hidden" name="seite" value="mitglieder">
  <input type="search" name="q" value="<?= e($suche) ?>" placeholder="Name, Nr., Ort, Telefon …" aria-label="Suchen">
  <select name="status" aria-label="Status" onchange="this.form.submit()">
    <option value="">Alle Status</option>
    <?php foreach ($statuswerte as $s): ?>
      <option<?= $s === $status ? ' selected' : '' ?>><?= e($s) ?></option>
    <?php endforeach; ?>
  </select>
  <select name="sort" aria-label="Sortierung" onchange="this.form.submit()">
    <option value="">nach Name</option>
    <option value="nr"<?= $sortierung === 'nr' ? ' selected' : '' ?>>nach Mitgliedsnummer</option>
  </select>
  <label class="schalter"><input type="checkbox" name="ehemalige" value="1"<?= $ehemalige ? ' checked' : '' ?> onchange="this.form.submit()"> Ehemalige</label>
  <button type="submit" class="knopf">Suchen</button>
  <?php if ($suche !== '' || $status !== ''): ?><a class="knopf leicht" href="<?= e(url(['seite' => 'mitglieder', 'ehemalige' => $ehemalige ? 1 : ''])) ?>">Zurücksetzen</a><?php endif; ?>
</form>

<div class="tabellenrahmen">
<table class="liste">
  <thead><tr>
    <th>Nr</th><th>Name</th><th class="breit">Anschrift</th><th>Telefon</th><th class="breit">E-Mail</th>
    <th>Status</th><th>Eintritt</th>
  </tr></thead>
  <tbody>
  <?php foreach ($liste as $z):
      $ziel = url(['seite' => 'mitglied', 'nr' => $z['mitgliedsnr'], 'ehemalig' => $ehemalige ? 1 : '']); ?>
    <tr>
      <td class="zahl"><?= e($z['mitgliedsnr']) ?></td>
      <td><a href="<?= e($ziel) ?>"><b><?= e($z['name']) ?></b>, <?= e($z['vorname']) ?></a></td>
      <td class="breit"><?= e($z['adresse']) ?><?= $z['ort'] ? ', ' . e(trim($z['plz'] . ' ' . $z['ort'])) : '' ?></td>
      <td><?= e($z['mobil'] ?: $z['telefon']) ?></td>
      <td class="breit"><?php if ($z['email']): ?><a href="mailto:<?= e($z['email']) ?>"><?= e($z['email']) ?></a><?php endif; ?></td>
      <td><?= e($z['status']) ?></td>
      <td><?= e(datum($z['eintritt'])) ?></td>
    </tr>
  <?php endforeach; ?>
  <?php if (!$liste): ?><tr><td colspan="7" class="leise">Keine Treffer.</td></tr><?php endif; ?>
  </tbody>
</table>
</div>
