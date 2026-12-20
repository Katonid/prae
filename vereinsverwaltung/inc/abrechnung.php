<?php
/*
 * Abrechnungen (seit 1.5.0) – ersetzt die Shell-Skripte und den
 * LibreOffice-Serienbrief: berechnen → als Lauf festschreiben → Briefe als
 * PDF → E-Mail bzw. Briefpost → SEPA-Lastschriftdatei.
 *
 * Ein Lauf ist eine eingefrorene Momentaufnahme: Beträge, Anschriften,
 * Bankdaten und Brieftexte werden beim Anlegen kopiert. Spätere Änderungen
 * an Mitgliedern oder Preisen ändern einen angelegten Lauf nicht – Brief,
 * E-Mail und Lastschrift passen dadurch immer zusammen.
 *
 * Die alten Tabellen (tbl_beitraege, tbl_abbuchung, …) werden NICHT
 * angefasst. So können altes und neues Verfahren parallel laufen.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

const ABRECHNUNG_ARTEN = [
    'beitraege' => 'Mitgliedsbeiträge und Mieten',
    // 'pacht', 'strom', 'arbeitsstunden' folgen
];
const MAILS_JE_SCHRITT = 10;

function abrechnung_tabellen_sql(): string
{
    $d = einstellungen()['db_name'] ?? 'kermel';
    return "CREATE TABLE IF NOT EXISTS $d.vv_abrechnung (\n"
         . "  id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,\n"
         . "  art VARCHAR(20) NOT NULL,\n"
         . "  jahr INT NOT NULL,\n"
         . "  briefdatum DATE NOT NULL,\n"
         . "  abbuchung DATE NOT NULL,\n"
         . "  angelegt DATETIME NOT NULL,\n"
         . "  angelegt_von VARCHAR(150) NOT NULL DEFAULT '',\n"
         . "  daten MEDIUMTEXT NOT NULL,\n"
         . "  probe_gesendet DATETIME NULL,\n"
         . "  sepa_erstellt DATETIME NULL,\n"
         . "  erst_erledigt DATETIME NULL,\n"
         . "  verworfen DATETIME NULL\n"
         . ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;\n"
         . "CREATE TABLE IF NOT EXISTS $d.vv_abrechnung_posten (\n"
         . "  id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,\n"
         . "  lauf INT NOT NULL,\n"
         . "  mitgliedsnr VARCHAR(10) NOT NULL,\n"
         . "  summe DECIMAL(10,2) NOT NULL,\n"
         . "  versand VARCHAR(10) NOT NULL,\n"
         . "  mail_gesendet DATETIME NULL,\n"
         . "  mail_fehler VARCHAR(255) NULL,\n"
         . "  daten MEDIUMTEXT NOT NULL,\n"
         . "  INDEX (lauf)\n"
         . ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;";
}

function abrechnung_tabellen_da(): bool
{
    return abfrage_still('SELECT 1 FROM vv_abrechnung_posten LIMIT 1') !== null
        && abfrage_still('SELECT 1 FROM vv_abrechnung LIMIT 1') !== null;
}

/** Cent-genau runden, damit Summen nicht um 0,01 € abweichen. */
function cent(float $betrag): float
{
    return round($betrag + 0.0, 2);
}

function ist_kind($personenstand): bool
{
    return mb_strtolower(trim((string)$personenstand)) === 'kind';
}

function erstlastschrift_ja($wert): bool
{
    return ja_nein($wert) === 'ja';
}

function mail_adresse($wert): string
{
    $w = trim((string)$wert);
    return filter_var($w, FILTER_VALIDATE_EMAIL) ? $w : '';
}

/**
 * Beiträge berechnen – wie bisher qry_01 bis qry_03, nur mit den Preisen
 * aus „Preise & Vereinsdaten":
 *  - Jahresbeitrag je Status; Kinder (Personenstand „Kind") zahlen nichts,
 *    Status ohne eingetragenen Beitrag werden nicht abgerechnet.
 *  - dazu je Schließfach, Liegenfach und Torsender die Jahresmiete.
 *  - Bankverbindung: fehlt einem Mitglied das Mandat, wird das Mandat eines
 *    anderen Mitglieds mit derselben IBAN genommen (Partner) – wie qry_02.
 *
 * @return array{posten: array, warnungen: array, fehlt: array}
 */
