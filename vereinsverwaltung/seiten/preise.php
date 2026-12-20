<?php
/* Preise & Vereinsdaten: alle Werte, die sich ändern können, an einer Stelle (seit 1.5.0). */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

if (werte_gespeichert() === null) {
    echo '<h1>Preise &amp; Vereinsdaten</h1>';
    echo hinweis('Für diese Seite fehlen noch drei Tabellen in der Datenbank. Bitte einmal in phpMyAdmin ausführen '
        . '(oben auf den Reiter <b>SQL</b> tippen, Text hineinkopieren, <b>OK</b>):', 'fehler');
    echo '<pre class="code">' . e(werte_tabelle_sql() . "\n" . abrechnung_tabellen_sql()) . '</pre>';
    echo '<p>Danach diese Seite neu laden.</p>';
    return;
}

$statusListe = alle_status();
$objektarten = alle_objektarten();

/** Geldbetrag aus dem Formular; '' = leer, null = Unsinn. */
$geld_lesen = function (string $feld): ?string {
    $z = eingabe_zahl($feld);
    if ($z === null) return '';
    if (is_nan($z) || $z < 0 || $z > 100000) return null;
    return rtrim(rtrim(number_format($z, 4, '.', ''), '0'), '.');
};

// Zu große Datei: PHP verwirft dann das ganze Formular (auch den Formschutz) – verständlich melden
if ($_SERVER['REQUEST_METHOD'] === 'POST' && !$_POST && (int)($_SERVER['CONTENT_LENGTH'] ?? 0) > 0) {
    meldung('Das Bild ist zu groß für den Server (erlaubt: ' . e((string)ini_get('post_max_size')) . '). Bitte ein kleineres Bild nehmen.', 'fehler');
    weiter(['seite' => 'preise'], 'bilder-hochladen');
}

