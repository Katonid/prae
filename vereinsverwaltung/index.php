<?php
/*
 * Vereinsverwaltung – Ansicht der Datenbank „kermel" auf der DiskStation.
 * Einziger Einstieg: alle Seiten laufen über diese Datei (?seite=…).
 */
declare(strict_types=1);
define('VV', true);

require __DIR__ . '/inc/start.php';

// Nach einem Update führt PHP manchmal noch die alte Fassung aus seinem
// Zwischenspeicher (OPcache) aus. Steht im Ordner eine andere Fassung als
// die laufende, Zwischenspeicher leeren und die Seite einmal neu laden.
if (function_exists('opcache_reset') && empty($_GET['neu_geladen'])
    && preg_match("/const FASSUNG = '([^']+)'/", (string)@file_get_contents(__DIR__ . '/inc/start.php'), $t)
    && $t[1] !== FASSUNG && @opcache_reset()) {
    if ($_SERVER['REQUEST_METHOD'] === 'GET') {
        header('Location: ?' . http_build_query($_GET + ['neu_geladen' => 1]), true, 303);
        exit;
    }
}
require __DIR__ . '/inc/anmeldung.php';
require __DIR__ . '/inc/layout.php';
require __DIR__ . '/inc/schreiben.php';

sitzung_starten();

// Noch nicht eingerichtet → Einrichtungsseite.
if (einstellungen() === null) {
    require __DIR__ . '/seiten/einrichtung.php';
    exit;
}

$seite = (string)($_GET['seite'] ?? 'mitglieder');

if ($seite === 'abmelden' && $_SERVER['REQUEST_METHOD'] === 'POST' && formschutz_ok()) {
    abmelden();
    header('Location: ./');
    exit;
}

if (!angemeldet()) {
    require __DIR__ . '/seiten/anmelden.php';
    exit;
}

$seiten = [
    'mitglieder' => 'Mitglieder',
    'mitglied' => 'Mitglied',
    'pacht' => 'Stellplätze & Pacht',
    'strom' => 'Stromzähler',
    'arbeitsstunden' => 'Arbeitsstunden',
    'kasse' => 'Kasse & Guthaben',
    'mitglied_bearbeiten' => 'Mitglied bearbeiten',
    'zaehler' => 'Stromzähler bearbeiten',
    'ablesung' => 'Zählerstände eintragen',
    'arbeitsstunde' => 'Arbeitsstunden eintragen',
    'karte' => 'Karte',
    'aenderungen' => 'Änderungen',
];
// Unterseiten leuchten im Menü beim zugehörigen Punkt
$menuepunkt = ['mitglied' => 'mitglieder', 'mitglied_bearbeiten' => 'mitglieder', 'arbeitsstunde' => 'mitglieder',
               'zaehler' => 'strom', 'ablesung' => 'strom'][$seite] ?? $seite;
if (!isset($seiten[$seite])) $seite = 'mitglieder';

$titel = $seiten[$seite];
ob_start();
try {
    require __DIR__ . '/seiten/' . $seite . '.php';
} catch (Throwable $f) {
    ob_clean();
    error_log('Vereinsverwaltung: ' . $f);
    $text = ($f instanceof DatenbankFehler || $f instanceof mysqli_sql_exception)
        ? DatenbankFehler::erklaeren($f)
        : 'Unerwarteter Fehler: ' . $f->getMessage();
    echo '<h1>Das hat nicht geklappt</h1>' . hinweis(e($text), 'fehler');
}
$inhalt = meldungen_ausgeben() . (string)ob_get_clean();

seite_ausgeben($titel, $inhalt, $menuepunkt);
