<?php
/*
 * Zählerstände aller Stromzähler auf einer Seite eintragen.
 * Zwei Arten:
 *  - „neu":       neue Jahresablesung. Der bisherige neue Stand wird zum alten
 *                 Stand, der bisherige Verbrauch zum Vorjahresverbrauch.
 *  - „korrektur": die letzte Ablesung berichtigen; der alte Stand bleibt.
 * Nur Zeilen mit eingetragenem Stand werden gespeichert, alles in einem Rutsch.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$zaehler = abfrage('SELECT * FROM tbl_stromzaehler ORDER BY sort');
$art = (string)($_POST['art'] ?? '');
$datum = (string)($_POST['datum'] ?? date('Y-m-d'));
$staende = is_array($_POST['stand'] ?? null) ? $_POST['stand'] : [];
$fehler = [];
$zeilenFehler = [];

if (speichern_angefragt()) {
    if (!in_array($art, ['neu', 'korrektur'], true)) $fehler[] = 'Bitte oben wählen, ob es eine neue Ablesung oder eine Korrektur ist.';
    $d = als_datum($datum);
    if (!$d) $fehler[] = 'Bitte ein gültiges Ablesedatum angeben.';

    $aenderungen = [];
    foreach ($zaehler as $z) {
        $eingabe = trim(str_replace(['.', ' '], '', (string)($staende[$z['sort']] ?? '')));
        if ($eingabe === '') continue;
        if (!preg_match('/^\d+$/', $eingabe)) { $zeilenFehler[$z['sort']] = 'keine ganze Zahl'; continue; }
        $stand = (int)$eingabe;
        $bezug = $art === 'neu' ? (int)$z['zaehler_neu'] : (int)$z['zaehler_alt'];
        if ($stand < $bezug) { $zeilenFehler[$z['sort']] = 'kleiner als ' . zahl($bezug) . ' – Zähler getauscht? Dann einzeln bearbeiten.'; continue; }

        $neu = $art === 'neu'
            ? ['zaehler_alt' => (int)$z['zaehler_neu'], 'datum_alt' => $z['datum_neu'], 'kwh_alt' => (int)$z['kwh_neu']]
            : [];
        $neu['zaehler_neu'] = $stand;
        $neu['datum_neu'] = $d ? $d->format('Y-m-d') : null;
        [$neu['kwh_neu'], $betrag] = strom_berechnen($neu['zaehler_alt'] ?? (int)$z['zaehler_alt'], $stand,
            (float)$z['faktor'], (float)$z['preis_kWh']);
        $neu['betrag'] = number_format($betrag, 2, '.', '');
        $aenderungen[] = [$z, $neu];
    }
    if ($zeilenFehler) $fehler[] = (count($zeilenFehler) === 1 ? 'Bei einem Zähler' : 'Bei ' . count($zeilenFehler) . ' Zählern')
        . ' stimmt die Eingabe nicht (rot markiert). Es wurde noch nichts gespeichert.';
    if (!$fehler && !$aenderungen) $fehler[] = 'Es wurde kein Zählerstand eingetragen.';

    if (!$fehler) {
        try {
            $GLOBALS['protokoll_link'] = ['seite' => 'strom'];
            $anzahl = transaktion(function () use ($aenderungen, $art) {
                $n = 0;
                foreach ($aenderungen as [$z, $neu]) {
                    $n += zeile_aendern('tbl_stromzaehler', ['sort' => $z['sort']], $z, $neu,
                        ($art === 'neu' ? 'Ablesung' : 'Korrektur') . ' Platz ' . $z['platznr']) > 0 ? 1 : 0;
                }
                return $n;
            });
            meldung("$anzahl Zähler gespeichert.");
            weiter(['seite' => 'strom']);
        } catch (mysqli_sql_exception $f) {
            $fehler[] = schreibfehler_text($f);
        }
    }
}

echo listenkopf('Zählerstände eintragen', count($zaehler) . ' Zähler');
foreach ($fehler as $f) echo '<div class="hinweis fehler">' . (str_contains($f, '<pre') ? $f : e($f)) . '</div>';
?>
<form method="post" class="bearbeiten" id="ablesung" novalidate>
  <?= formschutz_feld() ?>
  <section class="karte">
    <fieldset class="arten">
      <legend>Was wird eingetragen?</legend>
      <label class="schalter"><input type="radio" name="art" value="neu"<?= $art === 'neu' ? ' checked' : '' ?>>
        <span><b>Neue Ablesung</b> (z. B. jährlich): der bisherige „Stand neu" wird zum „Stand alt"</span></label>
      <label class="schalter"><input type="radio" name="art" value="korrektur"<?= $art === 'korrektur' ? ' checked' : '' ?>>
        <span><b>Korrektur</b> der letzten Ablesung: „Stand alt" bleibt, nur „Stand neu" wird ersetzt</span></label>
    </fieldset>
    <label style="max-width: 14rem">Abgelesen am<input type="date" name="datum" value="<?= e($datum) ?>"></label>
    <p class="leise">Nur Zähler mit eingetragenem Stand werden gespeichert. Verbrauch und Betrag werden ausgerechnet: (neu − alt) × Faktor × Preis.</p>
  </section>

  <div class="tabellenrahmen">
  <table class="liste ablesung">
    <thead><tr><th>Platz</th><th>Zähler</th><th>Mitglied</th><th class="zahl">Stand alt</th><th class="zahl">Stand neu bisher</th>
      <th>Neuer Stand</th><th class="zahl">Verbrauch</th></tr></thead>
    <tbody>
    <?php foreach ($zaehler as $z): $fz = $zeilenFehler[$z['sort']] ?? null; ?>
      <tr class="<?= $fz ? 'fehlerzeile' : '' ?>">
        <td><b><?= e($z['platznr']) ?></b></td>
        <td><?= e($z['zaehlernr']) ?></td>
        <td><?= e(mitglied_name($z['mitgliedsnr'])) ?></td>
        <td class="zahl"><?= e(zahl($z['zaehler_alt'])) ?><br><span class="leise"><?= e(datum($z['datum_alt'])) ?></span></td>
        <td class="zahl"><?= e(zahl($z['zaehler_neu'])) ?><br><span class="leise"><?= e(datum($z['datum_neu'])) ?></span></td>
        <td><input type="text" inputmode="numeric" name="stand[<?= e($z['sort']) ?>]" value="<?= e($staende[$z['sort']] ?? '') ?>"
             data-alt="<?= e($z['zaehler_alt']) ?>" data-neu="<?= e($z['zaehler_neu']) ?>" data-faktor="<?= e($z['faktor']) ?>"
             data-preis="<?= e($z['preis_kWh']) ?>" class="stand" aria-label="Neuer Stand Platz <?= e($z['platznr']) ?>">
          <?php if ($fz): ?><br><span class="rot"><?= e($fz) ?></span><?php endif; ?></td>
        <td class="zahl"><span class="verbrauch leise"></span></td>
      </tr>
    <?php endforeach; ?>
    </tbody>
  </table>
  </div>
  <div class="aktionen">
    <button type="submit" class="knopf">Alle eingetragenen Stände speichern</button>
    <a class="knopf leicht" href="<?= e(url(['seite' => 'strom'])) ?>">Abbrechen</a>
  </div>
</form>
<script>
// Vorschau je Zeile: Verbrauch und Betrag, sobald ein Stand eingetragen ist
(function () {
  const f = document.getElementById('ablesung');
  const rechnen = () => {
    const art = (f.querySelector('input[name=art]:checked') || {}).value;
    f.querySelectorAll('input.stand').forEach(i => {
      const aus = i.closest('tr').querySelector('.verbrauch');
      const w = i.value.replace(/[\s.]/g, '');
      if (!w || !art) { aus.textContent = ''; return; }
      const bezug = Number(art === 'neu' ? i.dataset.neu : i.dataset.alt);
      const kwh = Math.round((Number(w) - bezug) * (Number(i.dataset.faktor) || 1));
      if (isNaN(kwh)) { aus.textContent = '?'; return; }
      const betrag = Math.round(kwh * Number(i.dataset.preis) * 100) / 100;
      aus.textContent = kwh.toLocaleString('de-DE') + ' kWh · ' + betrag.toLocaleString('de-DE', { minimumFractionDigits: 2 }) + ' €';
      aus.classList.toggle('rot', kwh < 0);
    });
  };
  f.addEventListener('input', rechnen);
  f.addEventListener('change', rechnen);
  rechnen();
})();
</script>