if (speichern_angefragt()) {
    $fehler = [];
    $neu = [];
    $gruppe = eingabe('gruppe');

    // Logo / Unterschrift hochladen oder entfernen
    if ($gruppe === 'bild') {
        $k = eingabe('bild');
        if (isset(BILDER[$k])) {
            try {
                if (eingabe('aktion') === 'entfernen') {
                    wert_setzen($k, '');
                    protokollieren('geändert', 'vv_werte', BILDER[$k] . ' entfernt', [BILDER[$k] => 'Bild'], [BILDER[$k] => '']);
                    meldung(e(BILDER[$k]) . ' entfernt.');
                } else {
                    $wert = bild_annehmen($_FILES['datei'] ?? []);
                    if (!werte_spalte_reicht(strlen($wert))) {
                        throw new RuntimeException('Für Bilder ist die Tabelle noch zu klein. Bitte einmal in phpMyAdmin (Reiter <b>SQL</b>) ausführen und danach noch einmal hochladen:'
                            . '<pre class="code">' . e(werte_groesser_sql()) . '</pre>');
                    }
                    wert_setzen($k, $wert);
                    protokollieren('geändert', 'vv_werte', BILDER[$k] . ' hochgeladen', [], [BILDER[$k] => 'neues Bild (' . round(strlen($wert) * 3 / 4 / 1024) . ' KB)']);
                    meldung(e(BILDER[$k]) . ' gespeichert. Ab jetzt erscheint das Bild in allen neu angelegten Abrechnungen.');
                }
            } catch (RuntimeException $f) {
                // Meldungen aus bild_annehmen() sind Text; die SQL-Meldung oben enthält bewusst HTML
                meldung(str_contains($f->getMessage(), '<pre') ? $f->getMessage() : e($f->getMessage()), 'fehler');
            } catch (mysqli_sql_exception $f) {
                meldung(schreibfehler_text($f), 'fehler');
            }
        }
        weiter(['seite' => 'preise'], 'bilder-hochladen');
    }
    foreach (WERTE as $k => [$g, $titel, $art]) {
        if ($g !== $gruppe) continue;
        if ($art === 'passwort') {
            if (eingabe($k) !== '') $neu[$k] = (string)$_POST[$k]; // leer = altes behalten; Leerzeichen gehören zum Passwort
            continue;
        }
        $w = $art === 'lang' ? str_replace("\r\n", "\n", trim((string)($_POST[$k] ?? ''))) : eingabe($k);
        if ($art === 'geld') {
            $w = $geld_lesen($k);
            if ($w === null) { $fehler[] = '„' . $titel . '" ist kein gültiger Betrag.'; continue; }
        } elseif ($art === 'zahl' && $w !== '' && (!preg_match('/^\d+$/', $w) || (int)$w < 1 || (int)$w > 65535)) {
            $fehler[] = '„' . $titel . '" muss eine ganze Zahl sein.'; continue;
        } elseif ($k === 'rundmail_pause' && ($w === '' || (int)$w < 1 || (int)$w > 600)) {
            $fehler[] = '„' . $titel . '" muss zwischen 1 und 600 liegen.'; continue;
        } elseif ($k === 'rundmail_je_stunde' && ($w === '' || (int)$w < 1 || (int)$w > 5000)) {
            $fehler[] = '„' . $titel . '" muss zwischen 1 und 5000 liegen.'; continue;
        } elseif ($g === 'bilder' && $art === 'zahl' && ($w === '' || (int)$w < 10 || (int)$w > 80)) {
            $fehler[] = '„' . $titel . '" muss zwischen 10 und 80 liegen.'; continue;
        } elseif (str_starts_with($art, 'auswahl:') && !in_array($w, explode('|', substr($art, 8)), true)) {
            $fehler[] = '„' . $titel . '" ist keine der möglichen Angaben.'; continue;
        } elseif ($art === 'email' && $w !== '' && !filter_var($w, FILTER_VALIDATE_EMAIL)) {
            $fehler[] = '„' . $titel . '" ist keine gültige E-Mail-Adresse.'; continue;
        } elseif ($k === 'verein_iban' && $w !== '') {
            $w = strtoupper(preg_replace('/\s+/', '', $w));
            if (!iban_gueltig($w)) { $fehler[] = 'Die IBAN des Vereins stimmt nicht (Prüfziffer).'; continue; }
        } elseif ($k === 'glaeubiger_id' && $w !== '') {
            $w = strtoupper(preg_replace('/\s+/', '', $w));
            if (!glaeubiger_id_gueltig($w)) { $fehler[] = 'Die Gläubiger-ID stimmt nicht (Prüfziffer).'; continue; }
        } elseif ($k === 'verein_bic' && $w !== '') {
            $w = strtoupper(preg_replace('/\s+/', '', $w));
            if (!preg_match('/^[A-Z]{6}[A-Z0-9]{2}([A-Z0-9]{3})?$/', $w)) { $fehler[] = 'Die BIC hat nicht das richtige Format.'; continue; }
        } elseif ($k === 'beitrag_verwendung' && mb_strlen($w) > 140) {
            $fehler[] = 'Der Verwendungszweck ist länger als 140 Zeichen.'; continue;
        }
        $neu[$k] = $w;
    }
    if ($gruppe === 'preise') {
        foreach ($statusListe as $i => $s) {
            $w = $geld_lesen('beitrag_' . $i);
            if ($w === null) { $fehler[] = 'Der Beitrag für „' . $s . '" ist kein gültiger Betrag.'; continue; }
            $neu[WERT_BEITRAG . $s] = $w;
        }
        foreach ($objektarten as $i => $o) {
            $w = $geld_lesen('pacht_' . $i);
            if ($w === null) { $fehler[] = 'Die Pacht für „' . $o . '" ist kein gültiger Betrag.'; continue; }
            $neu[WERT_PACHT . $o] = $w;
        }
    }

    if ($fehler) {
        foreach ($fehler as $f) meldung(e($f), 'fehler');
        meldung('Es wurde nichts gespeichert. Deine Eingaben stehen noch im Formular – bitte korrigieren und noch einmal speichern.', 'fehler');
        $_SESSION['preise_eingabe'] = array_diff_key($_POST, ['smtp_passwort' => 1, 'formschutz' => 1]);
    } else {
        try {
            $vorher = [];
            $nachher = [];
            transaktion(function () use ($neu, &$vorher, &$nachher) {
                foreach ($neu as $k => $w) {
                    if (gleich(wert($k), $w) && array_key_exists($k, werte_gespeichert() ?? [])) continue;
                    $geheim = (WERTE[$k][2] ?? '') === 'passwort';
                    $vorher[$k] = $geheim ? '•••' : wert($k);
                    $nachher[$k] = $geheim ? '(neu gesetzt)' : $w;
                    wert_setzen($k, $w);
                }
                if ($nachher) protokollieren('geändert', 'vv_werte', 'Preise & Vereinsdaten', $vorher, $nachher);
            });
            werte_gespeichert(true);

            // Auf Wunsch die neuen Preise gleich in die Zähler bzw. Stellplätze übertragen
            $zusatz = '';
            if ($gruppe === 'preise' && !empty($_POST['strom_uebertragen']) && wert_geld('strompreis') !== null) {
                $zusatz .= ' ' . strompreis_uebertragen((float)wert('strompreis'));
            }
            if ($gruppe === 'preise' && !empty($_POST['pacht_uebertragen'])) {
                $zusatz .= ' ' . pacht_uebertragen($objektarten);
            }
            meldung(($nachher ? 'Gespeichert.' : 'Es hatte sich nichts geändert.') . $zusatz);
        } catch (mysqli_sql_exception $f) {
            meldung(schreibfehler_text($f), 'fehler');
        }
    }
    weiter(['seite' => 'preise'], $gruppe);
}

