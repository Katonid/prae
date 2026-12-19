<?php
/* Einen Arbeitsstunden-Eintrag anlegen, ändern oder löschen (tbl_arbeitsstunden). */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$id = (string)($_GET['id'] ?? '');
$eintrag = $id !== '' ? (abfrage('SELECT * FROM tbl_arbeitsstunden WHERE id = ?', [$id])[0] ?? null) : null;
if ($id !== '' && !$eintrag) {
    echo hinweis('Eintrag nicht gefunden – vielleicht schon gelöscht.', 'fehler');
    return;
}
$nr = (string)($eintrag['mitgliedsnr'] ?? ($_GET['nr'] ?? ''));
$name = mitglied_name($nr);
if ($name === '') {
    echo hinweis('Mitglied ' . e($nr) . ' nicht gefunden.', 'fehler');
    return;
}
$zurueck = ['seite' => 'mitglied', 'nr' => $nr];
$beschreibung = fn(array $z) => 'Arbeitsstunden ' . $name . ' (' . $nr . '), ' . datum($z['datum']);

$fehler = [];
$werte = $eintrag ?? ['datum' => date('Y-m-d'), 'von_uhrzeit' => '', 'bis_uhrzeit' => '', 'objekt' => '', 'taetigkeit' => '', 'stunden' => ''];

if (speichern_angefragt()) {
    $GLOBALS['protokoll_link'] = $zurueck;
    try {
        if (($_POST['aktion'] ?? '') === 'loeschen' && $eintrag) {
            ausfuehren('DELETE FROM tbl_arbeitsstunden WHERE id = ? LIMIT 1', [$id]);
            protokollieren('gelöscht', 'tbl_arbeitsstunden', $beschreibung($eintrag), $eintrag, []);
            meldung('Eintrag gelöscht.');
            weiter($zurueck + ['jahr' => substr((string)$eintrag['datum'], 0, 4)], 'arbeitsstunden');
        }

        $datum = eingabe_datum('datum');
        $von = eingabe('von_uhrzeit');
        $bis = eingabe('bis_uhrzeit');
        $stunden = eingabe_zahl('stunden');
        $neu = [
            'datum' => $datum ?: null,
            'von_uhrzeit' => $von === '' ? null : substr($von, 0, 5) . ':00',
            'bis_uhrzeit' => $bis === '' ? null : substr($bis, 0, 5) . ':00',
            'objekt' => eingabe('objekt'),
            'taetigkeit' => eingabe('taetigkeit'),
        ];
        if (!$datum) $fehler[] = 'Bitte ein gültiges Datum angeben.';
        foreach (['von_uhrzeit' => $von, 'bis_uhrzeit' => $bis] as $w) {
            if ($w !== '' && !preg_match('/^([01]\d|2[0-3]):[0-5]\d/', $w)) $fehler[] = 'Uhrzeiten bitte als SS:MM angeben.';
        }
        // Stunden leer gelassen → aus von/bis ausrechnen
        if ($stunden === null && $von !== '' && $bis !== '' && !$fehler) {
            $stunden = (strtotime("2000-01-01 $bis") - strtotime("2000-01-01 $von")) / 3600;
        }
        if ($stunden === null || is_nan($stunden) || $stunden <= 0 || $stunden > 24) {
            $fehler[] = 'Bitte die Stunden angeben (z. B. 2,5) – oder Beginn und Ende, dann wird gerechnet.';
        }
        if (mb_strlen($neu['objekt']) > 30) $fehler[] = '„Objekt" ist zu lang (höchstens 30 Zeichen).';
        if (mb_strlen($neu['taetigkeit']) > 250) $fehler[] = '„Tätigkeit" ist zu lang (höchstens 250 Zeichen).';
        $neu['stunden'] = $stunden === null || is_nan($stunden) ? null : number_format($stunden, 2, '.', '');

        if (!$fehler) {
            if ($eintrag) {
                $anzahl = zeile_aendern('tbl_arbeitsstunden', ['id' => $id], $eintrag, $neu, $beschreibung($eintrag));
                meldung($anzahl ? 'Eintrag gespeichert.' : 'Nichts geändert.', $anzahl ? 'ok' : 'info');
            } else {
                $neu['mitgliedsnr'] = $nr;
                $spalten = array_keys($neu);
                ausfuehren('INSERT INTO tbl_arbeitsstunden (`' . implode('`, `', $spalten) . '`) VALUES ('
                    . implode(', ', array_fill(0, count($spalten), '?')) . ')', array_values($neu));
                protokollieren('neu', 'tbl_arbeitsstunden', $beschreibung($neu), [], $neu + ['id' => db()->insert_id]);
                meldung(stunden($neu['stunden']) . ' Stunden eingetragen.');
            }
            weiter($zurueck + ['jahr' => substr((string)$neu['datum'], 0, 4)], 'arbeitsstunden');
        }
    } catch (mysqli_sql_exception $f) {
        $fehler[] = schreibfehler_text($f);
    }
    foreach (['datum', 'von_uhrzeit', 'bis_uhrzeit', 'objekt', 'taetigkeit', 'stunden'] as $k) $werte[$k] = eingabe($k);
}
$post = $_SERVER['REQUEST_METHOD'] === 'POST';
$objekte = array_column(abfrage_still('SELECT DISTINCT objekt FROM tbl_arbeitsstunden WHERE objekt <> "" ORDER BY objekt') ?? [], 'objekt');
?>
<div class="mitgliedkopf">
  <h1><?= $eintrag ? 'Arbeitsstunden ändern' : 'Arbeitsstunden eintragen' ?></h1>
  <span class="marke-nr"><?= e($name) ?> · Nr. <?= e($nr) ?></span>
</div>
<?php foreach ($fehler as $f) echo '<div class="hinweis fehler">' . (str_contains($f, '<pre') ? $f : e($f)) . '</div>'; ?>

<form method="post" class="bearbeiten karte schmal-links" novalidate>
  <?= formschutz_feld() ?>
  <?= feld('datum', 'Datum', $post ? $werte['datum'] : datum_fuer_eingabe($werte['datum']), 10, 'date') ?>
  <div class="zweispaltig">
    <?= feld('von_uhrzeit', 'Beginn (freiwillig)', substr((string)$werte['von_uhrzeit'], 0, 5), 5, 'time') ?>
    <?= feld('bis_uhrzeit', 'Ende (freiwillig)', substr((string)$werte['bis_uhrzeit'], 0, 5), 5, 'time') ?>
  </div>
  <?= feld('stunden', 'Stunden', $post ? $werte['stunden'] : zahl_fuer_eingabe($werte['stunden']), 6, 'text', 'inputmode="decimal" placeholder="leer = aus Beginn/Ende"') ?>
  <?= feld('objekt', 'Objekt', $werte['objekt'], 30, 'text', 'list="objektliste"') ?>
  <datalist id="objektliste"><?php foreach ($objekte as $o) echo '<option value="' . e($o) . '">'; ?></datalist>
  <?= feld('taetigkeit', 'Tätigkeit', $werte['taetigkeit'], 250) ?>
  <div class="aktionen">
    <button type="submit" name="aktion" value="speichern" class="knopf">Speichern</button>
    <a class="knopf leicht" href="<?= e(url($zurueck)) ?>#arbeitsstunden">Abbrechen</a>
    <?php if ($eintrag): ?>
      <button type="submit" name="aktion" value="loeschen" class="knopf gefahr" formnovalidate
              onclick="return confirm('Diesen Eintrag wirklich löschen?')">Löschen</button>
    <?php endif; ?>
  </div>
</form>
