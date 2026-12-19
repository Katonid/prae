<?php
/*
 * Alles fürs Ändern: Speichern, Änderungsprotokoll, Rückmeldungen,
 * Formularfelder und Prüfungen der Eingaben.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

/** Die Datei beginnt mit einer PHP-Sperre – im Browser aufgerufen zeigt sie nichts. */
const PROTOKOLL_DATEI = __DIR__ . '/../aenderungen.php';
const PROTOKOLL_KOPF = "<?php http_response_code(404); exit; ?>\n";

/** Befehl ausführen (UPDATE/INSERT/DELETE); liefert die Zahl betroffener Zeilen. */
function ausfuehren(string $sql, array $werte = []): int
{
    abfrage($sql, $werte);
    return db()->affected_rows;
}

/** Mehrere Änderungen ganz oder gar nicht ausführen. */
function transaktion(callable $arbeit)
{
    $db = db();
    $db->begin_transaction();
    try {
        $ergebnis = $arbeit();
        $db->commit();
        return $ergebnis;
    } catch (Throwable $f) {
        $db->rollback();
        throw $f;
    }
}

/**
 * Zeile ändern – nur die Felder, die sich wirklich geändert haben – und
 * die Änderung protokollieren. $wo: Spalte => Wert (Schlüssel der Zeile).
 * Liefert die Zahl geänderter Felder.
 */
function zeile_aendern(string $tabelle, array $wo, array $vorher, array $neu, string $beschreibung): int
{
    $geaendert = [];
    foreach ($neu as $feld => $wert) {
        $alt = $vorher[$feld] ?? null;
        if (gleich($alt, $wert)) continue;
        $geaendert[$feld] = $wert;
    }
    if (!$geaendert) return 0;

    $setzen = implode(', ', array_map(fn($f) => "`$f` = ?", array_keys($geaendert)));
    $bedingung = implode(' AND ', array_map(fn($f) => "`$f` = ?", array_keys($wo)));
    ausfuehren("UPDATE `$tabelle` SET $setzen WHERE $bedingung LIMIT 1",
        [...array_values($geaendert), ...array_values($wo)]);

    protokollieren('geändert', $tabelle, $beschreibung,
        array_intersect_key($vorher, $geaendert), $geaendert);
    return count($geaendert);
}

/** Gleicher Inhalt? NULL und '' gelten als gleich, ebenso 6 und 6.00. */
function gleich($a, $b): bool
{
    $a = $a === null ? '' : (string)$a;
    $b = $b === null ? '' : (string)$b;
    if ($a === $b) return true;
    if (is_numeric($a) && is_numeric($b)) return (float)$a === (float)$b;
    return false;
}

/** Verbrauch und Betrag wie bisher: (neu − alt) × Faktor, mal Preis je kWh. */
function strom_berechnen(int $alt, int $neu, float $faktor, float $preis): array
{
    $kwh = (int)round(($neu - $alt) * ($faktor ?: 1.0));
    return [$kwh, round($kwh * $preis, 2)];
}

/* ---------- Änderungsprotokoll ---------- */

/** SQL für die Protokolltabelle – einmal in phpMyAdmin auszuführen. */
function protokoll_tabelle_sql(): string
{
    $d = einstellungen()['db_name'] ?? 'kermel';
    return "CREATE TABLE IF NOT EXISTS $d.vv_aenderungen (\n"
         . "  id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,\n"
         . "  zeit DATETIME NOT NULL,\n"
         . "  eintrag MEDIUMTEXT NOT NULL\n"
         . ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;";
}

/**
 * Änderung festhalten. Zuerst in der Datenbank-Tabelle vv_aenderungen (braucht
 * keine Ordnerrechte auf der DiskStation), sonst in der Datei aenderungen.php.
 */