/** Strompreis bei allen Zählern eintragen und die Beträge neu rechnen. */
function strompreis_uebertragen(float $preis): string
{
    $zaehler = abfrage('SELECT sort, zaehler_alt, zaehler_neu, faktor, preis_kWh, betrag FROM tbl_stromzaehler');
    $geaendert = 0;
    transaktion(function () use ($zaehler, $preis, &$geaendert) {
        foreach ($zaehler as $z) {
            [, $betrag] = strom_berechnen((int)$z['zaehler_alt'], (int)$z['zaehler_neu'], (float)$z['faktor'], $preis);
            if (gleich($z['preis_kWh'], $preis) && gleich($z['betrag'], $betrag)) continue;
            ausfuehren('UPDATE tbl_stromzaehler SET preis_kWh = ?, betrag = ? WHERE sort = ? LIMIT 1',
                [number_format($preis, 2, '.', ''), number_format($betrag, 2, '.', ''), $z['sort']]);
            $geaendert++;
        }
        if ($geaendert) protokollieren('geändert', 'tbl_stromzaehler', 'Strompreis bei allen Zählern', [],
            ['Preis je kWh' => number_format($preis, 2, ',', '.') . ' €', 'Zähler' => $geaendert]);
    });
    return $geaendert ? "Strompreis bei $geaendert Zählern eingetragen, Beträge neu berechnet." : 'Alle Zähler hatten den Strompreis schon.';
}

/** Jahrespacht je Objektart bei den Stellplätzen eintragen (nur Objektarten mit Preis). */
function pacht_uebertragen(array $objektarten): string
{
    $geaendert = 0;
    transaktion(function () use ($objektarten, &$geaendert) {
        $nachher = [];
        foreach ($objektarten as $o) {
            $preis = wert_geld(WERT_PACHT . $o);
            if ($preis === null) continue;
            $n = ausfuehren('UPDATE tbl_stellplaetze SET jahrespacht = ? WHERE objekt = ? AND jahrespacht <> ?',
                [number_format($preis, 2, '.', ''), $o, number_format($preis, 2, '.', '')]);
            if ($n) $nachher[$o] = number_format($preis, 2, ',', '.') . ' € (' . $n . ' Plätze)';
            $geaendert += $n;
        }
        if ($nachher) protokollieren('geändert', 'tbl_stellplaetze', 'Jahrespacht je Objektart', [], $nachher);
    });
    return $geaendert ? "Jahrespacht bei $geaendert Stellplätzen eingetragen." : 'Alle Stellplätze hatten die Jahrespacht schon.';
}

// Nach einem Fehler: das Eingegebene wieder anzeigen statt der gespeicherten Werte
$eingabe = $_SESSION['preise_eingabe'] ?? [];
unset($_SESSION['preise_eingabe']);

/** Wert fürs Formular: nach einem Fehler das Eingegebene, sonst das Gespeicherte. */
function formwert(string $feld, string $gespeichert, bool $zahl = false): string
{
    $e = $GLOBALS['eingabe'] ?? [];
    if (isset($e[$feld]) && ($e['gruppe'] ?? '') !== '') return (string)$e[$feld];
    return $zahl ? zahl_fuer_eingabe($gespeichert) : $gespeichert;
}

