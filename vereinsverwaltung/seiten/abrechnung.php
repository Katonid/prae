<?php
/*
 * Abrechnung (seit 1.5.0): Vorschau → Lauf festschreiben → Briefe (PDF) →
 * Probe-Mail → E-Mail-Versand / Briefpost → SEPA-Datei → Erstlastschrift
 * erledigt. Erst nur Beiträge; Pacht, Strom, Arbeitsstunden folgen.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

if (werte_gespeichert() === null || !abrechnung_tabellen_da()) {
    echo '<h1>Abrechnung</h1>';
    echo hinweis('Für die Abrechnung fehlen noch Tabellen in der Datenbank. Bitte einmal in phpMyAdmin ausführen '
        . '(oben auf den Reiter <b>SQL</b> tippen, Text hineinkopieren, <b>OK</b>):', 'fehler');
    echo '<pre class="code">' . e(werte_tabelle_sql() . "\n" . abrechnung_tabellen_sql()) . '</pre>';
    echo '<p>Danach diese Seite neu laden.</p>';
    return;
}

/** Datei an den Browser geben und beenden. */
function datei_ausgeben(string $name, string $art, string $inhalt, bool $anzeigen = false): never
{
    while (ob_get_level() > 0) ob_end_clean();
    header('Content-Type: ' . $art);
    header('Content-Disposition: ' . ($anzeigen ? 'inline' : 'attachment') . '; filename="' . $name . '"');
    header('Content-Length: ' . strlen($inhalt));
    header('Cache-Control: no-store');
    echo $inhalt;
    exit;
}

/** Datum aus GET/POST (Y-m-d), sonst Vorgabe. */
function datum_parameter(string $name, string $vorgabe): string
{
    $d = als_datum((string)($_REQUEST[$name] ?? ''));
    return $d ? $d->format('Y-m-d') : $vorgabe;
}

$laufId = (int)($_GET['lauf'] ?? 0);