function beitraege_berechnen(): array
{
    $fehlt = [];
    foreach (['miete_schliessfach', 'miete_liegenfach', 'miete_torsender'] as $k) {
        if (wert_geld($k) === null) $fehlt[] = WERTE[$k][1];
    }
    $preise = [];
    foreach (alle_status() as $s) {
        $b = beitrag_fuer($s);
        if ($b !== null) $preise[$s] = $b;
    }
    if (!$preise) $fehlt[] = 'Jahresbeitrag für mindestens einen Mitgliedsstatus';

    $mitglieder = abfrage('SELECT mitgliedsnr, anrede, name, vorname, adresse, plz, ort, email, personenstand, status,
        iban, bic, inhaber_name, inhaber_vorname, mandat, ausgestellt, erstlastschrift FROM tbl_mitglieder');

    // Fächer und Sender je Mitglied zählen (wie bisher: jede Zeile mit Mitgliedsnummer)
    $anzahl = ['schliessfach' => [], 'liegenfach' => [], 'torsender' => []];
    foreach (['schliessfach' => 'tbl_schliessfaecher', 'liegenfach' => 'tbl_liegenfaecher', 'torsender' => 'tbl_torsender'] as $art => $tabelle) {
        foreach (abfrage_still("SELECT mitgliedsnr, COUNT(*) AS anzahl FROM `$tabelle`
                 WHERE mitgliedsnr IS NOT NULL AND mitgliedsnr <> '' GROUP BY mitgliedsnr") ?? [] as $z) {
            $anzahl[$art][trim((string)$z['mitgliedsnr'])] = (int)$z['anzahl'];
        }
    }

    // Mandate nach IBAN – für Partner mit gemeinsamem Konto
    $mandatNachIban = [];
    foreach ($mitglieder as $m) {
        $iban = strtoupper(preg_replace('/\s+/', '', (string)$m['iban']));
        if ($iban !== '' && trim((string)$m['mandat']) !== '' && !ist_kind($m['personenstand']) && !isset($mandatNachIban[$iban])) {
            $mandatNachIban[$iban] = $m;
        }
    }

    $miete = ['schliessfach' => wert_geld('miete_schliessfach') ?? 0.0, 'liegenfach' => wert_geld('miete_liegenfach') ?? 0.0, 'torsender' => wert_geld('miete_torsender') ?? 0.0];
    $bezeichnung = ['schliessfach' => 'Miete Schließfach', 'liegenfach' => 'Miete Liegenfach', 'torsender' => 'Miete Torsender'];

    $posten = [];
    $warnungen = [];
    foreach ($mitglieder as $m) {
        $nr = trim((string)$m['mitgliedsnr']);
        $status = trim((string)$m['status']);
        $hatFaecher = ($anzahl['schliessfach'][$nr] ?? 0) + ($anzahl['liegenfach'][$nr] ?? 0) + ($anzahl['torsender'][$nr] ?? 0);
        if (ist_kind($m['personenstand']) || !isset($preise[$status])) {
            if ($hatFaecher) {
                $warnungen[] = [$nr, 'hat ' . $hatFaecher . ' Fach/Sender, wird aber nicht abgerechnet ('
                    . (ist_kind($m['personenstand']) ? 'Kind' : 'kein Beitrag für „' . ($status ?: 'ohne Status') . '"') . ').'];
            }
            continue;
        }
        $zeilen = [['Jahresbeitrag', $status, cent($preise[$status])]];
        foreach ($miete as $art => $preis) {
            $n = $anzahl[$art][$nr] ?? 0;
            if ($n > 0) $zeilen[] = [$bezeichnung[$art], $n . ' × ' . euro($preis), cent($n * $preis)];
        }
        $summe = cent(array_sum(array_column($zeilen, 2)));

        // Bankverbindung
        $iban = strtoupper(preg_replace('/\s+/', '', (string)$m['iban']));
        $quelle = $m;
        $hinweise = [];
        if ($iban !== '' && trim((string)$m['mandat']) === '' && isset($mandatNachIban[$iban])) {
            $quelle = $mandatNachIban[$iban];
            $hinweise[] = 'Mandat von Nr. ' . $quelle['mitgliedsnr'] . ' (gleiches Konto)';
        }
        $mandat = trim((string)$quelle['mandat']);
        $lastschrift = $iban !== '' && $mandat !== '';
        $probleme = [];
        if ($iban === '') $probleme[] = 'keine IBAN';
        elseif (!iban_gueltig($iban)) { $probleme[] = 'IBAN ungültig'; $lastschrift = false; }
        if ($iban !== '' && $mandat === '') $probleme[] = 'kein Mandat';
        $mandatDatum = als_datum($quelle['ausgestellt']);
        if ($lastschrift && !$mandatDatum) { $probleme[] = 'Mandatsdatum fehlt'; $lastschrift = false; }
        $inhaber = trim($quelle['inhaber_vorname'] . ' ' . $quelle['inhaber_name']) ?: trim($m['vorname'] . ' ' . $m['name']);

        $mail = mail_adresse($m['email']);
        if (trim((string)$m['adresse']) === '' || trim((string)$m['plz'] . $m['ort']) === '') {
            $probleme[] = 'Anschrift unvollständig';
        }
        if (!$lastschrift) $hinweise[] = 'zahlt per Überweisung';
        foreach ($probleme as $p) $warnungen[] = [$nr, $p . ($lastschrift ? '' : ' – keine Lastschrift, der Brief bittet um Überweisung') . '.'];

        $posten[] = [
            'mitgliedsnr' => $nr,
            'anrede' => trim((string)$m['anrede']),
            'name' => trim((string)$m['name']),
            'vorname' => trim((string)$m['vorname']),
            'adresse' => trim((string)$m['adresse']),
            'plz' => trim((string)$m['plz']),
            'ort' => trim((string)$m['ort']),
            'email' => $mail,
            'status' => $status,
            'zeilen' => $zeilen,
            'summe' => $summe,
            'versand' => $mail !== '' ? 'email' : 'brief',
            'lastschrift' => $lastschrift,
            'iban' => $iban,
            'bic' => strtoupper(preg_replace('/\s+/', '', (string)$quelle['bic'])),
            'inhaber' => $inhaber,
            'mandat' => $mandat,
            'mandat_datum' => $mandatDatum ? $mandatDatum->format('Y-m-d') : '',
            'mandat_von' => trim((string)$quelle['mitgliedsnr']),
            'erst' => $lastschrift && erstlastschrift_ja($quelle['erstlastschrift']),
            'hinweise' => $hinweise,
        ];
    }
    nach_namen_sortieren($posten);
    return ['posten' => $posten, 'warnungen' => $warnungen, 'fehlt' => $fehlt];
}

/** Was ein Lauf für Briefe und Lastschrift braucht, aber noch fehlt. */
function vereinsdaten_fehlen(): array
{
    $fehlt = [];
    foreach (['verein_name', 'verein_briefkopf', 'verein_ruecksende', 'kassenwart_name'] as $k) {
        if (trim(wert($k)) === '') $fehlt[] = WERTE[$k][1];
    }
    if (!iban_gueltig(wert('verein_iban'))) $fehlt[] = WERTE['verein_iban'][1] . ' (fehlt oder ungültig)';
    if (!glaeubiger_id_gueltig(wert('glaeubiger_id'))) $fehlt[] = WERTE['glaeubiger_id'][1] . ' (fehlt oder ungültig)';
    return $fehlt;
}

/** Alle Werte, die ein Lauf festhält (Texte und Vereinsdaten zum Zeitpunkt des Anlegens). */
function lauf_werte_einfrieren(string $art): array
{
    $werte = [];
    foreach (WERTE as $k => $d) {
        if (in_array($d[0], ['verein', $art], true)) $werte[$k] = wert($k);
    }
    return $werte;
}

/** Lauf anlegen: Berechnung festschreiben. Liefert die Nummer des Laufs. */
function lauf_anlegen(string $art, int $jahr, string $briefdatum, string $abbuchung, array $posten): int
{
    return transaktion(function () use ($art, $jahr, $briefdatum, $abbuchung, $posten) {
        // Sperre gegen doppelte Läufe (auch wenn zwei gleichzeitig anlegen)
        $da = abfrage('SELECT id FROM vv_abrechnung WHERE art = ? AND jahr = ? AND verworfen IS NULL FOR UPDATE', [$art, $jahr]);
        if ($da) throw new RuntimeException('Für ' . $jahr . ' gibt es schon einen Lauf (Nr. ' . $da[0]['id'] . '). Ihn erst verwerfen, wenn er neu angelegt werden soll.');
        $daten = ['werte' => lauf_werte_einfrieren($art)];
        abfrage('INSERT INTO vv_abrechnung (art, jahr, briefdatum, abbuchung, angelegt, angelegt_von, daten) VALUES (?, ?, ?, ?, NOW(), ?, ?)',
            [$art, $jahr, $briefdatum, $abbuchung, wer(), json_encode($daten, JSON_UNESCAPED_UNICODE)]);
        $id = (int)db()->insert_id;
        foreach ($posten as $p) {
            abfrage('INSERT INTO vv_abrechnung_posten (lauf, mitgliedsnr, summe, versand, daten) VALUES (?, ?, ?, ?, ?)',
                [$id, $p['mitgliedsnr'], number_format($p['summe'], 2, '.', ''), $p['versand'], json_encode($p, JSON_UNESCAPED_UNICODE)]);
        }
        $summe = array_sum(array_column($posten, 'summe'));
        protokollieren('angelegt', 'vv_abrechnung', 'Abrechnungslauf ' . $id . ': ' . ABRECHNUNG_ARTEN[$art] . ' ' . $jahr, [],
            ['Mitglieder' => count($posten), 'Summe' => number_format($summe, 2, ',', '.') . ' €', 'Abbuchung' => datum($abbuchung)]);
        return $id;
    });
}

function lauf_laden(int $id): ?array
{
    $z = abfrage('SELECT * FROM vv_abrechnung WHERE id = ?', [$id])[0] ?? null;
    if (!$z) return null;
    $z['daten'] = json_decode((string)$z['daten'], true) ?: [];
    return $z;
}

/** Posten eines Laufs, sortiert wie beim Anlegen. */
function lauf_posten(int $id, string $bedingung = '', array $werte = []): array
{
    $liste = [];
    foreach (abfrage('SELECT * FROM vv_abrechnung_posten WHERE lauf = ?' . $bedingung . ' ORDER BY id', [$id, ...$werte]) as $z) {
        $d = json_decode((string)$z['daten'], true) ?: [];
        // Versandweg aus der Spalte: er kann sich nach dem Anlegen ändern („Stattdessen als Brief")
        $liste[] = ['id' => (int)$z['id'], 'versand' => (string)$z['versand'], 'mail_gesendet' => $z['mail_gesendet'], 'mail_fehler' => $z['mail_fehler']] + $d;
    }
    return $liste;
}

/** Werte für die Platzhalter in Brief, E-Mail und Verwendungszweck. */
function platzhalter(array $lauf, array $p): array
{
    $w = $lauf['daten']['werte'];
    return [
        'jahr' => $lauf['jahr'],
        'abbuchung' => datum($lauf['abbuchung']),
        'mandat' => $p['mandat'],
        'mitgliedsnr' => $p['mitgliedsnr'],
        'vorname' => $p['vorname'],
        'name' => $p['name'],
        'summe' => euro($p['summe']),
        'vereins_iban' => iban_format($w['verein_iban'] ?? ''),
        'glaeubiger_id' => $w['glaeubiger_id'] ?? '',
        'unterschrift' => trim(($w['kassenwart_name'] ?? '') . "\n" . ($w['kassenwart_rolle'] ?? '') . "\n" . ($w['verein_name'] ?? '')),
    ];
}

/* ---------- Briefe als PDF ---------- */

function pdf_laden(): void
{
    if (!class_exists('FPDF', false)) {
        if (!defined('FPDF_FONTPATH')) define('FPDF_FONTPATH', __DIR__ . '/../lib/fpdf/font/');
        require_once __DIR__ . '/../lib/fpdf/fpdf.php';
    }
}

/** UTF-8 → Zeichensatz der PDF-Schriften (Windows-1252, mit €). */
function pdf_text(string $s): string
{
    $s = str_replace(["\u{2013}", "\u{2014}", "\u{201E}", "\u{201C}", "\u{201D}", "\u{2019}", "\u{00A0}"], ['-', '-', '"', '"', '"', "'", ' '], $s);
    $aus = @iconv('UTF-8', 'Windows-1252//TRANSLIT', $s);
    return $aus === false ? mb_convert_encoding($s, 'Windows-1252', 'UTF-8') : $aus;
}

/** Briefe als ein PDF (eine Seite je Brief). */
function briefe_pdf(array $lauf, array $postenListe): string
{
    pdf_laden();
    $pdf = new FPDF('P', 'mm', 'A4');
    $pdf->SetCreator(pdf_text('Vereinsverwaltung ' . FASSUNG));
    $pdf->SetTitle(pdf_text(ABRECHNUNG_ARTEN[$lauf['art']] . ' ' . $lauf['jahr']));
    $pdf->SetAutoPageBreak(true, 15);
    $pdf->SetMargins(25, 15, 20);
    foreach ($postenListe as $p) brief_seite($pdf, $lauf, $p);
    if (!$postenListe) { $pdf->AddPage(); $pdf->SetFont('Helvetica', '', 11); $pdf->Cell(0, 10, pdf_text('Keine Briefe.')); }
    return $pdf->Output('S');
}

/** Ein Brief im Aufbau der bisherigen Serienbriefe (Adressfeld nach DIN 5008 für Fensterumschläge). */
function brief_seite(FPDF $pdf, array $lauf, array $p): void
{
    $w = $lauf['daten']['werte'];
    $f = platzhalter($lauf, $p);
    $t = fn(string $s) => pdf_text($s);
    $pdf->AddPage();

    // Falzmarken (DIN 5008, Form B) und Lochmarke – zum Falten für den Fensterumschlag
    $pdf->SetDrawColor(150);
    foreach ([105, 148.5, 210] as $y) $pdf->Line(4, $y, $y === 148.5 ? 9 : 7, $y);
    $pdf->SetDrawColor(0);

    // Briefkopf oben rechts
    $pdf->SetFont('Helvetica', 'B', 9);
    $zeilen = array_values(array_filter(array_map('trim', preg_split('/\R/', (string)($w['verein_briefkopf'] ?? ''))), 'strlen'));
    $pdf->SetXY(125, 12);
    foreach ($zeilen as $i => $z) {
        if ($i === 1) $pdf->SetFont('Helvetica', '', 8);
        $pdf->SetX(125);
        $pdf->Cell(65, 3.8, $t($z), 0, 1);
    }

    // Absenderzeile und Anschrift (Adressfeld: 45 mm von oben, 20–25 mm von links)
    $pdf->SetFont('Helvetica', 'U', 7);
    $pdf->SetXY(25, 47);
    $pdf->Cell(80, 4, $t($w['verein_ruecksende'] ?? ''), 0, 1);
    $pdf->SetFont('Helvetica', '', 11);
    $pdf->SetXY(25, 54);
    foreach ([trim($p['vorname'] . ' ' . $p['name']), $p['adresse'], trim($p['plz'] . ' ' . $p['ort'])] as $z) {
        $pdf->SetX(25);
        $pdf->Cell(80, 5, $t($z), 0, 1);
    }

    // Datum rechtsbündig
    $ort = trim($w['verein_ort'] ?? '');
    $pdf->SetXY(25, max(95, $pdf->GetY() + 8));
    $pdf->Cell(165, 5, $t(($ort !== '' ? $ort . ', ' : '') . datum_lang($lauf['briefdatum'])), 0, 1, 'R');

    // Betreff, Anrede, Text
    $pdf->Ln(6);
    $pdf->SetFont('Helvetica', 'B', 11);
    $pdf->MultiCell(165, 5.5, $t(text_fuellen($w['beitrag_betreff'] ?? '', $f)), 0, 'L');
    $pdf->Ln(5);
    $pdf->SetFont('Helvetica', '', 11);
    $pdf->MultiCell(165, 5.5, $t(text_fuellen($w['beitrag_anrede'] ?? '', $f)));
    $pdf->Ln(2);
    $pdf->MultiCell(165, 5.5, $t(text_fuellen($w['beitrag_text'] ?? '', $f)), 0, 'L');
    $pdf->Ln(5);

    // Beträge
    $pdf->SetFont('Helvetica', 'B', 11);
    $pdf->Cell(165, 6, $t('Beträge für ' . $lauf['jahr'] . ' (Mitglied Nr. ' . $p['mitgliedsnr'] . '):'), 0, 1);
    $pdf->SetFont('Helvetica', '', 11);
    $linie = fn() => $pdf->Line(25, $pdf->GetY() + 1, 190, $pdf->GetY() + 1);
    $linie(); $pdf->Ln(3);
    foreach ($p['zeilen'] as [$was, $zusatz, $betrag]) {
        $pdf->Cell(130, 6, $t($was . ($zusatz !== '' ? ' (' . $zusatz . ')' : '')), 0, 0);
        $pdf->Cell(35, 6, $t(euro($betrag)), 0, 1, 'R');
    }
    $linie(); $pdf->Ln(3);
    $pdf->SetFont('Helvetica', 'B', 11);
    $pdf->Cell(130, 6, $t('Summe'), 0, 0);
    $pdf->Cell(35, 6, $t(euro($p['summe'])), 0, 1, 'R');
    $pdf->Ln(5);

    $pdf->SetFont('Helvetica', '', 11);
    $schluss = $p['lastschrift'] ? ($w['beitrag_lastschrift'] ?? '') : ($w['beitrag_ueberweisung'] ?? '');
    $pdf->MultiCell(165, 5.5, $t(text_fuellen($schluss, $f)), 0, 'L');
    $pdf->Ln(6);
    $pdf->MultiCell(165, 5.5, $t(text_fuellen($w['beitrag_gruss'] ?? '', $f)));
    $pdf->Ln(12);
    foreach ([$w['kassenwart_name'] ?? '', $w['kassenwart_rolle'] ?? ''] as $z) {
        if (trim($z) !== '') $pdf->Cell(165, 5.5, $t($z), 0, 1);
    }
}

/** Dateiname wie bisher in den Mitgliedsordnern: 2027-01-20__0012__Beitragsabrechnung.pdf */
function brief_dateiname(array $lauf, array $p): string
{
    return $lauf['briefdatum'] . '__' . $p['mitgliedsnr'] . '__Beitragsabrechnung.pdf';
}

/* ---------- SEPA-Lastschrift (pain.008.001.02) ---------- */

/** Nur Zeichen, die alle Banken im SEPA-Verfahren annehmen. */
function sepa_text(string $s, int $laenge): string
{
    $s = strtr($s, ['Ä' => 'Ae', 'Ö' => 'Oe', 'Ü' => 'Ue', 'ä' => 'ae', 'ö' => 'oe', 'ü' => 'ue', 'ß' => 'ss', '&' => '+']);
    $s = (string)@iconv('UTF-8', 'ASCII//TRANSLIT', $s);
    $s = preg_replace("/[^A-Za-z0-9 \\/\\-?:().,'+]/", '', $s);
    return mb_substr(trim(preg_replace('/\s+/', ' ', $s)), 0, $laenge);
}

/**
 * Lastschriften eines Laufs, zusammengefasst je Konto und Mandat (wie bisher
 * je IBAN: Partner mit gemeinsamem Konto → eine Abbuchung).
 * @return array<string, array> 'FRST' und 'RCUR' → Liste von Abbuchungen
 */
function sepa_abbuchungen(array $lauf): array
{
    $gruppen = [];
    foreach (lauf_posten((int)$lauf['id']) as $p) {
        if (empty($p['lastschrift']) || $p['summe'] <= 0) continue;
        $k = $p['iban'] . '|' . $p['mandat'];
        if (!isset($gruppen[$k])) {
            $gruppen[$k] = ['iban' => $p['iban'], 'bic' => $p['bic'], 'inhaber' => $p['inhaber'], 'mandat' => $p['mandat'],
                'mandat_datum' => $p['mandat_datum'], 'erst' => (bool)$p['erst'], 'summe' => 0.0, 'mitglieder' => [], 'mandat_von' => $p['mandat_von']];
        }
        $gruppen[$k]['summe'] = cent($gruppen[$k]['summe'] + (float)$p['summe']);
        $gruppen[$k]['mitglieder'][] = $p['mitgliedsnr'];
        $gruppen[$k]['erst'] = $gruppen[$k]['erst'] || !empty($p['erst']);
    }
    $aus = ['FRST' => [], 'RCUR' => []];
    foreach ($gruppen as $g) $aus[$g['erst'] ? 'FRST' : 'RCUR'][] = $g;
    foreach ($aus as &$liste) usort($liste, fn($a, $b) => strcasecmp(umlaute_weg($a['inhaber']), umlaute_weg($b['inhaber'])));
    return $aus;
}

function sepa_xml(array $lauf, string $folge, array $abbuchungen): string
{
    $w = $lauf['daten']['werte'];
    $jetzt = new DateTimeImmutable();
    $msgId = sepa_text('VV-' . $lauf['id'] . '-' . $folge . '-' . $jetzt->format('YmdHis'), 35);
    $anzahl = count($abbuchungen);
    $summe = number_format(array_sum(array_column($abbuchungen, 'summe')), 2, '.', '');
    $name = sepa_text($w['verein_name'] ?? '', 70);

    $x = new XMLWriter();
    $x->openMemory();
    $x->setIndent(true);
    $x->setIndentString('  ');
    $x->startDocument('1.0', 'UTF-8');
    $x->startElement('Document');
    $x->writeAttribute('xmlns', 'urn:iso:std:iso:20022:tech:xsd:pain.008.001.02');
    $x->writeAttribute('xmlns:xsi', 'http://www.w3.org/2001/XMLSchema-instance');
    $x->writeAttribute('xsi:schemaLocation', 'urn:iso:std:iso:20022:tech:xsd:pain.008.001.02 pain.008.001.02.xsd');
    $x->startElement('CstmrDrctDbtInitn');

    $x->startElement('GrpHdr');
    $x->writeElement('MsgId', $msgId);
    $x->writeElement('CreDtTm', $jetzt->format('Y-m-d\TH:i:s'));
    $x->writeElement('NbOfTxs', (string)$anzahl);
    $x->writeElement('CtrlSum', $summe);
    $x->startElement('InitgPty'); $x->writeElement('Nm', $name); $x->endElement();
    $x->endElement();

    $x->startElement('PmtInf');
    $x->writeElement('PmtInfId', sepa_text($msgId . '-1', 35));
    $x->writeElement('PmtMtd', 'DD');
    $x->writeElement('BtchBookg', 'true');
    $x->writeElement('NbOfTxs', (string)$anzahl);
    $x->writeElement('CtrlSum', $summe);
    $x->startElement('PmtTpInf');
    $x->startElement('SvcLvl'); $x->writeElement('Cd', 'SEPA'); $x->endElement();
    $x->startElement('LclInstrm'); $x->writeElement('Cd', 'CORE'); $x->endElement();
    $x->writeElement('SeqTp', $folge);
    $x->endElement();
    $x->writeElement('ReqdColltnDt', (string)$lauf['abbuchung']);
    $x->startElement('Cdtr'); $x->writeElement('Nm', $name); $x->endElement();
    $x->startElement('CdtrAcct'); $x->startElement('Id');
    $x->writeElement('IBAN', strtoupper(preg_replace('/\s+/', '', $w['verein_iban'] ?? ''))); $x->endElement(); $x->endElement();
    $x->startElement('CdtrAgt'); $x->startElement('FinInstnId');
    sepa_bic($x, $w['verein_bic'] ?? '');
    $x->endElement(); $x->endElement();
    $x->writeElement('ChrgBr', 'SLEV');
    $x->startElement('CdtrSchmeId'); $x->startElement('Id'); $x->startElement('PrvtId'); $x->startElement('Othr');
    $x->writeElement('Id', strtoupper(preg_replace('/\s+/', '', $w['glaeubiger_id'] ?? '')));
    $x->startElement('SchmeNm'); $x->writeElement('Prtry', 'SEPA'); $x->endElement();
    $x->endElement(); $x->endElement(); $x->endElement(); $x->endElement();

    foreach ($abbuchungen as $a) {
        $f = ['jahr' => $lauf['jahr'], 'mandat' => $a['mandat'], 'glaeubiger_id' => $w['glaeubiger_id'] ?? '',
              'mitgliedsnr' => implode(', ', $a['mitglieder']), 'abbuchung' => datum($lauf['abbuchung'])];
        $x->startElement('DrctDbtTxInf');
        $x->startElement('PmtId'); $x->writeElement('EndToEndId', sepa_text($lauf['jahr'] . '-' . $a['mandat'], 35)); $x->endElement();
        $x->startElement('InstdAmt'); $x->writeAttribute('Ccy', 'EUR'); $x->text(number_format($a['summe'], 2, '.', '')); $x->endElement();
        $x->startElement('DrctDbtTx'); $x->startElement('MndtRltdInf');
        $x->writeElement('MndtId', sepa_text($a['mandat'], 35));
        $x->writeElement('DtOfSgntr', $a['mandat_datum']);
        $x->writeElement('AmdmntInd', 'false');
        $x->endElement(); $x->endElement();
        $x->startElement('DbtrAgt'); $x->startElement('FinInstnId'); sepa_bic($x, $a['bic']); $x->endElement(); $x->endElement();
        $x->startElement('Dbtr'); $x->writeElement('Nm', sepa_text($a['inhaber'], 70)); $x->endElement();
        $x->startElement('DbtrAcct'); $x->startElement('Id'); $x->writeElement('IBAN', $a['iban']); $x->endElement(); $x->endElement();
        $x->startElement('RmtInf'); $x->writeElement('Ustrd', sepa_text(text_fuellen($w['beitrag_verwendung'] ?? '', $f), 140)); $x->endElement();
        $x->endElement();
    }
    $x->endElement(); // PmtInf
    $x->endElement(); // CstmrDrctDbtInitn
    $x->endElement(); // Document
    $x->endDocument();
    return $x->outputMemory();
}

/** BIC eintragen – fehlt sie, „NOTPROVIDED" (bei deutschen IBANs erlaubt). */
function sepa_bic(XMLWriter $x, string $bic): void
{
    $bic = strtoupper(preg_replace('/\s+/', '', $bic));
    if (preg_match('/^[A-Z]{6}[A-Z0-9]{2}([A-Z0-9]{3})?$/', $bic)) {
        $x->writeElement('BIC', $bic);
    } else {
        $x->startElement('Othr'); $x->writeElement('Id', 'NOTPROVIDED'); $x->endElement();
    }
}