/** Ein Eingabefeld für einen Wert aus WERTE. */
function wert_feld(string $k): string
{
    [, $titel, $art, , $erklaerung] = WERTE[$k];
    $w = formwert($k, wert($k), $art === 'geld');
    $hilfe = $erklaerung !== '' ? '<span class="leise">' . e($erklaerung) . '</span>' : '';
    if ($art === 'lang') {
        return '<label class="ganz">' . e($titel) . '<textarea name="' . e($k) . '" rows="' . (str_starts_with($k, 'verein') || str_contains($k, 'mail') ? 7 : 4) . '">' . e($w) . '</textarea>' . $hilfe . '</label>';
    }
    if ($art === 'passwort') {
        $gesetzt = $w !== '';
        return '<label>' . e($titel) . '<input type="password" name="' . e($k) . '" autocomplete="new-password" placeholder="'
            . ($gesetzt ? 'gespeichert – leer lassen, um es zu behalten' : 'noch nicht eingetragen') . '">' . $hilfe . '</label>';
    }
    if (str_starts_with($art, 'auswahl:')) {
        $moeglich = explode('|', substr($art, 8));
        return auswahl($k, $titel, $w, array_combine($moeglich, $moeglich)) . $hilfe;
    }
    if ($art === 'zahl') {
        return '<label>' . e($titel) . '<input type="text" inputmode="numeric" name="' . e($k) . '" value="' . e($w) . '">' . $hilfe . '</label>';
    }
    if ($art === 'geld') {
        return '<label>' . e($titel) . '<span class="mit-einheit"><input type="text" inputmode="decimal" name="' . e($k) . '" value="'
            . e($w) . '"> €</span>' . $hilfe . '</label>';
    }
    return '<label' . (in_array($k, ['beitrag_betreff', 'beitrag_mail_betreff', 'beitrag_verwendung', 'verein_ruecksende'], true) ? ' class="ganz"' : '') . '>'
        . e($titel) . '<input type="' . ($art === 'email' ? 'email' : 'text') . '" name="' . e($k) . '" value="' . e($w) . '">' . $hilfe . '</label>';
}

function gruppe_formular(string $gruppe, string $vorne = '', string $hinten = ''): string
{
    $html = '<form method="post" class="karte bearbeiten" id="' . e($gruppe) . '">' . formschutz_feld()
        . '<input type="hidden" name="gruppe" value="' . e($gruppe) . '"><h2>' . e(WERTE_GRUPPEN[$gruppe]) . '</h2>' . $vorne . '<div class="raster">';
    foreach (WERTE as $k => $d) if ($d[0] === $gruppe) $html .= wert_feld($k);
    return $html . '</div>' . $hinten . '<div class="knoepfe"><button type="submit" class="knopf">Speichern</button></div></form>';
}

$anzahlJeStatus = [];
foreach (abfrage('SELECT status, COUNT(*) AS n FROM tbl_mitglieder GROUP BY status') as $z) $anzahlJeStatus[trim((string)$z['status'])] = (int)$z['n'];
$anzahlJeObjekt = [];
foreach (abfrage_still('SELECT objekt, COUNT(*) AS n FROM tbl_stellplaetze GROUP BY objekt') ?? [] as $z) $anzahlJeObjekt[trim((string)$z['objekt'])] = (int)$z['n'];

$beitraege = '<h3>Jahresbeitrag je Mitgliedsstatus</h3><p class="leise">Leer = dieser Status zahlt keinen Beitrag. '
    . 'Mitglieder mit dem Personenstand „Kind" zahlen nie einen Beitrag (wie bisher).</p><div class="raster">';
