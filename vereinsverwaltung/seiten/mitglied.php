<?php
/* Alles über ein Mitglied auf einer Seite. */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

$nr = (string)($_GET['nr'] ?? '');
$ehemalig = !empty($_GET['ehemalig']);
$tabelle = $ehemalig ? 'tbl_mitglieder_ehemalig' : 'tbl_mitglieder';
$m = abfrage("SELECT * FROM `$tabelle` WHERE mitgliedsnr = ?", [$nr])[0] ?? null;

// Auswahlliste aller Mitglieder (zum schnellen Wechseln)
$auswahl = array_values(mitglieder_karte());
nach_namen_sortieren($auswahl);
?>
<form class="filter" method="get">
  <input type="hidden" name="seite" value="mitglied">
  <select name="nr" onchange="this.form.submit()" aria-label="Mitglied wählen" class="gross">
    <option value="">– Mitglied wählen –</option>
    <?php foreach ($auswahl as $a): ?>
      <option value="<?= e($a['mitgliedsnr']) ?>"<?= (string)$a['mitgliedsnr'] === $nr && !$ehemalig ? ' selected' : '' ?>>
        <?= e($a['name'] . ', ' . $a['vorname'] . ' (' . $a['mitgliedsnr'] . ')') ?></option>
    <?php endforeach; ?>
  </select>
  <noscript><button class="knopf">Anzeigen</button></noscript>
  <a class="knopf leicht" href="<?= e(url(['seite' => 'mitglieder', 'ehemalige' => $ehemalig ? 1 : ''])) ?>">Zur Liste</a>
  <button type="button" class="knopf leicht" onclick="window.print()">Drucken</button>
</form>
<?php
if (!$m) {
    echo $nr === '' ? hinweis('Bitte oben ein Mitglied auswählen.') : hinweis('Mitglied ' . e($nr) . ' nicht gefunden.', 'fehler');
    return;
}

$alter = jahre_seit($m['geburtstag']);
$jahre = jahre_seit($m['eintritt']);
$token = trim((string)$m['token']);
?>
<div class="mitgliedkopf">
  <h1><?= e(trim($m['vorname'] . ' ' . $m['name'])) ?></h1>
  <span class="marke-nr">Nr. <?= e($m['mitgliedsnr']) ?></span>
  <?php if ($m['status']): ?><span class="etikett"><?= e($m['status']) ?></span><?php endif; ?>
  <?php if ($ehemalig): ?><span class="etikett warnung">ehemalig</span><?php endif; ?>
  <?php if (!$ehemalig && darf('aendern')): ?><a class="knopf" href="<?= e(url(['seite' => 'mitglied_bearbeiten', 'nr' => $nr])) ?>">Bearbeiten</a><?php endif; ?>
  <?php if (!$ehemalig && trim((string)$m['plz']) !== ''): ?><a class="knopf leicht" href="<?= e(url(['seite' => 'karte', 'nr' => $nr])) ?>">Auf der Karte</a><?php endif; ?>
</div>

<div class="raster">
  <section class="karte">
    <h2>Persönliches</h2>
    <?= felder([
        'Anrede' => e($m['anrede']),
        'Briefanrede' => e($m['briefanrede']),
        'Geburtstag' => e(datum($m['geburtstag'])) . ($alter !== null ? ' <span class="leise">(' . $alter . ' Jahre)</span>' : ''),
        'Personenstand' => e($m['personenstand']),
        'Beruf' => e($m['beruf']),
        'Partner/in' => e(trim($m['partner_vorname'] . ' ' . $m['partner_name'])),
    ]) ?>
  </section>

  <section class="karte">
    <h2>Kontakt</h2>
    <?= felder([
        'Anschrift' => e($m['adresse']) . ($m['ort'] ? '<br>' . e(trim($m['plz'] . ' ' . $m['ort'])) : ''),
        'Telefon' => $m['telefon'] ? '<a href="tel:' . e(preg_replace('/[^\d+]/', '', $m['telefon'])) . '">' . e($m['telefon']) . '</a>' : '',
        'Mobil' => $m['mobil'] ? '<a href="tel:' . e(preg_replace('/[^\d+]/', '', $m['mobil'])) . '">' . e($m['mobil']) . '</a>' : '',
        'E-Mail' => $m['email'] ? '<a href="mailto:' . e($m['email']) . '">' . e($m['email']) . '</a>' : '',
    ]) ?>
  </section>

  <section class="karte">
    <h2>Mitgliedschaft</h2>
    <?= felder([
        'Status' => e($m['status']),
        'Eintritt' => e(datum($m['eintritt'])) . ($jahre !== null ? ' <span class="leise">(seit ' . $jahre . ' Jahren)</span>' : ''),
        'Austritt' => e(datum($m['austritt'])),
        'Pacht' => e(ja_nein($m['pacht'])),
        'Arbeitspflicht' => e(ja_nein($m['arbeitspflicht'])),
        'Soll-Stunden' => e(stunden($m['soll'])),
        'Chip (Token)' => darf('kasse') ? e($token) : null,
    ]) ?>
  </section>

  <?php if (darf('bank')): ?>
  <section class="karte">
    <h2>Bankverbindung</h2>
    <?php
    $iban = trim((string)$m['iban']);
    $ibanHtml = '';
    if ($iban !== '') {
        $kurz = substr($iban, 0, 4) . ' •••• •••• ' . substr($iban, -4);
        $ibanHtml = '<details class="verdeckt"><summary>' . e($kurz) . ' <span class="leise">(antippen)</span></summary>'
            . '<span class="iban">' . e(iban_format($iban)) . '</span></details>';
    }
    echo felder([
        'Kontoinhaber' => e(trim($m['inhaber_vorname'] . ' ' . $m['inhaber_name'])),
        'IBAN' => $ibanHtml,
        'BIC' => e($m['bic']),
        'Mandat' => e($m['mandat']),
        'Mandat vom' => e(datum($m['ausgestellt'])),
        'Erstlastschrift' => e(ja_nein($m['erstlastschrift'])),
    ]);
    ?>
  </section>
  <?php endif; ?>