function protokollieren(string $art, string $tabelle, string $beschreibung, array $vorher, array $nachher): bool
{
    $zeit = date('Y-m-d H:i:s');
    $eintrag = json_encode([
        'zeit' => $zeit,
        'wer' => function_exists('wer') ? wer() : '',
        'art' => $art,
        'tabelle' => $tabelle,
        'was' => $beschreibung,
        'vorher' => $vorher,
        'nachher' => $nachher,
        'link' => $GLOBALS['protokoll_link'] ?? null,
    ], JSON_UNESCAPED_UNICODE);
    try {
        abfrage('INSERT INTO vv_aenderungen (zeit, eintrag) VALUES (?, ?)', [$zeit, $eintrag]);
        return true;
    } catch (mysqli_sql_exception $f) {
        // Tabelle fehlt (noch) → Datei versuchen
    }
    $neu = !is_file(PROTOKOLL_DATEI);
    if (@file_put_contents(PROTOKOLL_DATEI, ($neu ? PROTOKOLL_KOPF : '') . $eintrag . "\n", FILE_APPEND | LOCK_EX) !== false) {
        return true;
    }
    error_log('Vereinsverwaltung: Protokoll nicht schreibbar: ' . $eintrag);
    if (empty($GLOBALS['protokoll_warnung'])) {
        $GLOBALS['protokoll_warnung'] = true;
        meldung('Gespeichert – aber das Änderungsprotokoll konnte nicht geschrieben werden. Siehe Seite „Änderungen".', 'fehler');
    }
    return false;
}

/** Gibt es die Protokolltabelle in der Datenbank? */
function protokoll_tabelle_da(): bool
{
    return abfrage_still('SELECT 1 FROM vv_aenderungen LIMIT 1') !== null;
}

/** Neueste Einträge zuerst – aus Tabelle und (ältere Fassung) Datei zusammen. */
function protokoll_lesen(int $hoechstens = 300): array
{
    $eintraege = [];
    foreach (abfrage_still('SELECT eintrag FROM vv_aenderungen ORDER BY id DESC LIMIT ' . (int)$hoechstens) ?? [] as $z) {
        $e = json_decode((string)$z['eintrag'], true);
        if (is_array($e)) $eintraege[] = $e;
    }
    if (is_file(PROTOKOLL_DATEI)) {
        $zeilen = file(PROTOKOLL_DATEI, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) ?: [];
        array_shift($zeilen); // PHP-Sperre
        foreach (array_slice($zeilen, -$hoechstens) as $z) {
            $e = json_decode($z, true);
            if (is_array($e)) $eintraege[] = $e;
        }
    }
    usort($eintraege, fn($a, $b) => strcmp((string)$b['zeit'], (string)$a['zeit']));
    return array_slice($eintraege, 0, $hoechstens);
}

/* ---------- Rückmeldung nach dem Speichern ---------- */

function meldung(string $text, string $art = 'ok'): void
{
    $_SESSION['meldungen'][] = [$text, $art];
}

function meldungen_ausgeben(): string
{
    $html = '';
    foreach ($_SESSION['meldungen'] ?? [] as [$text, $art]) $html .= hinweis($text, $art);
    unset($_SESSION['meldungen']);
    return $html;
}

/** Nach dem Speichern zur Ansicht zurück (damit „Neu laden" nichts doppelt speichert). */
function weiter(array $parameter, string $anker = ''): never
{
    while (ob_get_level() > 0) ob_end_clean();
    header('Location: ' . url($parameter) . ($anker !== '' ? '#' . $anker : ''), true, 303);
    exit;
}

/** Fehler beim Schreiben verständlich machen – besonders fehlende Rechte. */
function schreibfehler_text(Throwable $f): string
{
    $code = (int)$f->getCode();
    if (in_array($code, [1142, 1143, 1044], true)) {
        return 'Der Datenbank-Benutzer darf nichts ändern. In phpMyAdmin (Reiter „SQL" auf der Startseite) einmal ausführen:'
            . '<pre class="code">' . e(rechte_sql()) . '</pre>';
    }
    if ($code === 1062) return 'Das gibt es schon: ein anderer Eintrag hat denselben Namen bzw. dieselbe Nummer.';
    if ($code === 1406) return 'Ein Eintrag ist zu lang für die Datenbank.';
    return e(DatenbankFehler::erklaeren($f));
}