foreach ($statusListe as $i => $s) {
    $beitraege .= '<label>' . e($s) . ' <span class="leise">(' . ($anzahlJeStatus[$s] ?? 0) . (($anzahlJeStatus[$s] ?? 0) === 1 ? ' Mitglied' : ' Mitglieder') . ')</span>'
        . '<span class="mit-einheit"><input type="text" inputmode="decimal" name="beitrag_' . $i . '" value="'
        . e(formwert('beitrag_' . $i, wert(WERT_BEITRAG . $s), true)) . '"> €</span></label>';
}
$beitraege .= '</div>';
if ($objektarten) {
    $beitraege .= '<h3>Jahrespacht je Objektart (ganzer Platz, 12 Monate)</h3><p class="leise">Anteil und Monate stehen weiter beim einzelnen Stellplatz.</p><div class="raster">';
    foreach ($objektarten as $i => $o) {
        $beitraege .= '<label>' . e($o) . ' <span class="leise">(' . ($anzahlJeObjekt[$o] ?? 0) . (($anzahlJeObjekt[$o] ?? 0) === 1 ? ' Platz' : ' Plätze') . ')</span>'
            . '<span class="mit-einheit"><input type="text" inputmode="decimal" name="pacht_' . $i . '" value="'
            . e(formwert('pacht_' . $i, wert(WERT_PACHT . $o), true)) . '"> €</span></label>';
    }
    $beitraege .= '</div>';
}
$beitraege .= '<h3>Weitere Preise</h3>';
$uebertragen = '<label class="schalter"><input type="checkbox" name="strom_uebertragen" value="1"> Strompreis bei allen Stromzählern eintragen und die Beträge neu berechnen</label>'
    . ($objektarten ? '<label class="schalter"><input type="checkbox" name="pacht_uebertragen" value="1"> Jahrespacht bei allen Stellplätzen der jeweiligen Objektart eintragen</label>' : '');
?>
<h1>Preise &amp; Vereinsdaten</h1>
<p class="leise">Hier steht alles, was sich im Lauf der Zeit ändern kann. Ein schon angelegter Abrechnungslauf behält die Werte,
  mit denen er angelegt wurde.</p>
<nav class="sprungmarken">
  <?php foreach (WERTE_GRUPPEN as $g => $name): ?><a href="#<?= e($g) ?>"><?= e($name) ?></a><?php endforeach; ?>
</nav>
<?= gruppe_formular('preise', $beitraege, $uebertragen) ?>
<?= gruppe_formular('verein') ?>
<div class="karte" id="bilder-hochladen">
  <h2>Logo und Unterschrift</h2>
  <p class="leise">JPEG oder PNG, höchstens 2 MB. Die Bilder werden in der Datenbank gespeichert und erscheinen in allen Briefen
    neu angelegter Abrechnungen. Für die Unterschrift: auf weißem Papier unterschreiben, abfotografieren oder einscannen und eng zuschneiden.</p>
  <div class="bilder-raster">
  <?php foreach (BILDER as $k => $name): [$typ, $daten] = bild_zerlegen(wert($k)); ?>
    <div class="bild-feld">
      <h3><?= e($name) ?></h3>
      <?php if ($daten !== ''): ?>
        <img src="data:image/<?= $typ === 'png' ? 'png' : 'jpeg' ?>;base64,<?= base64_encode($daten) ?>" alt="<?= e($name) ?>" class="bild-vorschau">
      <?php else: ?>
        <p class="leise">Noch kein Bild.</p>
      <?php endif; ?>
      <form method="post" enctype="multipart/form-data" class="bearbeiten">
        <?= formschutz_feld() ?><input type="hidden" name="gruppe" value="bild"><input type="hidden" name="bild" value="<?= e($k) ?>">
        <label><?= $daten !== '' ? 'Anderes Bild wählen' : 'Bild wählen' ?><input type="file" name="datei" accept="image/jpeg,image/png"></label>
        <div class="knoepfe links"><button type="submit" class="knopf">Hochladen</button></div>
      </form>
      <?php if ($daten !== ''): ?>
      <form method="post">
        <?= formschutz_feld() ?><input type="hidden" name="gruppe" value="bild"><input type="hidden" name="bild" value="<?= e($k) ?>"><input type="hidden" name="aktion" value="entfernen">
        <button type="submit" class="knopf leicht klein">Bild entfernen</button>
      </form>
      <?php endif; ?>
    </div>
  <?php endforeach; ?>
  </div>
</div>
<?= gruppe_formular('bilder') ?>
<?= gruppe_formular('versand', '<p class="leise">Die Zugangsdaten des IONOS-Postfachs bleiben in der Datenbank des Vereins; sie stehen in keiner Datei der App.</p>') ?>
<?= gruppe_formular('beitraege', '<p class="leise">Platzhalter, die beim Erstellen ersetzt werden: ' . e(PLATZHALTER_HILFE) . '</p>') ?>
