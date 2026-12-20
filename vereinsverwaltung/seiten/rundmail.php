<?php
/*
 * Rundmail (seit 1.8.0): Entwurf (Empfängerkreis, Betreff, Text, Anhang) →
 * Empfänger prüfen/abwählen → Probe an die Testadresse → Versand mit Pause
 * und Stundengrenze; die Seite macht von allein weiter, solange sie offen ist.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

if (werte_gespeichert() === null || !rundmail_tabellen_da()) {
    echo '<h1>Rundmail</h1>';
    echo hinweis('Für die Rundmail fehlen noch Tabellen in der Datenbank. Bitte einmal in phpMyAdmin ausführen '
        . '(oben auf den Reiter <b>SQL</b> tippen, Text hineinkopieren, <b>OK</b>):', 'fehler');
    echo '<pre class="code">' . e((werte_gespeichert() === null ? werte_tabelle_sql() . "\n" : '') . rundmail_tabellen_sql()) . '</pre>';
    echo '<p>Danach diese Seite neu laden.</p>';
    return;
}

$id = (int)($_GET['id'] ?? 0);
$GLOBALS['protokoll_link'] = ['seite' => 'rundmail', 'id' => $id ?: null];

/* ================= Aktionen ================= */
// Zu große Anfrage (Anhang über post_max_size): PHP liefert dann gar keine Felder
if ($_SERVER['REQUEST_METHOD'] === 'POST' && !$_POST && (int)($_SERVER['CONTENT_LENGTH'] ?? 0) > 0) {
    meldung('Der Anhang ist zu groß für den Server (höchstens ' . e((string)ini_get('post_max_size')) . ' je Formular). '
        . 'Bitte eine kleinere Datei nehmen – Text und Auswahl bitte noch einmal eingeben.', 'fehler');
    weiter(['seite' => 'rundmail', 'id' => $id ?: null, 'neu' => $id ? null : 1, 'bearbeiten' => $id ? 1 : null]);
}