</div>

<?php if (trim((string)$m['bemerkungen']) !== ''): ?>
<section class="karte">
  <h2>Bemerkungen</h2>
  <p class="vorformatiert"><?= e($m['bemerkungen']) ?></p>
</section>
<?php endif; ?>

<?php
if ($ehemalig) {
    echo hinweis('Für ehemalige Mitglieder werden nur die Stammdaten angezeigt.');
    return;
}

/* ---------- Stellplätze und Pacht ---------- */
$plaetze = abfrage_still('SELECT * FROM tbl_stellplaetze WHERE mitgliedsnr = ? ORDER BY sort, platznr', [$nr]) ?? [];
$pacht = abfrage_still('SELECT * FROM tbl_pacht WHERE mitgliedsnr = ?', [$nr])[0] ?? null;
?>
<section class="karte">
  <h2>Stellplätze &amp; Pacht</h2>
  <?php if (!$plaetze && !$pacht): ?>
    <p class="leise">Kein Stellplatz gepachtet.</p>
  <?php endif; ?>
  <?php if ($plaetze): ?>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th>Platz</th><th>Terrasse</th><th>Art</th><th>Eignung</th><th class="zahl">Jahrespacht</th><th class="zahl">Anteil</th><th class="zahl">Monate</th><th>Bemerkung</th></tr></thead>
    <tbody>
    <?php foreach ($plaetze as $p): ?>
      <tr><td><b><?= e($p['platznr']) ?></b></td><td><?= e($p['terasse']) ?></td><td><?= e($p['objekt']) ?></td>
        <td><?= e($p['eignung']) ?></td><td class="zahl"><?= euro($p['jahrespacht']) ?></td>
        <td class="zahl"><?= e(zahl($p['anteil_pacht'], 2)) ?></td><td class="zahl"><?= e($p['anteil_monate']) ?></td>
        <td><?= e($p['bemerkung']) ?></td></tr>
    <?php endforeach; ?>
    </tbody>
  </table></div>
  <?php endif; ?>
  <?php if ($pacht): ?>
  <h3>Pachtabrechnung</h3>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th>Art</th><th>Platz</th><th class="zahl">Pacht</th><th class="zahl">Faktor</th><th class="zahl">Monate</th><th class="zahl">Summe</th></tr></thead>
    <tbody>
    <?php for ($i = 1; $i <= 4; $i++):
        if (trim((string)$pacht["objekt_$i"]) === '' && trim((string)$pacht["platznr_$i"]) === '' && (float)$pacht["summe_$i"] == 0.0) continue; ?>
      <tr><td><?= e($pacht["objekt_$i"]) ?></td><td><?= e($pacht["platznr_$i"]) ?></td>
        <td class="zahl"><?= euro($pacht["pacht_$i"]) ?></td><td class="zahl"><?= e(zahl($pacht["faktor_$i"], 4)) ?></td>
        <td class="zahl"><?= e($pacht["monate_$i"]) ?></td><td class="zahl"><?= euro($pacht["summe_$i"]) ?></td></tr>
    <?php endfor; ?>
    </tbody>
    <tfoot><tr><th colspan="5">Gesamt</th><th class="zahl"><?= euro($pacht['gesamt']) ?></th></tr></tfoot>
  </table></div>
  <?php endif; ?>
