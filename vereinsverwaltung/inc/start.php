<?php
/*
 * Grundlage für alle Seiten: Einstellungen, Datenbank, Hilfsfunktionen.
 * Wird nur über index.php geladen – direkt aufgerufen tut die Datei nichts.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

const FASSUNG = '1.5.0';
const EINSTELLUNGEN_DATEI = __DIR__ . '/../einstellungen.php';

error_reporting(E_ALL);
ini_set('display_errors', '0');
date_default_timezone_set('Europe/Berlin');

/* ---------- Ausgabe ---------- */

/** Text sicher in HTML ausgeben. */
function e($wert): string
{
    return htmlspecialchars((string)($wert ?? ''), ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

/** Verweis innerhalb der Anwendung bauen: url(['seite' => 'mitglied', 'nr' => '0012']). */
function url(array $werte = []): string
{
    $werte = array_filter($werte, fn($w) => $w !== null && $w !== '' && $w !== false);
    return $werte ? '?' . http_build_query($werte) : './';
}

function euro($wert): string
{
    if ($wert === null || $wert === '') return '';
    return number_format((float)$wert, 2, ',', '.') . ' €';
}

function zahl($wert, int $stellen = 0): string
{
    if ($wert === null || $wert === '') return '';
    return number_format((float)$wert, $stellen, ',', '.');
}

/** Stunden schön: 6 → „6", 2.5 → „2,5", 1.25 → „1,25". */
function stunden($wert): string
{
    if ($wert === null || $wert === '') return '';
    $s = number_format((float)$wert, 2, ',', '.');
    return rtrim(rtrim($s, '0'), ',');
}

/**
 * Datum lesen – die Datenbank hat beides: echte DATE-Spalten (2024-05-01)
 * und Textspalten, in denen „01.05.2024" steht.
 */
function als_datum($wert): ?DateTimeImmutable
{
    $wert = trim((string)($wert ?? ''));
    if ($wert === '' || str_starts_with($wert, '0000')) return null;
    foreach (['!Y-m-d', '!d.m.Y', '!j.n.Y', '!d.m.y', '!Y-m-d H:i:s'] as $format) {
        $d = DateTimeImmutable::createFromFormat($format, $wert);
        $fehler = DateTimeImmutable::getLastErrors(); // PHP 8.2: false, ältere: Zählerfeld
        if ($d !== false && ($fehler === false || ($fehler['warning_count'] + $fehler['error_count']) === 0)) return $d;
    }
    return null;
}

function datum($wert): string
{
    $d = als_datum($wert);
    if ($d) return $d->format('d.m.Y');
    $wert = (string)($wert ?? '');
    return str_starts_with($wert, '0000') ? '' : $wert;
}

function zeitpunkt($wert): string
{
    if (!$wert || str_starts_with((string)$wert, '0000')) return '';
    $t = strtotime((string)$wert);
    return $t ? date('d.m.Y H:i', $t) : (string)$wert;
}

/** Volle Jahre seit einem Datum (Alter, Mitgliedsjahre). */
function jahre_seit($wert): ?int
{
    $d = als_datum($wert);
    return $d ? $d->diff(new DateTimeImmutable('today'))->y : null;
}

function iban_format($iban): string
{
    $iban = strtoupper(preg_replace('/\s+/', '', (string)$iban));
    return trim(chunk_split($iban, 4, ' '));
}

/** Nach Namen sortieren, wie im Telefonbuch (Ä bei A usw.). */
function nach_namen_sortieren(array &$zeilen, string $feld1 = 'name', string $feld2 = 'vorname'): void
{
    $vergleich = class_exists('Collator') ? new Collator('de_DE') : null;
    usort($zeilen, function ($a, $b) use ($vergleich, $feld1, $feld2) {
        $x = ($a[$feld1] ?? '') . ' ' . ($a[$feld2] ?? '');
        $y = ($b[$feld1] ?? '') . ' ' . ($b[$feld2] ?? '');
        return $vergleich ? $vergleich->compare($x, $y) : strcasecmp(umlaute_weg($x), umlaute_weg($y));
    });
}

function umlaute_weg(string $s): string
{
    return strtr($s, ['Ä' => 'A', 'Ö' => 'O', 'Ü' => 'U', 'ä' => 'a', 'ö' => 'o', 'ü' => 'u', 'ß' => 'ss']);
}

/** Enthält einer der Werte den Suchbegriff? (ohne Groß-/Kleinschreibung) */
function passt(string $suche, array $werte): bool
{
    if ($suche === '') return true;
    foreach ($werte as $w) {
        if ($w !== null && mb_stripos((string)$w, $suche) !== false) return true;
    }
    return false;
}

/** Tabelle als CSV-Datei (für Excel/Numbers) herunterladen und beenden. */
function csv_ausgeben(string $dateiname, array $kopf, array $zeilen): never
{
    while (ob_get_level() > 0) ob_end_clean();
    header('Content-Type: text/csv; charset=UTF-8');
    header('Content-Disposition: attachment; filename="' . $dateiname . '-' . date('Y-m-d') . '.csv"');
    $aus = fopen('php://output', 'w');
    fwrite($aus, "\xEF\xBB\xBF"); // damit Excel die Umlaute erkennt
    fputcsv($aus, $kopf, ';', '"', '');
    foreach ($zeilen as $z) fputcsv($aus, array_map(fn($w) => (string)($w ?? ''), $z), ';', '"', '');
    fclose($aus);
    exit;
}

/* ---------- Einstellungen ---------- */

function einstellungen(): ?array
{
    static $werte = null;
    if ($werte === null) {
        if (!is_file(EINSTELLUNGEN_DATEI)) return null;
        $geladen = require EINSTELLUNGEN_DATEI;
        $werte = is_array($geladen) ? $geladen : [];
    }
    return $werte;
}

/* ---------- Datenbank ---------- */

final class DatenbankFehler extends RuntimeException
{
    /** Eine Erklärung, mit der auch Nicht-Fachleute etwas anfangen können. */
    public static function erklaeren(Throwable $f): string
    {
        $code = (int)$f->getCode();
        return match (true) {
            $code === 1045 => 'Die Datenbank lehnt Benutzername oder Passwort ab.',
            $code === 1044 => 'Der Datenbank-Benutzer hat keine Rechte für diese Datenbank.',
            $code === 1049 => 'Eine Datenbank mit diesem Namen gibt es nicht.',
            $code === 1142, $code === 1143 => 'Der Datenbank-Benutzer darf diese Tabelle nicht lesen.',
            $code === 1146 => 'Diese Tabelle gibt es in der Datenbank nicht.',
            in_array($code, [2002, 2003, 2005, 2006], true) => 'Der Datenbank-Server (MariaDB 10) ist nicht erreichbar. Läuft das Paket „MariaDB 10" im Paket-Zentrum?',
            default => 'Fehler der Datenbank: ' . $f->getMessage(),
        };
    }
}

/**
 * Verbindung aufbauen. Auf der DiskStation lauscht MariaDB 10 an einem eigenen
 * Socket und (falls eingeschaltet) an Port 3307 – nicht am üblichen 3306.
 * Ohne feste Angabe werden die Wege nacheinander probiert.
 *
 * @return array{0: mysqli, 1: array} Verbindung und der Weg, der geklappt hat
 */
function db_verbinden(string $benutzer, string $passwort, string $datenbank, ?array $weg = null): array
{
    if (!class_exists('mysqli')) {
        throw new DatenbankFehler('In der Web Station ist die PHP-Erweiterung „mysqli" nicht eingeschaltet.');
    }
    mysqli_report(MYSQLI_REPORT_ERROR | MYSQLI_REPORT_STRICT);
    $wege = $weg ? [$weg] : [
        ['host' => 'localhost', 'port' => 0, 'socket' => '/run/mysqld/mysqld10.sock'],
        ['host' => '127.0.0.1', 'port' => 3307, 'socket' => ''],
        ['host' => 'localhost', 'port' => 0, 'socket' => ''],
        ['host' => '127.0.0.1', 'port' => 3306, 'socket' => ''],
    ];
    $letzter = null;
    foreach ($wege as $w) {
        try {
            $db = new mysqli($w['host'], $benutzer, $passwort, $datenbank, $w['port'] ?: null, $w['socket'] ?: null);
            $db->set_charset('utf8mb4');
            // NOW() der Datenbank = deutsche Zeit wie in PHP (sonst z. B. Sperrzeiten um 1 h verschoben)
            try { $db->query("SET time_zone = '" . date('P') . "'"); } catch (mysqli_sql_exception $f) { }
            return [$db, $w];
        } catch (mysqli_sql_exception $f) {
            $letzter = $f;
            // Server erreicht, aber Anmeldung/Datenbank falsch: weitere Wege helfen nicht.
            if (in_array($f->getCode(), [1044, 1045, 1049], true)) break;
        }
    }
    throw new DatenbankFehler(DatenbankFehler::erklaeren($letzter), (int)$letzter->getCode(), $letzter);
}

function db(): mysqli
{
    static $db = null;
    if ($db === null) {
        $e = einstellungen();
        [$db] = db_verbinden($e['db_benutzer'], $e['db_passwort'], $e['db_name'], $e['db_weg'] ?? null);
    }
    return $db;
}

/**
 * Abfrage mit Platzhaltern (?) ausführen und alle Zeilen zurückgeben.
 * Werte werden maskiert eingesetzt; ohne mysqlnd-Sonderfunktionen, damit es
 * mit jeder PHP-Einstellung der Web Station läuft.
 */
function abfrage(string $sql, array $werte = []): array
{
    $db = db();
    $teile = explode('?', $sql);
    if (count($teile) - 1 !== count($werte)) {
        throw new LogicException('Anzahl der Platzhalter passt nicht.');
    }
    $fertig = array_shift($teile);
    foreach ($teile as $i => $teil) {
        $w = $werte[$i];
        $fertig .= ($w === null ? 'NULL' : "'" . $db->real_escape_string((string)$w) . "'") . $teil;
    }
    $ergebnis = $db->query($fertig);
    $zeilen = [];
    if ($ergebnis instanceof mysqli_result) {
        while ($z = $ergebnis->fetch_assoc()) $zeilen[] = $z;
        $ergebnis->free();
    }
    return $zeilen;
}

/** Wie abfrage(), liefert bei einem Fehler aber null statt abzubrechen. */
function abfrage_still(string $sql, array $werte = []): ?array
{
    try {
        return abfrage($sql, $werte);
    } catch (mysqli_sql_exception $f) {
        return null;
    }
}

/** Alle Mitglieder als Nachschlagetabelle: Mitgliedsnummer → Zeile. */
function mitglieder_karte(): array
{
    static $karte = null;
    if ($karte === null) {
        $karte = [];
        foreach (abfrage('SELECT mitgliedsnr, token, name, vorname, status FROM tbl_mitglieder') as $z) {
            $karte[(string)$z['mitgliedsnr']] = $z;
        }
    }
    return $karte;
}

/** Verweis auf ein Mitglied, z. B. „Muster, Erika (0012)". */
function mitglied_verweis($nr, bool $mitNummer = false): string
{
    $nr = (string)($nr ?? '');
    if ($nr === '' || trim($nr, '0') === '') return '';
    $m = mitglieder_karte()[$nr] ?? null;
    if (!$m) return e($nr) . ' <span class="leise">(unbekannt)</span>';
    $text = trim($m['name'] . ', ' . $m['vorname'], ', ');
    if ($mitNummer) $text .= ' (' . $nr . ')';
    return '<a href="' . e(url(['seite' => 'mitglied', 'nr' => $nr])) . '">' . e($text) . '</a>';
}

function mitglied_name($nr): string
{
    $m = mitglieder_karte()[(string)$nr] ?? null;
    return $m ? trim($m['name'] . ', ' . $m['vorname'], ', ') : '';
}