if (speichern_angefragt()) {
    $aktion = eingabe('aktion');
    $r = $id ? rundmail_laden($id) : null;
    $ziel = ['seite' => 'rundmail', 'id' => $id ?: null];
    try {
        if ($id && !$r) throw new RuntimeException('Diese Rundmail gibt es nicht.');
        if ($r && $r['verworfen'] !== null && $aktion !== 'kopie') throw new RuntimeException('Diese Rundmail ist verworfen.');
        $begonnen = $r && $r['versand_start'] !== null;

        if ($aktion === 'speichern') {
            // ---- Entwurf anlegen oder ändern; die Empfängerliste wird dabei neu ermittelt ----
            if ($begonnen) throw new RuntimeException('Der Versand hat schon begonnen – die Rundmail lässt sich nicht mehr ändern.');
            $eingabe = [
                'betreff' => eingabe('betreff'),
                'text' => str_replace("\r\n", "\n", trim((string)($_POST['text'] ?? ''))),
                'absender_name' => eingabe('absender_name'),
                'antwort_an' => eingabe('antwort_an'),
                'auswahl' => [
                    'kreis' => in_array(eingabe('kreis'), ['aktuell', 'ehemalig', 'beide'], true) ? eingabe('kreis') : 'aktuell',
                    'status' => array_values(array_map('strval', (array)($_POST['status'] ?? []))),
                    'nur_pacht' => !empty($_POST['nur_pacht']),
                    'kinder' => !empty($_POST['kinder']),
                ],
            ];
            $ziel = ['seite' => 'rundmail', 'id' => $id ?: null, 'neu' => $id ? null : 1, 'bearbeiten' => $id ? 1 : null];
            $_SESSION['rundmail_eingabe'] = $eingabe;
            $fehler = [];
            if ($eingabe['betreff'] === '') $fehler[] = 'Bitte einen Betreff eintragen.';
            if (mb_strlen($eingabe['betreff']) > 250) $fehler[] = 'Der Betreff ist zu lang (höchstens 250 Zeichen).';
            if ($eingabe['text'] === '') $fehler[] = 'Bitte einen Text eintragen.';
            if (mb_strlen($eingabe['text']) > RUNDMAIL_TEXT_HOECHSTENS) $fehler[] = 'Der Text ist zu lang (höchstens ' . RUNDMAIL_TEXT_HOECHSTENS . ' Zeichen).';
            if (mb_strlen($eingabe['absender_name']) > 150) $fehler[] = 'Der Absender-Name ist zu lang.';
            if ($eingabe['antwort_an'] !== '' && !filter_var($eingabe['antwort_an'], FILTER_VALIDATE_EMAIL)) $fehler[] = '„Antworten gehen an" ist keine gültige E-Mail-Adresse.';
            if (!$eingabe['auswahl']['status']) $fehler[] = 'Bitte mindestens einen Mitgliedsstatus ankreuzen.';
            // Anhang
            $anhang = $r ? [(string)$r['anhang_name'], $r['anhang']] : ['', null];
            if (!empty($_POST['anhang_weg'])) $anhang = ['', null];
            $datei = $_FILES['anhang'] ?? null;
            if ($datei && ($datei['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_NO_FILE) {
                $err = (int)$datei['error'];
                if ($err === UPLOAD_ERR_INI_SIZE || $err === UPLOAD_ERR_FORM_SIZE) {
                    $fehler[] = 'Der Anhang ist zu groß für den Server (höchstens ' . ini_get('upload_max_filesize') . ').';
                } elseif ($err !== UPLOAD_ERR_OK || !is_uploaded_file((string)$datei['tmp_name'])) {
                    $fehler[] = 'Der Anhang kam nicht richtig an (Fehler ' . $err . '). Bitte noch einmal versuchen.';
                } elseif ((int)$datei['size'] > RUNDMAIL_ANHANG_HOECHSTENS) {
                    $fehler[] = 'Der Anhang ist zu groß (höchstens ' . number_format(RUNDMAIL_ANHANG_HOECHSTENS / 1_000_000, 0, ',', '.') . ' MB).';
                } elseif ((int)$datei['size'] === 0) {
                    $fehler[] = 'Der Anhang ist leer.';
                } else {
                    $name = trim(basename(str_replace('\\', '/', (string)$datei['name']))) ?: 'Anhang';
                    $anhang = [mb_substr($name, 0, 200), base64_encode((string)file_get_contents((string)$datei['tmp_name']))];
                }
            }
            if ($fehler) throw new RuntimeException(implode(' ', $fehler));

            $empfaenger = rundmail_empfaenger_ermitteln($eingabe['auswahl']);
            if (!array_filter($empfaenger, fn($e) => $e[3] !== '')) throw new RuntimeException('In dieser Auswahl hat niemand eine E-Mail-Adresse.');
            $neueId = transaktion(function () use ($id, $eingabe, $anhang, $empfaenger) {
                $auswahl = json_encode($eingabe['auswahl'], JSON_UNESCAPED_UNICODE);
                if ($id) {
                    ausfuehren('UPDATE vv_rundmail SET betreff = ?, text = ?, absender_name = ?, antwort_an = ?, auswahl = ?, anhang_name = ?, anhang = ?, probe_gesendet = NULL
                                WHERE id = ? AND versand_start IS NULL', [$eingabe['betreff'], $eingabe['text'], $eingabe['absender_name'], $eingabe['antwort_an'], $auswahl, $anhang[0], $anhang[1], $id]);
                    ausfuehren('DELETE FROM vv_rundmail_empfaenger WHERE rundmail = ?', [$id]);
                } else {
                    abfrage('INSERT INTO vv_rundmail (angelegt, angelegt_von, betreff, text, absender_name, antwort_an, auswahl, anhang_name, anhang) VALUES (NOW(), ?, ?, ?, ?, ?, ?, ?, ?)',
                        [function_exists('wer') ? wer() : '', $eingabe['betreff'], $eingabe['text'], $eingabe['absender_name'], $eingabe['antwort_an'], $auswahl, $anhang[0], $anhang[1]]);
                    $id = (int)db()->insert_id;
                }
                foreach ($empfaenger as [$nummern, $vorname, $name, $email, $anzeige]) {
                    abfrage('INSERT INTO vv_rundmail_empfaenger (rundmail, nummern, vorname, name, anzeige, email, aktiv) VALUES (?, ?, ?, ?, ?, ?, ?)',
                        [$id, mb_substr(implode(',', $nummern), 0, 255), mb_substr($vorname, 0, 255), mb_substr($name, 0, 255), mb_substr($anzeige, 0, 255), $email, $email !== '' ? 1 : 0]);
                }
                return $id;
            });
            unset($_SESSION['rundmail_eingabe']);
            $GLOBALS['protokoll_link'] = ['seite' => 'rundmail', 'id' => $neueId];
            protokollieren($id ? 'geändert' : 'erstellt', 'vv_rundmail', 'Rundmail ' . $neueId . ': ' . $eingabe['betreff'], [],
                ['Empfänger' => rundmail_auswahl_text($eingabe['auswahl']), 'Anhang' => $anhang[0] ?: '–']);
            $n = count(array_filter($empfaenger, fn($e) => $e[3] !== ''));
            meldung('Gespeichert. ' . $n . ($n === 1 ? ' Empfänger' : ' Empfänger') . ' – bitte die Liste prüfen und dann eine Probe verschicken.');
            weiter(['seite' => 'rundmail', 'id' => $neueId]);

        } elseif ($aktion === 'auswahl') {
            // ---- einzelne Empfänger ab- oder wieder anwählen ----
            if ($begonnen) throw new RuntimeException('Der Versand hat schon begonnen – die Empfänger lassen sich nicht mehr ändern.');
            $an = array_map('intval', (array)($_POST['an'] ?? []));
            $n = 0;
            foreach (rundmail_empfaenger($id) as $e) {
                if ($e['email'] === '') continue;
                $soll = in_array($e['id'], $an, true);
                if ($soll !== $e['aktiv']) $n += ausfuehren('UPDATE vv_rundmail_empfaenger SET aktiv = ? WHERE id = ? AND rundmail = ?', [$soll ? 1 : 0, $e['id'], $id]);
            }
            meldung($n ? 'Auswahl gespeichert.' : 'Nichts geändert.');
            $ziel = ['seite' => 'rundmail', 'id' => $id];
            weiter($ziel, 'empfaenger');

        } elseif ($aktion === 'probe') {
            $testadresse = trim(wert('testadresse'));
            if (!filter_var($testadresse, FILTER_VALIDATE_EMAIL)) throw new RuntimeException('Bitte zuerst unter „Preise & Vereinsdaten" eine Adresse für Probe-E-Mails eintragen.');
            $erster = array_values(array_filter(rundmail_empfaenger($id), fn($e) => $e['aktiv'] && $e['email'] !== ''))[0] ?? null;
            if (!$erster) throw new RuntimeException('Es ist kein Empfänger ausgewählt.');
            @set_time_limit(120);
            [$betreff, $text] = rundmail_inhalt($r, $erster);
            $post = Postausgang::ausWerten();
            $post->senden($testadresse, '[PROBE an ' . $erster['email'] . '] ' . $betreff, $text, rundmail_anhaenge($r), rundmail_optionen($r));
            $post->trennen();
            ausfuehren('UPDATE vv_rundmail SET probe_gesendet = NOW() WHERE id = ?', [$id]);
            meldung('Probe-E-Mail an ' . e($testadresse) . ' verschickt. Bitte ansehen – erst danach an alle verschicken.');
            weiter($ziel, 'versand');

        } elseif ($aktion === 'senden') {
            // ---- ein Schritt des Versands (höchstens RUNDMAIL_SEKUNDEN_JE_SCHRITT Sekunden) ----
            if ($r['probe_gesendet'] === null) throw new RuntimeException('Bitte zuerst die Probe-E-Mail verschicken und ansehen.');
            if (empty($_POST['bestaetigt'])) throw new RuntimeException('Bitte bestätigen, dass die Probe-E-Mail in Ordnung ist.');
            $sperre = abfrage('SELECT GET_LOCK(?, 0) AS ok', ['vv_rundmail_' . $id])[0]['ok'] ?? 0;
            if ((int)$sperre !== 1) throw new RuntimeException('Diese Rundmail wird gerade in einem anderen Fenster verschickt.');
            @set_time_limit(RUNDMAIL_SEKUNDEN_JE_SCHRITT + 90);
            if (!$begonnen) {
                ausfuehren('UPDATE vv_rundmail SET versand_start = NOW() WHERE id = ? AND versand_start IS NULL', [$id]);
                protokollieren('verschickt', 'vv_rundmail', 'Rundmail ' . $id . ': Versand begonnen', [], ['Betreff' => $r['betreff']]);
            }
            $pause = max(1, min(600, (int)wert('rundmail_pause')));
            $grenze = max(1, (int)wert('rundmail_je_stunde'));
            $ende = microtime(true) + RUNDMAIL_SEKUNDEN_JE_SCHRITT;
            $post = Postausgang::ausWerten();
            $anhaenge = rundmail_anhaenge($r);
            $gut = 0; $fehlerInFolge = 0; $warten = $pause; $grund = '';
            try {
                $post->verbinden(); // Anmeldefehler sofort melden, statt sie bei jedem Empfänger einzutragen
                while (true) {
                    $e = abfrage("SELECT id, nummern, vorname, name, email FROM vv_rundmail_empfaenger
                                  WHERE rundmail = ? AND aktiv = 1 AND email <> '' AND gesendet IS NULL AND fehler IS NULL ORDER BY id LIMIT 1", [$id])[0] ?? null;
                    if (!$e) break;
                    [$inStunde, $frei] = rundmail_stunde();
                    if ($inStunde >= $grenze) { $warten = $frei; $grund = 'grenze'; break; }
                    try {
                        [$betreff, $text] = rundmail_inhalt($r, $e);
                        $post->senden((string)$e['email'], $betreff, $text, $anhaenge, rundmail_optionen($r));
                        ausfuehren('UPDATE vv_rundmail_empfaenger SET gesendet = NOW(), fehler = NULL WHERE id = ?', [(int)$e['id']]);
                        $gut++; $fehlerInFolge = 0;
                    } catch (PostFehler $f) {
                        ausfuehren('UPDATE vv_rundmail_empfaenger SET fehler = ? WHERE id = ?', [mb_substr($f->getMessage(), 0, 250), (int)$e['id']]);
                        $post->trennen(); // nächster Versuch mit frischer Verbindung
                        if (++$fehlerInFolge >= 3) throw new PostFehler('Dreimal hintereinander ging eine E-Mail nicht raus – Versand angehalten. Letzter Fehler: ' . $f->getMessage());
                    }
                    if (microtime(true) + $pause > $ende) break;
                    sleep($pause);
                }
            } finally {
                $post->trennen();
                abfrage('SELECT RELEASE_LOCK(?) AS ok', ['vv_rundmail_' . $id]);
                if ($gut) protokollieren('verschickt', 'vv_rundmail', 'Rundmail ' . $id . ': E-Mails', [], ['verschickt' => $gut]);
            }
            $rest = (int)(abfrage("SELECT COUNT(*) AS n FROM vv_rundmail_empfaenger WHERE rundmail = ? AND aktiv = 1 AND email <> '' AND gesendet IS NULL AND fehler IS NULL", [$id])[0]['n'] ?? 0);
            if ($rest) {
                weiter(['seite' => 'rundmail', 'id' => $id, 'weiter_senden' => 1, 'warten' => $warten, 'grund' => $grund ?: null], 'versand');
            }
            $nichtZugestellt = (int)(abfrage("SELECT COUNT(*) AS n FROM vv_rundmail_empfaenger WHERE rundmail = ? AND aktiv = 1 AND gesendet IS NULL AND fehler IS NOT NULL", [$id])[0]['n'] ?? 0);
            meldung($nichtZugestellt
                ? 'Fertig. ' . $nichtZugestellt . ($nichtZugestellt === 1 ? ' E-Mail ging' : ' E-Mails gingen') . ' nicht raus – siehe „Nicht zugestellt".'
                : ($gut ? 'Fertig – alle E-Mails sind verschickt.' : 'Es ist nichts mehr zu verschicken.'), $nichtZugestellt ? 'fehler' : 'ok');
            weiter($ziel, 'versand');

        } elseif ($aktion === 'nochmal') {
            $n = ausfuehren('UPDATE vv_rundmail_empfaenger SET fehler = NULL WHERE rundmail = ? AND gesendet IS NULL AND fehler IS NOT NULL', [$id]);
            meldung($n . ' E-Mails werden beim nächsten Versand noch einmal versucht.');
            weiter($ziel, 'versand');

        } elseif ($aktion === 'verwerfen') {
            if ($begonnen) throw new RuntimeException('Der Versand hat schon begonnen – die Rundmail kann nicht mehr verworfen werden.');
            ausfuehren('UPDATE vv_rundmail SET verworfen = NOW() WHERE id = ?', [$id]);
            protokollieren('verworfen', 'vv_rundmail', 'Rundmail ' . $id . ': ' . $r['betreff'], [], ['verworfen' => 'ja']);
            meldung('Die Rundmail ist verworfen.');
            weiter(['seite' => 'rundmail']);

        } elseif ($aktion === 'kopie') {
            // ---- als Vorlage für eine neue Rundmail nehmen (ohne Anhang) ----
            $_SESSION['rundmail_eingabe'] = [
                'betreff' => $r['betreff'], 'text' => $r['text'], 'absender_name' => $r['absender_name'],
                'antwort_an' => $r['antwort_an'], 'auswahl' => json_decode((string)$r['auswahl'], true) ?: [],
            ];
            $_SESSION['rundmail_kopie_von'] = $id;
            weiter(['seite' => 'rundmail', 'neu' => 1]);
        }
    } catch (PostFehler | RuntimeException $f) {
        meldung(e($f->getMessage()), 'fehler');
    } catch (mysqli_sql_exception $f) {
        meldung(schreibfehler_text($f), 'fehler');
    }
    weiter($ziel, ($aktion ?? '') === 'senden' || ($aktion ?? '') === 'probe' ? 'versand' : '');
}

/* ================= Formular: neu oder bearbeiten ================= */
if (!empty($_GET['neu']) || ($id && !empty($_GET['bearbeiten']))) {
    $r = $id ? rundmail_laden($id) : null;
    if ($id && (!$r || $r['versand_start'] !== null || $r['verworfen'] !== null)) {
        echo '<h1>Rundmail</h1>' . hinweis('Diese Rundmail lässt sich nicht mehr ändern.', 'fehler');
        echo '<p><a href="' . e(url(['seite' => 'rundmail', 'id' => $id])) . '">← zurück</a></p>';
        return;
    }
    $kopieVon = !$id ? (int)($_SESSION['rundmail_kopie_von'] ?? 0) : 0;
    $vorlage = $kopieVon ? rundmail_laden($kopieVon) : null;
    $w = $_SESSION['rundmail_eingabe'] ?? ($r ? [
        'betreff' => $r['betreff'], 'text' => $r['text'], 'absender_name' => $r['absender_name'],
        'antwort_an' => $r['antwort_an'], 'auswahl' => json_decode((string)$r['auswahl'], true) ?: [],
    ] : [
        'betreff' => '', 'text' => "Liebe {vorname},\n\n\n\nViele Grüße\n", 'absender_name' => wert('absender_name'), 'antwort_an' => '',
        'auswahl' => ['kreis' => 'aktuell', 'status' => rundmail_status_liste(), 'nur_pacht' => false, 'kinder' => false],
    ]);
    unset($_SESSION['rundmail_eingabe']);
    $anhangName = $r ? (string)$r['anhang_name'] : '';
    $a = $w['auswahl'] + ['kreis' => 'aktuell', 'status' => [], 'nur_pacht' => false, 'kinder' => false];
    ?>
<p><a href="<?= e(url(['seite' => 'rundmail', 'id' => $id ?: null])) ?>">← <?= $id ? 'zurück zur Rundmail' : 'alle Rundmails' ?></a></p>
<h1><?= $id ? 'Rundmail ändern' : 'Neue Rundmail' ?></h1>
<?php if ($vorlage): ?><p class="leise">Vorlage: „<?= e($vorlage['betreff']) ?>" – ein Anhang wird nicht übernommen, bitte bei Bedarf neu anhängen.</p><?php endif; ?>
<form method="post" enctype="multipart/form-data" class="karte bearbeiten rundmail-formular">
  <?= formschutz_feld() ?><input type="hidden" name="aktion" value="speichern">
  <h2>An wen?</h2>
  <div class="auswahl-zeile">
    <?php foreach (['aktuell' => 'Aktuelle Mitglieder', 'ehemalig' => 'Ehemalige', 'beide' => 'Beide'] as $k => $t): ?>
      <label class="schalter"><input type="radio" name="kreis" value="<?= e($k) ?>"<?= $a['kreis'] === $k ? ' checked' : '' ?>> <?= e($t) ?></label>
    <?php endforeach; ?>
  </div>
  <p class="leise">Mitgliedsstatus:</p>
  <div class="auswahl-zeile">
    <?php foreach (rundmail_status_liste() as $s): ?>
      <label class="schalter"><input type="checkbox" name="status[]" value="<?= e($s) ?>"<?= in_array($s, (array)$a['status'], true) ? ' checked' : '' ?>> <?= e($s === '' ? 'ohne Status' : $s) ?></label>
    <?php endforeach; ?>
  </div>
  <div class="auswahl-zeile">
    <label class="schalter"><input type="checkbox" name="nur_pacht" value="1"<?= $a['nur_pacht'] ? ' checked' : '' ?>> nur Mitglieder mit Pacht</label>
    <label class="schalter"><input type="checkbox" name="kinder" value="1"<?= $a['kinder'] ? ' checked' : '' ?>> Kinder mitnehmen</label>
  </div>
  <p class="leise">Haben mehrere Mitglieder dieselbe Adresse (z. B. ein Paar), geht nur eine E-Mail an sie. Im nächsten Schritt lassen sich einzelne Empfänger noch abwählen.</p>

  <h2>Was?</h2>
  <label class="ganz">Betreff <input type="text" name="betreff" maxlength="250" value="<?= e($w['betreff']) ?>" required></label>
  <label class="ganz">Text
    <textarea name="text" rows="14" maxlength="<?= RUNDMAIL_TEXT_HOECHSTENS ?>" required><?= e($w['text']) ?></textarea>
    <span class="leise">Platzhalter: <?= implode(' · ', array_map(fn($k, $t) => '<code>{' . e($k) . '}</code> ' . e($t), array_keys(RUNDMAIL_PLATZHALTER), RUNDMAIL_PLATZHALTER)) ?></span></label>
  <label class="ganz">Anhang (freiwillig, höchstens <?= number_format(RUNDMAIL_ANHANG_HOECHSTENS / 1_000_000, 0, ',', '.') ?> MB, z. B. PDF)
    <input type="file" name="anhang"></label>
  <?php if ($anhangName !== ''): ?>
    <label class="schalter"><input type="checkbox" name="anhang_weg" value="1"> Anhang „<?= e($anhangName) ?>" entfernen</label>
  <?php endif; ?>

  <h2>Absender</h2>
  <div class="zweispaltig">
    <label>Absender-Name <input type="text" name="absender_name" maxlength="150" value="<?= e($w['absender_name']) ?>"></label>
    <label>Antworten gehen an (freiwillig) <input type="email" name="antwort_an" maxlength="250" value="<?= e($w['antwort_an']) ?>" placeholder="z. B. vorstand@…"></label>
  </div>
  <p class="leise">Verschickt wird über das Postfach <?= e(wert('absender_adresse')) ?> (Seite „Preise & Vereinsdaten").
    Steht bei „Antworten gehen an" eine Adresse, landen Antworten der Mitglieder dort.</p>
  <div class="knoepfe links"><button type="submit" class="knopf">Weiter: Empfänger prüfen</button>
    <a class="knopf leicht" href="<?= e(url(['seite' => 'rundmail', 'id' => $id ?: null])) ?>">Abbrechen</a></div>
</form>
<?php
    unset($_SESSION['rundmail_kopie_von']);
    return;
}

/* ================= Übersicht ================= */
if (!$id) {
    $liste = abfrage("SELECT r.id, r.angelegt, r.angelegt_von, r.betreff, r.versand_start, r.probe_gesendet,
        (SELECT COUNT(*) FROM vv_rundmail_empfaenger e WHERE e.rundmail = r.id AND e.aktiv = 1 AND e.email <> '') AS empfaenger,
        (SELECT COUNT(*) FROM vv_rundmail_empfaenger e WHERE e.rundmail = r.id AND e.gesendet IS NOT NULL) AS gesendet,
        (SELECT COUNT(*) FROM vv_rundmail_empfaenger e WHERE e.rundmail = r.id AND e.aktiv = 1 AND e.gesendet IS NULL AND e.fehler IS NOT NULL) AS fehler
        FROM vv_rundmail r WHERE r.verworfen IS NULL ORDER BY r.id DESC LIMIT 100");
    ?>
<h1>Rundmail</h1>
<p class="leise">E-Mails an einen ausgewählten Kreis von Mitgliedern – jede einzeln, mit Pause dazwischen
  (<?= e(wert('rundmail_pause')) ?> s, höchstens <?= e(wert('rundmail_je_stunde')) ?> pro Stunde; einstellbar unter „Preise & Vereinsdaten").</p>
<div class="knoepfe links"><a class="knopf" href="<?= e(url(['seite' => 'rundmail', 'neu' => 1])) ?>">Neue Rundmail</a></div>
<?php if ($liste): ?>
<div class="karte"><div class="tabellenrahmen"><table class="liste">
  <thead><tr><th>Angelegt</th><th>Betreff</th><th class="zahl">Empfänger</th><th>Stand</th></tr></thead>
  <tbody>
  <?php foreach ($liste as $z):
      $stand = $z['versand_start'] === null ? ($z['probe_gesendet'] ? 'Probe verschickt' : 'Entwurf')
          : ((int)$z['gesendet'] + (int)$z['fehler'] >= (int)$z['empfaenger']
              ? 'verschickt' . ((int)$z['fehler'] ? ', ' . (int)$z['fehler'] . ' Fehler' : '')
              : 'läuft: ' . (int)$z['gesendet'] . ' von ' . (int)$z['empfaenger']); ?>
    <tr><td><?= e(zeitpunkt($z['angelegt'])) ?></td>
      <td><a href="<?= e(url(['seite' => 'rundmail', 'id' => $z['id']])) ?>"><?= e($z['betreff']) ?></a></td>
      <td class="zahl"><?= (int)$z['empfaenger'] ?></td>
      <td><span class="etikett<?= $stand === 'verschickt' ? ' gut' : (str_contains($stand, 'Fehler') ? ' warnung' : '') ?>"><?= e($stand) ?></span></td></tr>
  <?php endforeach; ?>
  </tbody>
</table></div></div>
<?php else: ?>
<p>Noch keine Rundmail.</p>
<?php endif;
    return;
}

/* ================= Eine Rundmail ================= */
$r = rundmail_laden($id);
if (!$r) {
    echo '<h1>Rundmail</h1>' . hinweis('Diese Rundmail gibt es nicht.', 'fehler');
    return;
}
$empfaenger = rundmail_empfaenger($id);
$mitAdresse = array_values(array_filter($empfaenger, fn($e) => $e['email'] !== ''));
$ohneAdresse = array_values(array_filter($empfaenger, fn($e) => $e['email'] === ''));
$aktiv = array_values(array_filter($mitAdresse, fn($e) => $e['aktiv']));
$gesendet = count(array_filter($aktiv, fn($e) => $e['gesendet'] !== null));
$fehlgeschlagen = array_values(array_filter($aktiv, fn($e) => $e['gesendet'] === null && $e['fehler'] !== null));
$offen = count($aktiv) - $gesendet - count($fehlgeschlagen);
$begonnen = $r['versand_start'] !== null;
$verworfen = $r['verworfen'] !== null;
$auswahl = json_decode((string)$r['auswahl'], true) ?: [];
$beispiel = $aktiv[0] ?? ($mitAdresse[0] ?? null);
?>
<p><a href="<?= e(url(['seite' => 'rundmail'])) ?>">← alle Rundmails</a></p>
<h1><?= e($r['betreff']) ?></h1>
<?php if ($verworfen) echo hinweis('Diese Rundmail ist verworfen.', 'fehler'); ?>
<p class="leise">Angelegt <?= e(zeitpunkt($r['angelegt'])) ?><?= $r['angelegt_von'] !== '' ? ' von ' . e($r['angelegt_von']) : '' ?> ·
  <?= e(rundmail_auswahl_text($auswahl)) ?></p>

<div class="karte">
  <h2>Die E-Mail<?= $beispiel ? ' (so bekommt sie ' . e($beispiel['anzeige']) . ')' : '' ?></h2>
  <?php if ($beispiel): [$bBetreff, $bText] = rundmail_inhalt($r, $beispiel); ?>
  <p><b>Von:</b> <?= e(trim(($r['absender_name'] ?: wert('absender_name')) . ' <' . wert('absender_adresse') . '>')) ?>
    <?= $r['antwort_an'] !== '' ? '<br><b>Antworten an:</b> ' . e($r['antwort_an']) : '' ?>
    <br><b>Betreff:</b> <?= e($bBetreff) ?>
    <?= $r['anhang_name'] !== '' ? '<br><b>Anhang:</b> ' . e($r['anhang_name']) . ' (' . number_format(max(1, strlen((string)base64_decode((string)$r['anhang'])) / 1000), 0, ',', '.') . ' KB)' : '' ?></p>
  <pre class="mailtext"><?= e($bText) ?></pre>
  <?php endif; ?>
  <?php if (!$begonnen && !$verworfen): ?>
  <div class="knoepfe links"><a class="knopf leicht" href="<?= e(url(['seite' => 'rundmail', 'id' => $id, 'bearbeiten' => 1])) ?>">Text, Anhang oder Empfängerkreis ändern</a></div>
  <?php endif; ?>
</div>

<div class="karte" id="empfaenger">
  <h2>Empfänger: <?= count($aktiv) ?> E-Mail<?= count($aktiv) === 1 ? '' : 's' ?></h2>
  <?php if (!$begonnen && !$verworfen): ?>
  <p class="leise">Häkchen weg = bekommt diese Rundmail nicht. Danach „Auswahl speichern".</p>
  <form method="post">
    <?= formschutz_feld() ?><input type="hidden" name="aktion" value="auswahl">
  <?php endif; ?>
  <div class="tabellenrahmen"><table class="liste">
    <thead><tr><th></th><th>Name</th><th>E-Mail</th><th>Stand</th></tr></thead>
    <tbody>
    <?php foreach ($mitAdresse as $e): ?>
      <tr<?= $e['aktiv'] ? '' : ' class="leise"' ?>>
        <td><input type="checkbox" name="an[]" value="<?= e($e['id']) ?>"<?= $e['aktiv'] ? ' checked' : '' ?><?= $begonnen || $verworfen ? ' disabled' : '' ?> aria-label="<?= e($e['anzeige']) ?>"></td>
        <td><?= e($e['anzeige']) ?> <span class="leise">(<?= e(str_replace(',', ', ', $e['nummern'])) ?>)</span></td>
        <td><?= e($e['email']) ?></td>
        <td><?= $e['gesendet'] ? '<span class="etikett gut">verschickt</span>' : ($e['fehler'] ? '<span class="etikett warnung">Fehler</span>' : ($e['aktiv'] ? '' : 'abgewählt')) ?></td>
      </tr>
    <?php endforeach; ?>
    </tbody>
  </table></div>
  <?php if (!$begonnen && !$verworfen): ?>
    <div class="knoepfe links"><button type="submit" class="knopf leicht">Auswahl speichern</button></div>
  </form>
  <?php endif; ?>
  <?php if ($ohneAdresse): ?>
    <h3>Ohne gültige E-Mail-Adresse (<?= count($ohneAdresse) ?>)</h3>
    <p class="leise">Diese Mitglieder gehören zum Kreis, bekommen die Rundmail aber nicht – bei Bedarf per Post.</p>
    <ul class="warnliste"><?php foreach ($ohneAdresse as $e): ?><li><?= mitglied_verweis((string)$e['nummern']) ?></li><?php endforeach; ?></ul>
  <?php endif; ?>
</div>

<?php if (!$verworfen): ?>
<div class="karte" id="versand">
  <h2>Verschicken</h2>
  <?php if (!$begonnen): ?>
  <p><b>1. Probe:</b> geht an <?= e(wert('testadresse') ?: '(noch keine Adresse für Probe-E-Mails eingetragen)') ?>, mit den Angaben des ersten Empfängers.</p>
  <form method="post"><?= formschutz_feld() ?><input type="hidden" name="aktion" value="probe">
    <div class="knoepfe links"><button type="submit" class="knopf<?= $r['probe_gesendet'] ? ' leicht' : '' ?>"><?= $r['probe_gesendet'] ? 'Probe noch einmal schicken' : 'Probe-E-Mail schicken' ?></button></div>
  </form>
  <?php endif; ?>
  <?php if ($offen > 0): ?>
  <p><b><?= $begonnen ? 'Versand' : '2. An alle verschicken' ?>:</b> noch <?= $offen ?> von <?= count($aktiv) ?> offen.
    Zwischen zwei E-Mails <?= e(wert('rundmail_pause')) ?> Sekunden Pause, höchstens <?= e(wert('rundmail_je_stunde')) ?> pro Stunde.
    Die Seite macht von allein weiter, solange sie offen bleibt – bitte das Gerät so lange nicht in den Ruhezustand gehen lassen.
    Wird sie geschlossen, geht es später mit „Weiter verschicken" dort weiter, wo es aufgehört hat.</p>
  <?php if (!empty($_GET['weiter_senden'])): $warten = max(1, min(3600, (int)($_GET['warten'] ?? 5))); ?>
    <p class="hinweis ok" id="weiter-hinweis"><?= ($_GET['grund'] ?? '') === 'grenze'
        ? 'Die Stundengrenze ist erreicht. Es geht in <span id="sekunden">' . $warten . '</span> Sekunden von allein weiter.'
        : 'Bisher ' . $gesendet . ' verschickt – weiter in <span id="sekunden">' . $warten . '</span> Sekunden.' ?>
      <a href="<?= e(url(['seite' => 'rundmail', 'id' => $id])) ?>#versand">Anhalten</a></p>
  <?php endif; ?>
  <form method="post" id="senden-formular">
    <?= formschutz_feld() ?><input type="hidden" name="aktion" value="senden">
    <label class="schalter"><input type="checkbox" name="bestaetigt" value="1"<?= !empty($_GET['weiter_senden']) || $begonnen ? ' checked' : '' ?><?= $r['probe_gesendet'] ? '' : ' disabled' ?>>
      Die Probe-E-Mail ist angekommen und in Ordnung.</label>
    <div class="knoepfe links"><button type="submit" class="knopf"<?= $r['probe_gesendet'] ? '' : ' disabled' ?>><?= $begonnen ? 'Weiter verschicken' : 'Jetzt an alle verschicken' ?></button></div>
  </form>
  <?php if (!empty($_GET['weiter_senden'])): ?>
  <script>
  (function () {
    var rest = <?= (int)$warten ?>, anzeige = document.getElementById('sekunden');
    var uhr = setInterval(function () {
      rest--; if (anzeige) anzeige.textContent = Math.max(0, rest);
      if (rest <= 0) { clearInterval(uhr); document.getElementById('senden-formular').submit(); }
    }, 1000);
  })();
  </script>
  <?php endif; ?>
  <?php elseif ($begonnen && !$fehlgeschlagen): ?>
    <p class="hinweis ok">Alle <?= $gesendet ?> E-Mails sind verschickt.</p>
  <?php endif; ?>
  <?php if ($fehlgeschlagen): ?>
    <h3>Nicht zugestellt (<?= count($fehlgeschlagen) ?>)</h3>
    <ul class="warnliste"><?php foreach ($fehlgeschlagen as $e): ?><li><?= e($e['anzeige']) ?> (<?= e($e['email']) ?>): <?= e($e['fehler']) ?></li><?php endforeach; ?></ul>
    <form method="post"><?= formschutz_feld() ?><input type="hidden" name="aktion" value="nochmal">
      <div class="knoepfe links"><button type="submit" class="knopf leicht">Diese noch einmal versuchen</button></div></form>
  <?php endif; ?>
</div>
<?php endif; ?>

<div class="karte">
  <h2>Weiteres</h2>
  <div class="knoepfe links">
    <form method="post" class="eingebettet"><?= formschutz_feld() ?><input type="hidden" name="aktion" value="kopie">
      <button type="submit" class="knopf leicht">Als Vorlage für eine neue Rundmail nehmen</button></form>
    <?php if (!$begonnen && !$verworfen): ?>
    <form method="post" class="eingebettet"><?= formschutz_feld() ?><input type="hidden" name="aktion" value="verwerfen">
      <button type="submit" class="knopf leicht" onclick="return confirm('Diese Rundmail verwerfen?')">Rundmail verwerfen</button></form>
    <?php endif; ?>
  </div>
</div>