</section>

<?php
/* ---------- Strom ---------- */
$zaehler = abfrage_still('SELECT * FROM tbl_stromzaehler WHERE mitgliedsnr = ? ORDER BY sort', [$nr]) ?? [];
$stromSumme = array_sum(array_map(fn($z) => (float)$z['betrag'], $zaehler));
?>
<section class="karte">
  <h2>Stromzähler</h2>
  <?php if (!$zaehler): ?>
    <p class="leise">Kein Stromzähler zugeordnet.</p>
  <?php else: ?>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th>Platz</th><th>Zähler-Nr.</th><th class="zahl">Stand alt</th><th class="zahl">Stand neu</th>
      <th class="zahl">Verbrauch</th><th class="zahl">Vorjahr</th><th class="zahl">Preis/kWh</th><th class="zahl">Betrag</th></tr></thead>
    <tbody>
    <?php foreach ($zaehler as $z): ?>
      <tr><td><b><?= e($z['platznr']) ?></b></td><td><?= e($z['zaehlernr']) ?><?= (float)$z['faktor'] != 1.0 ? ' <span class="leise">×' . e(zahl($z['faktor'], 1)) . '</span>' : '' ?></td>
        <td class="zahl"><?= e(zahl($z['zaehler_alt'])) ?><br><span class="leise"><?= e(datum($z['datum_alt'])) ?></span></td>
        <td class="zahl"><?= e(zahl($z['zaehler_neu'])) ?><br><span class="leise"><?= e(datum($z['datum_neu'])) ?></span></td>
        <td class="zahl"><?= e(zahl($z['kwh_neu'])) ?> kWh</td><td class="zahl leise"><?= e(zahl($z['kwh_alt'])) ?> kWh</td>
        <td class="zahl"><?= euro($z['preis_kWh']) ?></td><td class="zahl"><?= euro($z['betrag']) ?>
          <?php if (darf('aendern')): ?><br><a class="leise" href="<?= e(url(['seite' => 'zaehler', 'zaehler' => $z['sort']])) ?>">bearbeiten</a><?php endif; ?></td></tr>
    <?php endforeach; ?>
    </tbody>
    <?php if (count($zaehler) > 1): ?><tfoot><tr><th colspan="7">Summe</th><th class="zahl"><?= euro($stromSumme) ?></th></tr></tfoot><?php endif; ?>
  </table></div>
  <?php endif; ?>
</section>