/* ================= Übersicht, Vorschau, neuen Lauf anlegen ================= */
if ($laufId === 0) {
    $jahr = (int)($_REQUEST['jahr'] ?? date('Y'));
    if ($jahr < 2000 || $jahr > 2100) $jahr = (int)date('Y');
    $briefdatum = datum_parameter('briefdatum', date('Y-m-d'));
    $abbuchung = datum_parameter('abbuchung', date('Y-m-d', strtotime('+14 days')));
    $vorschau = !empty($_REQUEST['vorschau']);

    // Probebrief aus der Vorschau – noch ohne Lauf
    if (isset($_GET['probebrief'])) {
        $ergebnis = beitraege_berechnen();
        $p = array_values(array_filter($ergebnis['posten'], fn($p) => $p['mitgliedsnr'] === (string)$_GET['probebrief']))[0] ?? null;
        if ($p) {
            $lauf = ['id' => 0, 'art' => 'beitraege', 'jahr' => $jahr, 'briefdatum' => $briefdatum, 'abbuchung' => $abbuchung,
                     'daten' => ['werte' => lauf_werte_einfrieren('beitraege')]];
            datei_ausgeben('Probe__' . brief_dateiname($lauf, $p), 'application/pdf', briefe_pdf($lauf, [$p]), true);
        }
    }

    if (speichern_angefragt() && eingabe('aktion') === 'anlegen') {
        $ergebnis = beitraege_berechnen();
        $fehlt = [...$ergebnis['fehlt'], ...vereinsdaten_fehlen()];
        if ($fehlt) {
            meldung('Noch nicht möglich, es fehlt: ' . e(implode(', ', $fehlt)), 'fehler');
        } elseif (empty($_POST['bestaetigt'])) {
            meldung('Bitte bestätigen, dass die Vorschau geprüft ist.', 'fehler');
        } elseif ($abbuchung <= date('Y-m-d')) {
            meldung('Der Tag der Abbuchung muss in der Zukunft liegen.', 'fehler');
        } else {
            try {
                $id = lauf_anlegen('beitraege', $jahr, $briefdatum, $abbuchung, $ergebnis['posten']);
                meldung('Lauf ' . $id . ' ist angelegt. Die Beträge sind jetzt festgeschrieben.');
                weiter(['seite' => 'abrechnung', 'lauf' => $id]);
            } catch (RuntimeException $f) {
                meldung(e($f->getMessage()), 'fehler');
            } catch (mysqli_sql_exception $f) {
                meldung(schreibfehler_text($f), 'fehler');
            }
        }
        weiter(['seite' => 'abrechnung', 'vorschau' => 1, 'jahr' => $jahr, 'briefdatum' => $briefdatum, 'abbuchung' => $abbuchung]);
    }

    $laeufe = abfrage('SELECT a.*, (SELECT COUNT(*) FROM vv_abrechnung_posten p WHERE p.lauf = a.id) AS anzahl,
        (SELECT SUM(summe) FROM vv_abrechnung_posten p WHERE p.lauf = a.id) AS summe FROM vv_abrechnung a ORDER BY a.id DESC');
    ?>
<h1>Abrechnung</h1>
<p class="leise">Ersetzt die bisherigen Skripte und den Serienbrief. Die alten Tabellen werden dabei nicht verändert –
  das alte Verfahren kann zum Vergleich parallel weiterlaufen.</p>

<?php if ($laeufe): ?>
<div class="karte">
  <h2>Bisherige Läufe</h2>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th>Nr.</th><th>Abrechnung</th><th>Jahr</th><th class="breit">Angelegt</th><th>Abbuchung</th><th class="zahl">Mitglieder</th><th class="zahl">Summe</th><th>Stand</th></tr></thead>
    <tbody>
    <?php foreach ($laeufe as $l): ?>
      <tr<?= $l['verworfen'] ? ' class="leise"' : '' ?>>
        <td><a href="<?= e(url(['seite' => 'abrechnung', 'lauf' => $l['id']])) ?>"><?= e($l['id']) ?></a></td>
        <td><a href="<?= e(url(['seite' => 'abrechnung', 'lauf' => $l['id']])) ?>"><?= e(ABRECHNUNG_ARTEN[$l['art']] ?? $l['art']) ?></a></td>
        <td><?= e($l['jahr']) ?></td>
        <td class="breit"><?= e(zeitpunkt($l['angelegt'])) ?></td>
        <td><?= e(datum($l['abbuchung'])) ?></td>
        <td class="zahl"><?= e($l['anzahl']) ?></td>
        <td class="zahl"><?= euro($l['summe']) ?></td>
        <td><?= $l['verworfen'] ? '<span class="etikett warnung">verworfen</span>' : ($l['sepa_erstellt'] ? '<span class="etikett gut">SEPA-Datei erstellt</span>' : '<span class="etikett">in Arbeit</span>') ?></td>
      </tr>
    <?php endforeach; ?>
    </tbody>
  </table></div>
</div>
<?php endif; ?>

<form method="get" class="karte bearbeiten">
  <input type="hidden" name="seite" value="abrechnung">
  <input type="hidden" name="vorschau" value="1">
  <h2>Neue Abrechnung: <?= e(ABRECHNUNG_ARTEN['beitraege']) ?></h2>
  <p class="leise">Pacht, Strom und Arbeitsstunden folgen in einer der nächsten Fassungen.</p>
  <div class="raster">
    <?= feld('jahr', 'Beitragsjahr', (string)$jahr, 4, 'number', 'min="2000" max="2100"') ?>
    <?= feld('briefdatum', 'Datum der Briefe', $briefdatum, 10, 'date') ?>
    <?= feld('abbuchung', 'Tag der Abbuchung', $abbuchung, 10, 'date') ?>
  </div>
  <div class="knoepfe"><button type="submit" class="knopf">Vorschau berechnen</button></div>
</form>
<?php
    if (!$vorschau) return;

    $ergebnis = beitraege_berechnen();
    $posten = $ergebnis['posten'];
    $fehlt = $ergebnis['fehlt'];
    $vereinFehlt = vereinsdaten_fehlen();
    $namen = [];
    foreach ($posten as $p) $namen[$p['mitgliedsnr']] = trim($p['name'] . ', ' . $p['vorname'], ', ');
    $summe = array_sum(array_column($posten, 'summe'));
    $mitMail = count(array_filter($posten, fn($p) => $p['versand'] === 'email'));
    $mitLastschrift = count(array_filter($posten, fn($p) => $p['lastschrift']));
    $schon = abfrage('SELECT id FROM vv_abrechnung WHERE art = ? AND jahr = ? AND verworfen IS NULL', ['beitraege', $jahr]);
    ?>
<div class="karte" id="vorschau">
  <h2>Vorschau <?= e($jahr) ?></h2>
  <?php if ($fehlt || $vereinFehlt): ?>
    <?= hinweis('Bevor ein Lauf angelegt werden kann, fehlt noch unter <a href="' . e(url(['seite' => 'preise'])) . '">Preise &amp; Vereinsdaten</a>: '
        . e(implode(', ', [...$fehlt, ...$vereinFehlt])), 'fehler') ?>
  <?php endif; ?>
  <?php if ($schon): ?>
    <?= hinweis('Für ' . e($jahr) . ' gibt es schon <a href="' . e(url(['seite' => 'abrechnung', 'lauf' => $schon[0]['id']])) . '">Lauf ' . e($schon[0]['id']) . '</a>. Ein zweiter ist erst möglich, wenn er verworfen ist.', 'fehler') ?>
  <?php endif; ?>
  <div class="kennzahlen">
    <div><span class="leise">Mitglieder</span><b><?= count($posten) ?></b></div>
    <div><span class="leise">Summe</span><b><?= euro($summe) ?></b></div>
    <div><span class="leise">per E-Mail</span><b><?= $mitMail ?></b></div>
    <div><span class="leise">per Briefpost</span><b><?= count($posten) - $mitMail ?></b></div>
    <div><span class="leise">mit Lastschrift</span><b><?= $mitLastschrift ?></b></div>
    <?php if (count($posten) - $mitLastschrift): ?><div class="offen"><span class="leise">ohne Lastschrift</span><b><?= count($posten) - $mitLastschrift ?></b></div><?php endif; ?>
  </div>
  <?php if ($ergebnis['warnungen']): ?>
    <h3>Bitte prüfen (<?= count($ergebnis['warnungen']) ?>)</h3>
    <ul class="warnliste">
      <?php foreach ($ergebnis['warnungen'] as [$nr, $text]): ?>
        <li><?= mitglied_verweis($nr, true) ?>: <?= e($text) ?></li>
      <?php endforeach; ?>
    </ul>
  <?php endif; ?>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th>Name</th><th class="breit">Status</th><th>Zusammensetzung</th><th class="zahl">Summe</th><th>Versand</th><th>Zahlung</th><th></th></tr></thead>
    <tbody>
    <?php foreach ($posten as $p): ?>
      <tr>
        <td><?= mitglied_verweis($p['mitgliedsnr']) ?></td>
        <td class="breit"><?= e($p['status']) ?></td>
        <td class="leise"><?= e(implode(' · ', array_map(fn($z) => $z[0] . ($z[0] === 'Jahresbeitrag' ? '' : ' (' . $z[1] . ')') . ' ' . euro($z[2]), $p['zeilen']))) ?></td>
        <td class="zahl"><b><?= euro($p['summe']) ?></b></td>
        <td><?= $p['versand'] === 'email' ? 'E-Mail' : '<span class="etikett">Brief</span>' ?></td>
        <td><?= $p['lastschrift'] ? ($p['erst'] ? 'Erstlastschrift' : 'Lastschrift') : '<span class="etikett warnung">Überweisung</span>' ?>
            <?php if ($p['hinweise']): ?><br><span class="leise"><?= e(implode('; ', array_diff($p['hinweise'], ['zahlt per Überweisung']))) ?></span><?php endif; ?></td>
        <td><a href="<?= e(url(['seite' => 'abrechnung', 'probebrief' => $p['mitgliedsnr'], 'jahr' => $jahr, 'briefdatum' => $briefdatum, 'abbuchung' => $abbuchung])) ?>" target="_blank" rel="noopener">Brief ansehen</a></td>
      </tr>
    <?php endforeach; ?>
    </tbody>
  </table></div>
</div>

<?php if (!$fehlt && !$vereinFehlt && !$schon && $posten): ?>
<form method="post" class="karte bearbeiten">
  <?= formschutz_feld() ?>
  <input type="hidden" name="aktion" value="anlegen">
  <input type="hidden" name="jahr" value="<?= e($jahr) ?>">
  <input type="hidden" name="briefdatum" value="<?= e($briefdatum) ?>">
  <input type="hidden" name="abbuchung" value="<?= e($abbuchung) ?>">
  <h2>Lauf anlegen</h2>
  <p>Damit werden die Beträge, Anschriften, Bankdaten und Brieftexte <b>festgeschrieben</b>. Verschickt wird dabei noch nichts,
     und an den Mitgliedern wird nichts geändert.</p>
  <label class="schalter"><input type="checkbox" name="bestaetigt" value="1"> Ich habe die Vorschau und einige Briefe geprüft.</label>
  <div class="knoepfe"><button type="submit" class="knopf">Lauf für <?= e($jahr) ?> anlegen (<?= count($posten) ?> Mitglieder, <?= euro($summe) ?>)</button></div>
</form>
<?php endif;
    return;
}

/* ================= Ein angelegter Lauf ================= */
$lauf = lauf_laden($laufId);
if (!$lauf) {
    echo '<h1>Abrechnung</h1>' . hinweis('Diesen Lauf gibt es nicht.', 'fehler');
    return;
}
$GLOBALS['protokoll_link'] = ['seite' => 'abrechnung', 'lauf' => $laufId];
$verworfen = $lauf['verworfen'] !== null;

// ---- Dateien ----
if (isset($_GET['brief'])) {
    $p = array_values(array_filter(lauf_posten($laufId), fn($p) => $p['id'] === (int)$_GET['brief']))[0] ?? null;
    if ($p) datei_ausgeben(brief_dateiname($lauf, $p), 'application/pdf', briefe_pdf($lauf, [$p]), true);
}
if (isset($_GET['briefe'])) {
    $alle = lauf_posten($laufId);
    $nurPost = $_GET['briefe'] === 'post';
    if ($nurPost) $alle = array_values(array_filter($alle, fn($p) => $p['versand'] === 'brief'));
    datei_ausgeben($lauf['briefdatum'] . '__Beitragsabrechnung_' . ($nurPost ? 'Briefpost' : 'alle') . '.pdf', 'application/pdf', briefe_pdf($lauf, $alle), true);
}
if (isset($_GET['sepa']) && in_array($_GET['sepa'], ['FRST', 'RCUR'], true) && !$verworfen) {
    $folge = (string)$_GET['sepa'];
    $abbuchungen = sepa_abbuchungen($lauf)[$folge];
    if ($abbuchungen) {
        $xml = sepa_xml($lauf, $folge, $abbuchungen);
        if ($lauf['sepa_erstellt'] === null) {
            abfrage('UPDATE vv_abrechnung SET sepa_erstellt = NOW() WHERE id = ? AND sepa_erstellt IS NULL', [$laufId]);
        }
        protokollieren('erstellt', 'vv_abrechnung', 'SEPA-Datei Lauf ' . $laufId . ' (' . ($folge === 'FRST' ? 'Erstlastschriften' : 'Folgelastschriften') . ')', [],
            ['Lastschriften' => count($abbuchungen), 'Summe' => number_format(array_sum(array_column($abbuchungen, 'summe')), 2, ',', '.') . ' €']);
        datei_ausgeben('SEPA_' . $lauf['art'] . '_' . $lauf['jahr'] . '_' . ($folge === 'FRST' ? 'erst' : 'folge') . '.xml', 'application/xml', $xml);
    }
}

// ---- Aktionen ----
if (speichern_angefragt()) {
    $aktion = eingabe('aktion');
    $ziel = null; // wohin es nach einem Fehler geht (Standard: der Lauf)
    try {
        if ($verworfen) throw new RuntimeException('Dieser Lauf ist verworfen.');

        if ($aktion === 'probe' || $aktion === 'senden') {
            @set_time_limit(300);
            $post = Postausgang::ausWerten();
            if ($aktion === 'probe') {
                $an = trim(wert('testadresse'));
                if (!filter_var($an, FILTER_VALIDATE_EMAIL)) throw new RuntimeException('Bitte zuerst unter „Preise & Vereinsdaten" eine Adresse für Probe-E-Mails eintragen.');
                $beispiele = array_slice(array_values(array_filter(lauf_posten($laufId), fn($p) => $p['versand'] === 'email')), 0, 3);
                if (!$beispiele) throw new RuntimeException('In diesem Lauf bekommt niemand eine E-Mail.');
                foreach ($beispiele as $p) {
                    [$betreff, $text] = mail_inhalt($lauf, $p);
                    $post->senden($an, '[PROBE an ' . $p['email'] . '] ' . $betreff, $text, [[brief_dateiname($lauf, $p), briefe_pdf($lauf, [$p])]]);
                }
                $post->trennen();
                abfrage('UPDATE vv_abrechnung SET probe_gesendet = NOW() WHERE id = ?', [$laufId]);
                meldung(count($beispiele) . ' Probe-E-Mails an ' . e($an) . ' verschickt. Bitte ansehen – erst danach echt verschicken.');
            } else {
                if ($lauf['probe_gesendet'] === null) throw new RuntimeException('Bitte zuerst die Probe-E-Mails verschicken und ansehen.');
                if (empty($_POST['bestaetigt'])) throw new RuntimeException('Bitte bestätigen, dass die Probe-E-Mails in Ordnung sind.');
                $offen = lauf_posten($laufId, " AND versand = 'email' AND mail_gesendet IS NULL");
                $schritt = array_slice($offen, 0, MAILS_JE_SCHRITT);
                $post->verbinden(); // Anmeldefehler sofort melden, statt sie bei jedem Mitglied einzutragen
                $gut = 0; $fehlerInFolge = 0;
                foreach ($schritt as $p) {
                    try {
                        [$betreff, $text] = mail_inhalt($lauf, $p);
                        $post->senden($p['email'], $betreff, $text, [[brief_dateiname($lauf, $p), briefe_pdf($lauf, [$p])]]);
                        abfrage('UPDATE vv_abrechnung_posten SET mail_gesendet = NOW(), mail_fehler = NULL WHERE id = ?', [$p['id']]);
                        $gut++; $fehlerInFolge = 0;
                    } catch (PostFehler $f) {
                        abfrage('UPDATE vv_abrechnung_posten SET mail_fehler = ? WHERE id = ?', [mb_substr($f->getMessage(), 0, 250), $p['id']]);
                        $post->trennen(); // nächster Versuch mit frischer Verbindung
                        if (++$fehlerInFolge >= 3) throw new PostFehler('Dreimal hintereinander ging eine E-Mail nicht raus – Versand angehalten. Letzter Fehler: ' . $f->getMessage());
                    }
                }
                $post->trennen();
                if ($gut) protokollieren('verschickt', 'vv_abrechnung', 'E-Mails Lauf ' . $laufId, [], ['verschickt' => $gut]);
                $rest = count(lauf_posten($laufId, " AND versand = 'email' AND mail_gesendet IS NULL AND mail_fehler IS NULL"));
                meldung($gut . ' E-Mails verschickt.' . ($rest ? ' Noch ' . $rest . ' offen – es geht automatisch weiter.' : ''));
                if ($rest && $gut) weiter(['seite' => 'abrechnung', 'lauf' => $laufId, 'weiter_senden' => 1], 'versand');
            }
        } elseif (in_array($aktion, ['brieftext', 'vorschau', 'vorlage'], true)) {
            // Einzelnen Brief bearbeiten (seit 1.7.0): Texte, die von der Vorlage abweichen, stehen in `texte`
            $id = (int)eingabe('posten');
            $p = array_values(array_filter(lauf_posten($laufId), fn($p) => $p['id'] === $id))[0] ?? null;
            if (!$p) throw new RuntimeException('Diesen Brief gibt es in diesem Lauf nicht.');
            $ziel = ['seite' => 'abrechnung', 'lauf' => $laufId, 'bearbeiten' => $id];
            if ($p['mail_gesendet'] !== null) throw new RuntimeException('Die E-Mail an dieses Mitglied ist schon verschickt – der Brief lässt sich nicht mehr ändern.');
            $vorlage = brief_texte_vorlage($lauf, $p);
            $eingabe = [];
            foreach (BRIEF_TEXTE as $k => [$titel]) {
                $eingabe[$k] = trim(str_replace("\r\n", "\n", (string)($_POST['t_' . $k] ?? '')));
            }
            if ($aktion === 'vorlage') $eingabe = $vorlage;
            foreach (BRIEF_TEXTE as $k => [$titel]) {
                if (mb_strlen($eingabe[$k]) > ($k === 'zusatz' ? ZUSATZ_HOECHSTENS : BRIEFTEXT_HOECHSTENS)) {
                    $_SESSION['brief_eingabe'][$id] = $eingabe;
                    throw new RuntimeException('„' . $titel . '" ist zu lang (höchstens ' . ($k === 'zusatz' ? ZUSATZ_HOECHSTENS : BRIEFTEXT_HOECHSTENS) . ' Zeichen).');
                }
            }
            $texte = [];
            foreach (BRIEF_TEXTE as $k => $_) {
                if ($k !== 'zusatz' && $eingabe[$k] !== trim($vorlage[$k])) $texte[$k] = $eingabe[$k];
            }
            $neuP = $p;
            $neuP['texte'] = $texte;
            $neuP['zusatz'] = $eingabe['zusatz'];
            if ($aktion === 'vorschau') {
                datei_ausgeben('Vorschau__' . brief_dateiname($lauf, $p), 'application/pdf', briefe_pdf($lauf, [$neuP]), true);
            }
            $vorher = brief_texte($lauf, $p);
            $nachher = brief_texte($lauf, $neuP);
            $alt = []; $neu = [];
            foreach (BRIEF_TEXTE as $k => [$titel]) {
                if (trim($vorher[$k]) !== trim($nachher[$k])) { $alt[$titel] = $vorher[$k]; $neu[$titel] = $nachher[$k]; }
            }
            if ($neu) {
                $daten = json_decode((string)(abfrage('SELECT daten FROM vv_abrechnung_posten WHERE id = ? AND lauf = ?', [$id, $laufId])[0]['daten'] ?? '{}'), true) ?: [];
                if ($texte) $daten['texte'] = $texte; else unset($daten['texte']);
                $daten['zusatz'] = $eingabe['zusatz'];
                $n = ausfuehren('UPDATE vv_abrechnung_posten SET daten = ? WHERE id = ? AND lauf = ? AND mail_gesendet IS NULL',
                    [json_encode($daten, JSON_UNESCAPED_UNICODE), $id, $laufId]);
                if (!$n) throw new RuntimeException('Die E-Mail an dieses Mitglied ist inzwischen verschickt – der Brief lässt sich nicht mehr ändern.');
                protokollieren('geändert', 'vv_abrechnung_posten', 'Lauf ' . $laufId . ': Brief an ' . trim($p['name'] . ', ' . $p['vorname'], ', '), $alt, $neu);
                meldung($aktion === 'vorlage'
                    ? 'Der Brief an ' . e(trim($p['vorname'] . ' ' . $p['name'])) . ' hat wieder den Standardtext.'
                    : 'Brief an ' . e(trim($p['vorname'] . ' ' . $p['name'])) . ' gespeichert.');
            } else {
                meldung('Nichts geändert.');
            }
            unset($_SESSION['brief_eingabe'][$id]);
            $ziel = ['seite' => 'abrechnung', 'lauf' => $laufId];
            weiter($ziel, 'brief-' . $id);
        } elseif ($aktion === 'zu_brief') {
            $id = (int)eingabe('posten');
            $n = ausfuehren("UPDATE vv_abrechnung_posten SET versand = 'brief' WHERE id = ? AND lauf = ? AND mail_gesendet IS NULL", [$id, $laufId]);
            if ($n) {
                $p = array_values(array_filter(lauf_posten($laufId), fn($p) => $p['id'] === $id))[0];
                protokollieren('geändert', 'vv_abrechnung_posten', 'Lauf ' . $laufId . ': ' . trim($p['name'] . ', ' . $p['vorname'], ', ') . ' bekommt einen Brief',
                    ['Versand' => 'E-Mail (' . $p['email'] . ')'], ['Versand' => 'Brief']);
                meldung(e(trim($p['vorname'] . ' ' . $p['name'])) . ' bekommt den Brief jetzt mit der Briefpost.');
            }
        } elseif ($aktion === 'erst') {
            if ($lauf['sepa_erstellt'] === null) throw new RuntimeException('Erst die SEPA-Datei erstellen.');
            if ($lauf['erst_erledigt'] !== null) throw new RuntimeException('Das ist schon erledigt.');
            if (empty($_POST['bestaetigt'])) throw new RuntimeException('Bitte bestätigen, dass die Datei bei der Bank eingereicht ist.');
            $n = transaktion(function () use ($lauf, $laufId) {
                $nummern = [];
                foreach (sepa_abbuchungen($lauf)['FRST'] as $a) {
                    foreach ([...$a['mitglieder'], $a['mandat_von']] as $nr) $nummern[$nr] = true;
                }
                $n = 0;
                foreach (array_keys($nummern) as $nr) {
                    $m = abfrage('SELECT mitgliedsnr, name, vorname, erstlastschrift FROM tbl_mitglieder WHERE mitgliedsnr = ?', [(string)$nr])[0] ?? null;
                    if (!$m || !erstlastschrift_ja($m['erstlastschrift'])) continue;
                    $GLOBALS['protokoll_link'] = ['seite' => 'mitglied', 'nr' => $m['mitgliedsnr']];
                    $n += zeile_aendern('tbl_mitglieder', ['mitgliedsnr' => $m['mitgliedsnr']], $m, ['erstlastschrift' => 'nein'],
                        'Erstlastschrift erledigt (Lauf ' . $laufId . '): ' . trim($m['name'] . ', ' . $m['vorname'], ', '));
                }
                abfrage('UPDATE vv_abrechnung SET erst_erledigt = NOW() WHERE id = ?', [$laufId]);
                return $n;
            });
            meldung('Bei ' . $n . ' Mitgliedern steht „Erstlastschrift" jetzt auf „nein".');
        } elseif ($aktion === 'verwerfen') {
            $gesendet = (int)(abfrage('SELECT COUNT(*) AS n FROM vv_abrechnung_posten WHERE lauf = ? AND mail_gesendet IS NOT NULL', [$laufId])[0]['n'] ?? 0);
            if ($gesendet) throw new RuntimeException('Es sind schon ' . $gesendet . ' E-Mails verschickt – der Lauf kann nicht mehr verworfen werden.');
            if ($lauf['erst_erledigt'] !== null) throw new RuntimeException('Die Erstlastschriften sind schon als erledigt eingetragen – der Lauf kann nicht mehr verworfen werden.');
            if (empty($_POST['bestaetigt'])) throw new RuntimeException('Bitte das Verwerfen bestätigen.');
            abfrage('UPDATE vv_abrechnung SET verworfen = NOW() WHERE id = ?', [$laufId]);
            protokollieren('verworfen', 'vv_abrechnung', 'Abrechnungslauf ' . $laufId, [], ['verworfen' => 'ja']);
            meldung('Lauf ' . $laufId . ' ist verworfen. Jetzt kann ein neuer für ' . e($lauf['jahr']) . ' angelegt werden.');
            weiter(['seite' => 'abrechnung']);
        }
    } catch (PostFehler | RuntimeException $f) {
        meldung(e($f->getMessage()), 'fehler');
    } catch (mysqli_sql_exception $f) {
        meldung(schreibfehler_text($f), 'fehler');
    }
    weiter($ziel ?? ['seite' => 'abrechnung', 'lauf' => $laufId], $aktion === 'senden' || $aktion === 'probe' ? 'versand' : '');
}

/** Betreff und Text der E-Mail für ein Mitglied. */
function mail_inhalt(array $lauf, array $p): array
{
    $w = $lauf['daten']['werte'];
    $f = platzhalter($lauf, $p);
    $text = text_fuellen($w[$p['lastschrift'] ? 'beitrag_mail_text' : 'beitrag_mail_ueberweisung'] ?? '', $f);
    return [trim(text_fuellen($w['beitrag_mail_betreff'] ?? '', $f)) ?: 'Abrechnung ' . $lauf['jahr'], $text];
}

$posten = lauf_posten($laufId);

/* ---- Einen Brief bearbeiten (seit 1.7.0) ---- */
if (isset($_GET['bearbeiten'])) {
    $p = array_values(array_filter($posten, fn($p) => $p['id'] === (int)$_GET['bearbeiten']))[0] ?? null;
    $zumLauf = url(['seite' => 'abrechnung', 'lauf' => $laufId]);
    if (!$p) {
        echo '<h1>Brief bearbeiten</h1>' . hinweis('Diesen Brief gibt es in diesem Lauf nicht.', 'fehler') . '<p><a href="' . e($zumLauf) . '">← zurück zum Lauf</a></p>';
        return;
    }
    $gesperrt = $verworfen ? 'Dieser Lauf ist verworfen.'
        : ($p['mail_gesendet'] !== null ? 'Die E-Mail an dieses Mitglied ist schon verschickt – der Brief lässt sich nicht mehr ändern.' : '');
    $vorlage = brief_texte_vorlage($lauf, $p);
    $werte = brief_texte($lauf, $p);
    if (isset($_SESSION['brief_eingabe'][$p['id']])) {
        $werte = array_merge($werte, $_SESSION['brief_eingabe'][$p['id']]);
        unset($_SESSION['brief_eingabe'][$p['id']]);
    }
    $wer = trim($p['vorname'] . ' ' . $p['name']);
    $ort = trim((string)($lauf['daten']['werte']['verein_ort'] ?? ''));
    ?>
<p><a href="<?= e($zumLauf) ?>#brief-<?= e($p['id']) ?>">← zurück zum Lauf</a></p>
<h1>Brief an <?= e($wer) ?> bearbeiten</h1>
<?= $gesperrt ? hinweis($gesperrt, 'fehler') : '' ?>
<p class="leise">Hier lässt sich der Text dieses einen Briefs ändern – alle anderen Briefe bleiben, wie sie sind.
  „Vorschau ansehen" zeigt den Brief mit den Änderungen, ohne zu speichern. Beträge, Anschrift und Bankdaten lassen sich hier
  nicht ändern, damit Brief und Lastschrift immer zusammenpassen.</p>
<form method="post" class="karte brief-bearbeiten">
  <?= formschutz_feld() ?><input type="hidden" name="posten" value="<?= e($p['id']) ?>">
  <div class="brief-kopf">
    <div><?= e($wer) ?><br><?= e($p['adresse']) ?><br><?= e(trim($p['plz'] . ' ' . $p['ort'])) ?></div>
    <div class="leise"><?= e(($ort !== '' ? $ort . ', ' : '') . datum_lang($lauf['briefdatum'])) ?></div>
  </div>
  <?php foreach (BRIEF_TEXTE as $k => [$titel, $zeilen]): ?>
    <?php if ($k === 'schluss'): ?>
      <div class="brief-betraege">
        <b>Beträge für <?= e($lauf['jahr']) ?> (Mitglied Nr. <?= e($p['mitgliedsnr']) ?>)</b>
        <table>
          <?php foreach ($p['zeilen'] as [$was, $zusatz, $betrag]): ?>
            <tr><td><?= e($was . ($zusatz !== '' ? ' (' . $zusatz . ')' : '')) ?></td><td class="zahl"><?= euro($betrag) ?></td></tr>
          <?php endforeach; ?>
          <tr class="summe"><td>Summe</td><td class="zahl"><?= euro($p['summe']) ?></td></tr>
        </table>
        <span class="leise"><?= $p['lastschrift'] ? 'Wird per Lastschrift eingezogen.' : 'Ohne Lastschrift-Mandat – der Brief bittet um Überweisung.' ?></span>
      </div>
    <?php endif; ?>
    <label class="ganz"><?= e($titel) ?>
      <?php if ($k !== 'zusatz' && trim($werte[$k]) !== trim($vorlage[$k])): ?> <span class="etikett">geändert</span><?php endif; ?>
      <textarea name="t_<?= e($k) ?>" rows="<?= (int)$zeilen ?>" maxlength="<?= $k === 'zusatz' ? ZUSATZ_HOECHSTENS : BRIEFTEXT_HOECHSTENS ?>"<?= $gesperrt ? ' disabled' : '' ?>><?= e($werte[$k]) ?></textarea>
      <?php if ($k === 'zusatz'): ?><span class="leise">Nur für diesen Brief, steht vor dem Gruß. Leer lassen, wenn nichts dazukommen soll.</span><?php endif; ?>
      <?php if ($k === 'gruss'): ?><span class="leise">Danach folgen Unterschrift und Name aus „Preise &amp; Werte".</span><?php endif; ?>
    </label>
  <?php endforeach; ?>
  <?php if (!$gesperrt): ?>
  <div class="knoepfe links">
    <button type="submit" name="aktion" value="brieftext" class="knopf">Speichern</button>
    <button type="submit" name="aktion" value="vorschau" class="knopf leicht" formtarget="_blank">Vorschau ansehen</button>
    <a class="knopf leicht" href="<?= e($zumLauf) ?>#brief-<?= e($p['id']) ?>">Abbrechen</a>
  </div>
  <?php if (brief_geaendert($p)): ?>
  <div class="knoepfe links">
    <button type="submit" name="aktion" value="vorlage" class="knopf leicht"
      onclick="return confirm('Alle Änderungen an diesem Brief verwerfen und wieder den Standardtext nehmen?')">Zurück zum Standardtext</button>
  </div>
  <?php endif; ?>
  <?php endif; ?>
</form>
<?php
    return;
}
$summe = array_sum(array_column($posten, 'summe'));
$mails = array_values(array_filter($posten, fn($p) => $p['versand'] === 'email'));
$gesendet = count(array_filter($mails, fn($p) => $p['mail_gesendet'] !== null));
$mailFehler = array_values(array_filter($mails, fn($p) => $p['mail_gesendet'] === null && $p['mail_fehler'] !== null));
$briefe = count($posten) - count($mails);
$sepa = sepa_abbuchungen($lauf);
$sepaSumme = fn(array $l) => array_sum(array_column($l, 'summe'));
$ueberweisung = array_values(array_filter($posten, fn($p) => !$p['lastschrift']));
?>
<p><a href="<?= e(url(['seite' => 'abrechnung'])) ?>">← alle Abrechnungen</a></p>
<h1>Lauf <?= e($laufId) ?>: <?= e(ABRECHNUNG_ARTEN[$lauf['art']] ?? $lauf['art']) ?> <?= e($lauf['jahr']) ?></h1>
<?php if ($verworfen): ?><?= hinweis('Dieser Lauf wurde am ' . e(zeitpunkt($lauf['verworfen'])) . ' verworfen.', 'fehler') ?><?php endif; ?>
<p class="leise">Angelegt <?= e(zeitpunkt($lauf['angelegt'])) ?><?= $lauf['angelegt_von'] !== '' ? ' von ' . e($lauf['angelegt_von']) : '' ?> ·
  Briefe vom <?= e(datum($lauf['briefdatum'])) ?> · Abbuchung am <?= e(datum($lauf['abbuchung'])) ?></p>
<div class="kennzahlen">
  <div><span class="leise">Mitglieder</span><b><?= count($posten) ?></b></div>
  <div><span class="leise">Summe</span><b><?= euro($summe) ?></b></div>
  <div class="<?= $gesendet === count($mails) && $mails ? 'erfuellt' : '' ?>"><span class="leise">E-Mails verschickt</span><b><?= $gesendet ?> von <?= count($mails) ?></b></div>
  <div><span class="leise">Briefpost</span><b><?= $briefe ?></b></div>
</div>

<div class="karte schritt">
  <h2>1. Briefe ansehen</h2>
  <div class="knoepfe links">
    <a class="knopf leicht" href="<?= e(url(['seite' => 'abrechnung', 'lauf' => $laufId, 'briefe' => 'alle'])) ?>" target="_blank" rel="noopener">Alle <?= count($posten) ?> Briefe (PDF)</a>
    <?php if ($briefe): ?><a class="knopf" href="<?= e(url(['seite' => 'abrechnung', 'lauf' => $laufId, 'briefe' => 'post'])) ?>" target="_blank" rel="noopener">Briefpost zum Ausdrucken (<?= $briefe ?> <?= $briefe === 1 ? 'Brief' : 'Briefe' ?>, PDF)</a><?php endif; ?>
  </div>
</div>

<?php if (!$verworfen): ?>
<div class="karte schritt" id="versand">
  <h2>2. E-Mails verschicken</h2>
  <?php if (!$mails): ?>
    <p class="leise">In diesem Lauf bekommt niemand eine E-Mail.</p>
  <?php else: ?>
    <form method="post" class="inline-formular">
      <?= formschutz_feld() ?><input type="hidden" name="aktion" value="probe">
      <p>Zuerst gehen drei Beispiel-E-Mails mit Brief an die Probe-Adresse <b><?= e(wert('testadresse') ?: '(noch nicht eingetragen)') ?></b>.
        <?= $lauf['probe_gesendet'] ? '<span class="etikett gut">zuletzt ' . e(zeitpunkt($lauf['probe_gesendet'])) . '</span>' : '' ?></p>
      <button type="submit" class="knopf leicht">Probe-E-Mails verschicken</button>
    </form>
    <?php if ($gesendet < count($mails)): ?>
    <form method="post" id="senden-formular">
      <?= formschutz_feld() ?><input type="hidden" name="aktion" value="senden">
      <label class="schalter"><input type="checkbox" name="bestaetigt" value="1"<?= !empty($_GET['weiter_senden']) ? ' checked' : '' ?><?= $lauf['probe_gesendet'] ? '' : ' disabled' ?>>
        Die Probe-E-Mails sind angekommen und in Ordnung.</label>
      <div class="knoepfe links">
        <button type="submit" class="knopf"<?= $lauf['probe_gesendet'] ? '' : ' disabled' ?>><?= $gesendet ? 'Weiter verschicken' : 'Jetzt an alle verschicken' ?> (<?= count($mails) - $gesendet ?> offen)</button>
      </div>
      <p class="leise">Es gehen jeweils <?= MAILS_JE_SCHRITT ?> E-Mails auf einmal raus; die Seite macht von allein weiter, solange sie offen bleibt.</p>
    </form>
    <?php if (!empty($_GET['weiter_senden'])): ?>
    <script>setTimeout(function () { document.getElementById('senden-formular').submit(); }, 1500);</script>
    <?php endif; ?>
    <?php else: ?>
      <p class="hinweis ok">Alle E-Mails sind verschickt.</p>
    <?php endif; ?>
    <?php if ($mailFehler): ?>
      <h3>Nicht zugestellt (<?= count($mailFehler) ?>)</h3>
      <p class="leise">Diese werden beim nächsten „Weiter verschicken" noch einmal versucht. Stimmt die Adresse nicht: „Stattdessen als Brief" – dann ist der Brief in der Briefpost-PDF (Schritt 1).</p>
      <ul class="warnliste"><?php foreach ($mailFehler as $p): ?><li><?= mitglied_verweis($p['mitgliedsnr']) ?> (<?= e($p['email']) ?>): <?= e($p['mail_fehler']) ?>
        <form method="post" class="eingebettet"><?= formschutz_feld() ?><input type="hidden" name="aktion" value="zu_brief"><input type="hidden" name="posten" value="<?= e($p['id']) ?>">
          <button type="submit" class="knopf leicht klein">Stattdessen als Brief</button></form></li><?php endforeach; ?></ul>
    <?php endif; ?>
  <?php endif; ?>
</div>

<div class="karte schritt">
  <h2>3. Lastschrift-Datei für die Bank</h2>
  <p>Die Datei im Online-Banking der Sparkasse als <b>SEPA-Lastschrift (Sammler)</b> hochladen. Erst- und Folgelastschriften sind wie bisher getrennt.</p>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th>Art</th><th class="zahl">Anzahl</th><th class="zahl">Summe</th><th></th></tr></thead>
    <tbody>
    <?php foreach (['FRST' => 'Erstlastschriften', 'RCUR' => 'Folgelastschriften'] as $folge => $name): ?>
      <tr><td><?= e($name) ?></td><td class="zahl"><?= count($sepa[$folge]) ?></td><td class="zahl"><?= euro($sepaSumme($sepa[$folge])) ?></td>
        <td><?php if ($sepa[$folge]): ?><a class="knopf leicht" href="<?= e(url(['seite' => 'abrechnung', 'lauf' => $laufId, 'sepa' => $folge])) ?>">Datei laden</a><?php endif; ?></td></tr>
    <?php endforeach; ?>
    </tbody>
  </table></div>
  <?php if ($ueberweisung): ?>
    <p class="leise">Ohne Lastschrift (<?= count($ueberweisung) ?>, zusammen <?= euro(array_sum(array_column($ueberweisung, 'summe'))) ?>) – der Brief bittet um Überweisung:
      <?= implode(', ', array_map(fn($p) => mitglied_verweis($p['mitgliedsnr']), $ueberweisung)) ?></p>
  <?php endif; ?>
  <?php if ($lauf['sepa_erstellt']): ?><p class="leise">Zuerst erstellt: <?= e(zeitpunkt($lauf['sepa_erstellt'])) ?></p><?php endif; ?>
</div>

<div class="karte schritt">
  <h2>4. Erstlastschriften als erledigt eintragen</h2>
  <?php if ($lauf['erst_erledigt']): ?>
    <p class="hinweis ok">Erledigt am <?= e(zeitpunkt($lauf['erst_erledigt'])) ?>.</p>
  <?php elseif (!$sepa['FRST']): ?>
    <p class="leise">In diesem Lauf gibt es keine Erstlastschriften.</p>
  <?php else: ?>
    <p>Wenn die Bank die Datei angenommen hat: bei den <?= count($sepa['FRST']) ?> Konten mit Erstlastschrift „Erstlastschrift" auf „nein" setzen,
      damit sie beim nächsten Mal als Folgelastschrift laufen.</p>
    <p class="hinweis fehler">Solange das alte Verfahren zum Vergleich parallel läuft: erst tippen, wenn die Lastschriften aus <b>diesem</b> Lauf eingereicht sind –
      sonst rechnen die alten Skripte danach mit „nein".</p>
    <form method="post">
      <?= formschutz_feld() ?><input type="hidden" name="aktion" value="erst">
      <label class="schalter"><input type="checkbox" name="bestaetigt" value="1"<?= $lauf['sepa_erstellt'] ? '' : ' disabled' ?>> Die Datei ist bei der Bank eingereicht.</label>
      <div class="knoepfe links"><button type="submit" class="knopf leicht"<?= $lauf['sepa_erstellt'] ? '' : ' disabled' ?>>Erstlastschriften als erledigt eintragen</button></div>
    </form>
  <?php endif; ?>
</div>
<?php endif; ?>

<div class="karte">
  <h2>Alle Mitglieder in diesem Lauf</h2>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th>Name</th><th class="zahl">Summe</th><th>Versand</th><th>Zahlung</th><th></th></tr></thead>
    <tbody>
    <?php foreach ($posten as $p): ?>
      <tr>
        <td><?= mitglied_verweis($p['mitgliedsnr']) ?></td>
        <td class="zahl"><?= euro($p['summe']) ?></td>
        <td><?php if ($p['versand'] === 'email'): ?>
              <?= e($p['email']) ?>
              <?= $p['mail_gesendet'] ? '<span class="etikett gut">verschickt</span>' : ($p['mail_fehler'] ? '<span class="etikett warnung">Fehler</span>' : '') ?>
            <?php else: ?><span class="etikett">Brief</span><?php endif; ?></td>
        <td><?= $p['lastschrift'] ? ($p['erst'] ? 'Erstlastschrift' : 'Lastschrift') : '<span class="etikett warnung">Überweisung</span>' ?></td>
        <td class="aktionen" id="brief-<?= e($p['id']) ?>"><a href="<?= e(url(['seite' => 'abrechnung', 'lauf' => $laufId, 'brief' => $p['id']])) ?>" target="_blank" rel="noopener">Brief</a>
          <?php if (!$verworfen && $p['mail_gesendet'] === null): ?>
            · <a href="<?= e(url(['seite' => 'abrechnung', 'lauf' => $laufId, 'bearbeiten' => $p['id']])) ?>">bearbeiten</a>
          <?php endif; ?>
          <?php if (brief_geaendert($p)): ?> <span class="etikett">geändert</span><?php endif; ?></td>
      </tr>
    <?php endforeach; ?>
    </tbody>
  </table></div>
</div>

<?php if (!$verworfen && !$gesendet && $lauf['erst_erledigt'] === null): ?>
<form method="post" class="karte">
  <?= formschutz_feld() ?><input type="hidden" name="aktion" value="verwerfen">
  <h2>Lauf verwerfen</h2>
  <p class="leise">Solange noch keine E-Mail verschickt ist, lässt sich der Lauf verwerfen – etwa, weil ein Preis falsch war. Danach kann er neu angelegt werden.
    <?= $lauf['sepa_erstellt'] ? '<b>Achtung:</b> Die SEPA-Datei ist schon erstellt – sie darf dann nicht mehr bei der Bank eingereicht werden.' : '' ?></p>
  <label class="schalter"><input type="checkbox" name="bestaetigt" value="1"> Ja, diesen Lauf verwerfen.</label>
  <div class="knoepfe links"><button type="submit" class="knopf leicht">Verwerfen</button></div>
</form>
<?php endif;