function rechte_sql(): string
{
    $e = einstellungen();
    $b = $e['db_benutzer'] ?? 'vereinsansicht';
    $d = $e['db_name'] ?? 'kermel';
    return "GRANT SELECT, INSERT, UPDATE, DELETE ON $d.* TO '$b'@'localhost';\n"
         . "GRANT SELECT, INSERT, UPDATE, DELETE ON $d.* TO '$b'@'127.0.0.1';";
}

/** POST-Anfrage mit gültigem Formularschutz? */
function speichern_angefragt(): bool
{
    if ($_SERVER['REQUEST_METHOD'] !== 'POST') return false;
    if (!formschutz_ok()) {
        meldung('Die Seite war zu lange offen – bitte noch einmal speichern.', 'fehler');
        return false;
    }
    return true;
}

/* ---------- Eingaben lesen und prüfen ---------- */

function eingabe(string $name): string
{
    return trim((string)($_POST[$name] ?? ''));
}

/** Kommazahl lesen: „2,5" → 2.5; leer → null. */
function eingabe_zahl(string $name): ?float
{
    $w = str_replace(' ', '', eingabe($name));
    if ($w === '') return null;
    if (str_contains($w, ',')) $w = str_replace(['.', ','], ['', '.'], $w); // „1.234,5" → 1234.5
    return is_numeric($w) ? (float)$w : NAN;
}

/** Datum aus <input type="date"> oder „TT.MM.JJJJ"; Rückgabe Y-m-d, '' oder null bei Unsinn. */
function eingabe_datum(string $name): ?string
{
    $w = eingabe($name);
    if ($w === '') return '';
    $d = als_datum($w);
    return $d ? $d->format('Y-m-d') : null;
}

/**
 * Für Textspalten, in denen ein Datum steht (z. B. eintritt „01.05.1990"):
 * im selben Stil speichern, den die Spalte bisher hatte.
 */
function datum_wie_vorher(string $ymd, $vorher): string
{
    if ($ymd === '') return '';
    $d = new DateTimeImmutable($ymd);
    return preg_match('/^\d{4}-/', (string)$vorher) ? $d->format('Y-m-d') : $d->format('d.m.Y');
}

function iban_gueltig(string $iban): bool
{
    $iban = strtoupper(preg_replace('/\s+/', '', $iban));
    if (!preg_match('/^[A-Z]{2}\d{2}[A-Z0-9]{10,30}$/', $iban)) return false;
    $umgestellt = substr($iban, 4) . substr($iban, 0, 4);
    $ziffern = preg_replace_callback('/[A-Z]/', fn($m) => (string)(ord($m[0]) - 55), $umgestellt);
    $rest = 0;
    foreach (str_split($ziffern, 7) as $teil) $rest = (int)(($rest . $teil) % 97);
    return $rest === 1;
}

/* ---------- Formularfelder ---------- */

function feld(string $name, string $titel, $wert, int $laenge = 100, string $art = 'text', string $zusatz = ''): string
{
    $attr = $art === 'text' || $art === 'email' || $art === 'tel' ? ' maxlength="' . $laenge . '"' : '';
    return '<label>' . e($titel) . '<input type="' . e($art) . '" name="' . e($name) . '" value="' . e($wert) . '"' . $attr . ' ' . $zusatz . '></label>';
}

function auswahl(string $name, string $titel, $wert, array $moeglich): string
{
    $html = '<label>' . e($titel) . '<select name="' . e($name) . '">';
    foreach ($moeglich as $w => $text) {
        $html .= '<option value="' . e($w) . '"' . ((string)$w === (string)$wert ? ' selected' : '') . '>' . e($text) . '</option>';
    }
    return $html . '</select></label>';
}

function datum_fuer_eingabe($wert): string
{
    $d = als_datum($wert);
    return $d ? $d->format('Y-m-d') : '';
}

function zahl_fuer_eingabe($wert): string
{
    if ($wert === null || $wert === '') return '';
    $s = rtrim(rtrim(number_format((float)$wert, 4, '.', ''), '0'), '.');
    return str_replace('.', ',', $s);
}
