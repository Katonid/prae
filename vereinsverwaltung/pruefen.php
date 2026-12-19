<?php
/*
 * Prüfseite nach einem Update: Welche Fassung liegt im Ordner, welche läuft?
 * Liest inc/start.php als TEXT (nicht per include) – so zeigt sie den echten
 * Stand auf der Platte, auch wenn PHP noch eine alte Fassung zwischengespeichert
 * hat. Leert auf Knopfdruck den PHP-Zwischenspeicher (OPcache).
 * Greift nicht auf die Datenbank zu und zeigt keine Zugangsdaten.
 */
declare(strict_types=1);
header('Content-Type: text/html; charset=UTF-8');
header('Cache-Control: no-store');
header('X-Frame-Options: DENY');

function fassung_in(string $datei): string
{
    $text = @file_get_contents($datei);
    return ($text !== false && preg_match("/const FASSUNG = '([^']+)'/", $text, $t)) ? $t[1] : '–';
}
function h(string $s): string { return htmlspecialchars($s, ENT_QUOTES, 'UTF-8'); }

// PHP leert den Zwischenspeicher erst nach dieser Anfrage → danach neu laden
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $ok = function_exists('opcache_reset') && @opcache_reset();
    header('Location: pruefen.php?geleert=' . ($ok ? 1 : 0), true, 303);
    exit;
}
$geleert = isset($_GET['geleert']) ? $_GET['geleert'] === '1' : null;

$platte = fassung_in(__DIR__ . '/inc/start.php');
$laeuft = '–';
// Die laufende Fassung: so, wie PHP inc/start.php gerade ausführt (ggf. aus dem Zwischenspeicher)
if (is_file(__DIR__ . '/inc/start.php')) {
    define('VV', true);
    try { require_once __DIR__ . '/inc/start.php'; $laeuft = defined('FASSUNG') ? (string)FASSUNG : '–'; } catch (Throwable $f) { }
}

// Liegen irgendwo daneben oder darunter weitere Kopien (falsch entpackt)?
$kopien = [];
foreach (array_merge(glob(__DIR__ . '/*/inc/start.php') ?: [], glob(dirname(__DIR__) . '/*/inc/start.php') ?: [],
                     glob(dirname(__DIR__) . '/*/*/inc/start.php') ?: []) as $d) {
    $ordner = dirname($d, 2);
    if (realpath($ordner) === realpath(__DIR__)) continue;
    $kopien[realpath($ordner) ?: $ordner] = fassung_in($d);
}

$zs = function_exists('opcache_get_status') ? @opcache_get_status(false) : false;
$zsAn = is_array($zs) && !empty($zs['opcache_enabled']);
$gleich = $platte === $laeuft;
?>
<!DOCTYPE html>
<html lang="de">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Prüfen – Vereinsverwaltung</title>
<style>
  body { font: 17px/1.5 system-ui, sans-serif; max-width: 40rem; margin: 2rem auto; padding: 0 1rem; color: #1b1f24; }
  .box { border: 1px solid #d0d7de; border-radius: 12px; padding: 1rem 1.2rem; margin: 1rem 0; }
  .gut { background: #e9f7ef; border-color: #7cc49a; } .schlecht { background: #fdecec; border-color: #e5a0a0; }
  td { padding: .2rem .8rem .2rem 0; vertical-align: top; } code { word-break: break-all; }
  button, .knopf { font: inherit; padding: .6rem 1.1rem; border-radius: 10px; border: 0; background: #1f6feb; color: #fff; text-decoration: none; display: inline-block; }
</style>
</head>
<body>
<h1>Vereinsverwaltung prüfen</h1>

<?php if ($geleert !== null): ?>
  <div class="box <?= $geleert ? 'gut' : 'schlecht' ?>">
    <?= $geleert ? 'Der PHP-Zwischenspeicher wurde geleert.' : 'Der PHP-Zwischenspeicher ließ sich von hier aus nicht leeren – siehe unten „Neu starten".' ?>
  </div>
<?php endif; ?>

<div class="box <?= $gleich ? 'gut' : 'schlecht' ?>">
  <table>
    <tr><td>Im Ordner liegt</td><td><b><?= h($platte) ?></b></td></tr>
    <tr><td>PHP führt aus</td><td><b><?= h($laeuft) ?></b></td></tr>
    <tr><td>Ordner</td><td><code><?= h(__DIR__) ?></code></td></tr>
    <tr><td>PHP-Zwischenspeicher</td><td><?= $zsAn ? 'eingeschaltet' : 'aus oder nicht abfragbar' ?></td></tr>
  </table>
  <?php if ($gleich): ?>
    <p>Alles in Ordnung – es läuft die Fassung, die im Ordner liegt.</p>
    <p><a class="knopf" href="./">Zur Vereinsverwaltung</a></p>
  <?php else: ?>
    <p>PHP führt noch eine alte Fassung aus. Tippe auf den Knopf, dann sollte oben zweimal dieselbe Nummer stehen:</p>
    <form method="post"><button>PHP-Zwischenspeicher leeren</button></form>
  <?php endif; ?>
</div>

<?php if ($kopien): ?>
<div class="box schlecht">
  <p><b>Es gibt noch weitere Kopien der Vereinsverwaltung</b> – vermutlich beim Entpacken in einem Unterordner gelandet:</p>
  <ul><?php foreach ($kopien as $o => $f): ?><li><code><?= h($o) ?></code> – Fassung <?= h($f) ?></li><?php endforeach; ?></ul>
  <p>Richtig ist nur der Ordner oben. Die anderen in der File Station löschen und beim Entpacken
    <b>„Hierher extrahieren"</b> wählen (nicht „Extrahieren nach …/").</p>
</div>
<?php endif; ?>

<?php if (!$gleich): ?>
<div class="box">
  <p><b>Hilft der Knopf nicht – neu starten:</b> Web Station → Skriptspracheneinstellungen → das PHP-Profil antippen →
    „Bearbeiten" → ohne etwas zu ändern „Speichern". Danach diese Seite neu laden.</p>
</div>
<?php endif; ?>
</body>
</html>
