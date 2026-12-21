<?php
/* Seitenrahmen: Kopf mit Menü, Inhalt, Fuß. */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

const MENUE = [
    'mitglieder' => 'Mitglieder',
    'pacht' => 'Stellplätze & Pacht',
    'strom' => 'Stromzähler',
    'arbeitsstunden' => 'Arbeitsstunden',
    'kasse' => 'Kasse & Guthaben',
    'karte' => 'Karte',
    'abrechnung' => 'Abrechnung',
    'rundmail' => 'Rundmail',
    'preise' => 'Preise',
    'aenderungen' => 'Änderungen',
    'benutzer' => 'Benutzer',
];
// Menüpunkte, die ein Recht brauchen (gleich wie SEITEN_RECHT in index.php)
const MENUE_RECHT = ['kasse' => 'kasse', 'abrechnung' => 'kasse', 'rundmail' => 'rundmail', 'preise' => 'kasse', 'aenderungen' => 'protokoll', 'benutzer' => 'benutzer'];

function seite_ausgeben(string $titel, string $inhalt, string $aktiv = '', bool $mitMenue = true): void
{
    header('Content-Type: text/html; charset=UTF-8');
    header('X-Frame-Options: DENY');
    header('Referrer-Policy: no-referrer');
    header('Cache-Control: no-store');
    ?>
<!DOCTYPE html>
<html lang="de">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow">
<title><?= e($titel) ?> – Vereinsverwaltung</title>
<link rel="stylesheet" href="style.css?v=<?= e(FASSUNG) ?>">
<?php $symbol = function_exists('ist_vorfuehrung') && ist_vorfuehrung() ? 'symbol/symbol-demo' : 'symbol/symbol'; $kurzname = $symbol === 'symbol/symbol' ? 'Verein' : 'Vereinsdemo'; ?>
<link rel="apple-touch-icon" href="<?= $symbol ?>-180.png?v=<?= e(FASSUNG) ?>">
<link rel="icon" type="image/png" sizes="192x192" href="<?= $symbol ?>-192.png?v=<?= e(FASSUNG) ?>">
<link rel="icon" type="image/png" sizes="32x32" href="<?= $symbol ?>-32.png?v=<?= e(FASSUNG) ?>">
<meta name="apple-mobile-web-app-title" content="<?= $kurzname ?>">
<meta name="application-name" content="<?= $kurzname ?>">
<meta name="theme-color" content="#1f5fa8">
</head>
<body>
<?php if ($mitMenue): ?>
<header class="kopf">
  <a class="marke" href="./">Vereinsverwaltung</a>
  <nav>
    <?php foreach (MENUE as $schluessel => $name): if (isset(MENUE_RECHT[$schluessel]) && !darf(MENUE_RECHT[$schluessel])) continue; ?>
      <a href="<?= e(url(['seite' => $schluessel])) ?>"<?= $schluessel === $aktiv ? ' class="aktiv" aria-current="page"' : '' ?>><?= e($name) ?></a>
    <?php endforeach; ?>
  </nav>
  <form method="post" action="<?= e(url(['seite' => 'abmelden'])) ?>" class="abmelden">
    <?php $ich = aktueller_benutzer(); if ($ich && $ich['id']): ?>
      <a class="ich" href="<?= e(url(['seite' => 'passwort'])) ?>" title="Angemeldet – hier das Passwort ändern"><?= e($ich['anzeigename']) ?></a>
    <?php endif; ?>
    <?= formschutz_feld() ?>
    <button type="submit" class="knopf leicht">Abmelden</button>
  </form>
</header>
<?php if (!konten_aktiv() && $aktiv !== 'benutzer'): ?>
<div class="hinweis band">Alle melden sich noch mit dem gemeinsamen Passwort an.
  <a href="<?= e(url(['seite' => 'benutzer'])) ?>">Eigene Benutzerkonten einrichten →</a></div>
<?php endif; ?>
<?php if (function_exists('ist_vorfuehrung') && ist_vorfuehrung()): ?>
<div class="hinweis band vorfuehrung">Vorführung – alle Mitglieder und Daten sind erfunden.</div>
<?php endif; ?>
<?php endif; ?>
<main>
<?= $inhalt ?>
</main>
<footer class="fuss">Vereinsverwaltung <?= e(FASSUNG) ?><?php $dbName = (string)(einstellungen()['db_name'] ?? ''); if ($dbName !== ''): ?> · Datenbank „<?= e($dbName) ?>"<?php endif; ?> · alle Änderungen stehen unter „Änderungen"</footer>
</body>
</html>
<?php
}

/** Kleine Kopfzeile über einer Liste: Titel, Anzahl, Knöpfe. */
function listenkopf(string $titel, string $zusatz = '', array $knoepfe = []): string
{
    $html = '<div class="listenkopf"><h1>' . e($titel) . '</h1>';
    if ($zusatz !== '') $html .= '<span class="leise">' . $zusatz . '</span>';
    $html .= '<div class="knoepfe">';
    foreach ($knoepfe as $k) $html .= $k;
    $html .= '<button type="button" class="knopf leicht" onclick="window.print()">Drucken</button>';
    $html .= '</div></div>';
    return $html;
}

function csv_knopf(array $parameter): string
{
    return '<a class="knopf leicht" href="' . e(url($parameter + ['csv' => 1])) . '">Als Excel-Datei (CSV)</a>';
}

/** Ja/Nein-Werte aus der Datenbank („ja", „nein", „'ja'") lesbar machen. */
function ja_nein($wert): string
{
    $w = strtolower(trim((string)$wert, " '"));
    return match ($w) {
        'ja', '1', 'yes' => 'ja',
        'nein', '0', 'no' => 'nein',
        default => (string)$wert,
    };
}

/** Feldliste als Definitionsliste; leere Felder werden weggelassen. */
function felder(array $paare): string
{
    $html = '<dl class="felder">';
    $leer = true;
    foreach ($paare as $titel => $wert) {
        if ($wert === null || trim(strip_tags((string)$wert)) === '') continue;
        $leer = false;
        $html .= '<dt>' . e($titel) . '</dt><dd>' . $wert . '</dd>';
    }
    if ($leer) $html .= '<dd class="leise">keine Angaben</dd>';
    return $html . '</dl>';
}

function hinweis(string $text, string $art = 'info'): string
{
    // <pre>, Listen usw. dürfen nicht in <p> stehen – der Browser risse den Kasten sonst auseinander
    $tag = preg_match('/<(pre|ul|ol|div|table|p)[\s>]/i', $text) ? 'div' : 'p';
    return '<' . $tag . ' class="hinweis ' . e($art) . '">' . $text . '</' . $tag . '>';
}