<?php
/* ---------- Arbeitsstunden ---------- */
$jahre_liste = abfrage_still('SELECT YEAR(datum) AS jahr, SUM(stunden) AS summe, COUNT(*) AS anzahl
                              FROM tbl_arbeitsstunden WHERE mitgliedsnr = ? AND datum IS NOT NULL
                              GROUP BY YEAR(datum) ORDER BY jahr DESC', [$nr]) ?? [];
$jahr = (int)($_GET['jahr'] ?? ($jahre_liste[0]['jahr'] ?? date('Y')));
$eintraege = abfrage_still('SELECT * FROM tbl_arbeitsstunden WHERE mitgliedsnr = ? AND YEAR(datum) = ?
                            ORDER BY datum, von_uhrzeit', [$nr, $jahr]) ?? [];
$abrechnung = abfrage_still('SELECT * FROM tbl_arbeitsstunden_abrechnung WHERE mitgliedsnr = ?', [$nr])[0] ?? null;
$geleistet = array_sum(array_map(fn($z) => (float)$z['stunden'], $eintraege));
$soll = (float)($m['soll'] ?? 0);
$pflicht = ja_nein($m['arbeitspflicht']) !== 'nein';
?>
<section class="karte" id="arbeitsstunden">
  <div class="kartenkopf"><h2>Arbeitsstunden</h2>
    <?php if (darf('aendern')): ?><a class="knopf" href="<?= e(url(['seite' => 'arbeitsstunde', 'nr' => $nr])) ?>">+ Stunden eintragen</a><?php endif; ?></div>
  <?php if ($jahre_liste): ?>
  <p class="jahre">
    <?php foreach ($jahre_liste as $j): ?>
      <a class="knopf <?= (int)$j['jahr'] === $jahr ? '' : 'leicht' ?>" href="<?= e(url(['seite' => 'mitglied', 'nr' => $nr, 'jahr' => $j['jahr']])) ?>#arbeitsstunden"><?= e($j['jahr']) ?></a>
    <?php endforeach; ?>
  </p>
  <?php endif; ?>
  <div class="kennzahlen">
    <div><span class="leise">Soll <?= $jahr ?></span><b><?= $pflicht ? e(stunden($soll)) . ' Std.' : 'keine Pflicht' ?></b></div>
    <div><span class="leise">Geleistet <?= $jahr ?></span><b><?= e(stunden($geleistet)) ?> Std.</b></div>
    <?php if ($pflicht): $offen = $soll - $geleistet; ?>
      <div class="<?= $offen > 0 ? 'offen' : 'erfuellt' ?>"><span class="leise"><?= $offen > 0 ? 'Fehlen noch' : 'Erfüllt' ?></span>
        <b><?= $offen > 0 ? e(stunden($offen)) . ' Std.' : '✓' . ($offen < 0 ? ' (+' . e(stunden(-$offen)) . ')' : '') ?></b></div>
    <?php endif; ?>
  </div>
  <?php if ($eintraege): ?>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th>Datum</th><th>Zeit</th><th>Objekt</th><th>Tätigkeit</th><th class="zahl">Stunden</th><th></th></tr></thead>
    <tbody>
    <?php foreach ($eintraege as $a): ?>
      <tr><td><?= e(datum($a['datum'])) ?></td>
        <td><?= e(substr((string)$a['von_uhrzeit'], 0, 5)) ?><?= $a['bis_uhrzeit'] ? '–' . e(substr((string)$a['bis_uhrzeit'], 0, 5)) : '' ?></td>
        <td><?= e($a['objekt']) ?></td><td><?= e($a['taetigkeit']) ?></td><td class="zahl"><?= e(stunden($a['stunden'])) ?></td>
        <td><?php if (darf('aendern')): ?><a href="<?= e(url(['seite' => 'arbeitsstunde', 'id' => $a['id']])) ?>">ändern</a><?php endif; ?></td></tr>
    <?php endforeach; ?>
    </tbody>
  </table></div>
  <?php else: ?>
    <p class="leise">Für <?= $jahr ?> sind keine Arbeitsstunden eingetragen.</p>
  <?php endif; ?>
  <?php if ($abrechnung): ?>
    <h3>Letzte Abrechnung</h3>
    <?= felder([
        'Soll' => e(stunden($abrechnung['soll'])) . ' Std.',
        'Geleistet' => e(stunden($abrechnung['stunden'])) . ' Std.',
        'Übertrag' => e(stunden($abrechnung['uebertrag'])) . ' Std.',
        'Differenz' => e(stunden($abrechnung['differenz'])) . ' Std.',
        'Betrag' => euro($abrechnung['summe']),
    ]) ?>
  <?php endif; ?>
</section>

<?php
/* ---------- Kasse ---------- */
if (darf('kasse')):
$guthaben = $token !== '' ? (abfrage_still('SELECT * FROM tbl_guthaben WHERE token = ?', [$token])[0] ?? null) : null;
$gesperrt = $token !== '' ? (bool)(abfrage_still('SELECT token FROM tbl_guthaben_gesperrt WHERE token = ?', [$token]) ?? []) : false;
$kaeufe = $token !== '' ? (abfrage_still('SELECT anzahl, produktnr, preis, timestamp FROM tbl_umsatz WHERE token = ?
                                          ORDER BY timestamp DESC LIMIT 30', [$token]) ?? []) : [];
$produkte = [];
foreach (abfrage_still('SELECT produktnr, produkt FROM tbl_produkte') ?? [] as $p) $produkte[(string)$p['produktnr']] = $p['produkt'];
?>
<section class="karte">
  <h2>Kasse (Chip-Konto)</h2>
  <?php if ($token === ''): ?>
    <p class="leise">Diesem Mitglied ist kein Chip zugeordnet.</p>
  <?php else: ?>
    <div class="kennzahlen">
      <div class="<?= $guthaben && (float)$guthaben['guthaben'] < 0 ? 'offen' : '' ?>"><span class="leise">Guthaben</span>
        <b><?= $guthaben ? euro($guthaben['guthaben']) : '–' ?></b></div>
      <div><span class="leise">Chip</span><b><?= e($token) ?></b></div>
      <?php if ($gesperrt): ?><div class="offen"><span class="leise">Chip</span><b>gesperrt</b></div><?php endif; ?>
    </div>
    <?php if ($guthaben && $guthaben['timestamp']): ?><p class="leise">Zuletzt geändert: <?= e(zeitpunkt($guthaben['timestamp'])) ?></p><?php endif; ?>
    <?php if ($kaeufe): ?>
    <h3>Letzte Käufe</h3>
    <div class="tabellenrahmen"><table class="liste">
      <thead><tr><th>Zeitpunkt</th><th class="zahl">Anzahl</th><th>Artikel</th><th class="zahl">Preis</th></tr></thead>
      <tbody>
      <?php foreach ($kaeufe as $k): ?>
        <tr><td><?= e(zeitpunkt($k['timestamp'])) ?></td><td class="zahl"><?= e($k['anzahl']) ?></td>
          <td><?= e($produkte[(string)$k['produktnr']] ?? $k['produktnr']) ?></td><td class="zahl"><?= euro($k['preis']) ?></td></tr>
      <?php endforeach; ?>
      </tbody>
    </table></div>
    <?php else: ?>
      <p class="leise">Keine Käufe gespeichert.</p>
    <?php endif; ?>
  <?php endif; ?>
</section>
<?php endif; ?>

<?php
/* ---------- Fächer, Torsender, Beiträge, Prüfungen ---------- */
$schliessfach = abfrage_still('SELECT * FROM tbl_schliessfaecher WHERE mitgliedsnr = ?', [$nr]) ?? [];
$liegenfach = abfrage_still('SELECT * FROM tbl_liegenfaecher WHERE mitgliedsnr = ?', [$nr]) ?? [];
$torsender = abfrage_still('SELECT * FROM tbl_torsender WHERE mitgliedsnr = ?', [$nr]) ?? [];
$beitrag = abfrage_still('SELECT * FROM tbl_beitraege WHERE mitgliedsnr = ?', [$nr])[0] ?? null;
$feuer = abfrage_still('SELECT * FROM tbl_feuerloescher WHERE mitgliedsnr = ? ORDER BY sort', [$nr]) ?? [];
$gas = abfrage_still('SELECT * FROM tbl_gaspruefung WHERE mitgliedsnr = ? ORDER BY sort', [$nr]) ?? [];

$kuendigung = fn($z) => trim((string)$z['kuendigung']) !== '' ? ' <span class="leise">(gekündigt ' . e(datum($z['kuendigung'])) . ')</span>' : '';
?>
<div class="raster">
  <section class="karte">
    <h2>Fächer &amp; Torsender</h2>
    <?= felder([
        'Schließfach' => implode('<br>', array_map(fn($s) => 'Nr. ' . e($s['sfachnr'])
            . ($s['schluesselnr'] ? ' · Schlüssel ' . e($s['schluesselnr']) : '') . $kuendigung($s), $schliessfach)),
        'Liegenfach' => implode('<br>', array_map(fn($l) => e($l['huette']) . ' · Fach ' . e($l['lfachnr']) . $kuendigung($l), $liegenfach)),
        'Torsender' => implode('<br>', array_map(fn($t) => 'Nr. ' . e($t['snr']) . $kuendigung($t), $torsender)),
    ]) ?>
  </section>

  <section class="karte">
    <h2>Beiträge</h2>
    <?= $beitrag ? felder([
        'Mitgliedsbeitrag' => euro($beitrag['beitrag']),
        'Schließfach' => (float)$beitrag['schliessfach'] ? euro($beitrag['schliessfach']) : '',
        'Liegenfach' => (float)$beitrag['liegenfach'] ? euro($beitrag['liegenfach']) : '',
        'Torsender' => (float)$beitrag['torsender'] ? euro($beitrag['torsender']) : '',
        'Summe' => '<b>' . euro($beitrag['summe']) . '</b>',
    ]) : '<p class="leise">Keine Beitragsangaben.</p>' ?>
  </section>

  <?php if ($feuer || $gas): ?>
  <section class="karte">
    <h2>Prüfungen</h2>
    <?= felder([
        'Feuerlöscher' => implode('<br>', array_map(fn($f) => 'Platz ' . e($f['platznr']) . ': vorhanden ' . e(ja_nein($f['feuerloescher']))
            . ', geprüft ' . e(ja_nein($f['fl_pruefung'])) . ($f['datum'] && datum($f['datum']) ? ' <span class="leise">(' . e(datum($f['datum'])) . ')</span>' : ''), $feuer)),
        'Gasprüfung' => implode('<br>', array_map(fn($g) => 'Platz ' . e($g['platznr']) . ': Gasgerät ' . e(ja_nein($g['gasgeraet']))
            . ', geprüft ' . e(ja_nein($g['gas_pruefung'])) . ($g['datum'] && datum($g['datum']) ? ' <span class="leise">(' . e(datum($g['datum'])) . ')</span>' : ''), $gas)),
    ]) ?>
  </section>
  <?php endif; ?>
</div>
