<?php
/*
 * Karte: Wohnorte der Mitglieder.
 * Verortet wird über die Postleitzahl mit der mitgelieferten Liste
 * karte/plz.tsv (GeoNames) – es werden KEINE Mitgliederdaten an fremde
 * Dienste geschickt. Nur die Kartenbilder kommen von OpenStreetMap.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

const PLZ_DATEI = __DIR__ . '/../karte/plz.tsv';

/** Ortsnamen vergleichbar machen: „Duisburg-Mitte" → „duisburg mitte". */
function ort_schluessel(string $ort): string
{
    $ort = mb_strtolower(umlaute_weg(trim($ort)));
    return trim(preg_replace('/[^a-z0-9]+/', ' ', $ort));
}

/** Alle Einträge der PLZ-Liste zu den gesuchten Postleitzahlen bzw. Orten. */
function plz_eintraege(array $plzGesucht, array $orteGesucht): array
{
    $proPlz = [];
    $proOrt = [];
    $datei = @fopen(PLZ_DATEI, 'r');
    if (!$datei) return [[], []];
    while (($zeile = fgets($datei)) !== false) {
        if ($zeile[0] === '#') continue;
        [$plz, $ort, $br, $la] = array_pad(explode("\t", rtrim($zeile, "\n")), 4, '');
        $e = ['ort' => $ort, 'br' => (float)$br, 'la' => (float)$la];
        if (isset($plzGesucht[$plz])) $proPlz[$plz][] = $e;
        $s = ort_schluessel($ort);
        if (isset($orteGesucht[$s]) && !isset($proOrt[$s])) $proOrt[$s] = $e + ['plz' => $plz];
    }
    fclose($datei);
    return [$proPlz, $proOrt];
}

/** Bester Treffer für ein Mitglied: PLZ + passender Ort, sonst PLZ-Mitte, sonst nur Ort. */
function verorten(string $plz, string $ort, array $proPlz, array $proOrt): ?array
{
    $s = ort_schluessel($ort);
    $kandidaten = $proPlz[$plz] ?? [];
    if ($kandidaten) {
        foreach ($kandidaten as $k) if (ort_schluessel($k['ort']) === $s) return $k + ['genau' => 'ort'];
        $erstesWort = explode(' ', $s)[0] ?? '';
        foreach ($kandidaten as $k) if ($erstesWort !== '' && str_starts_with(ort_schluessel($k['ort']), $erstesWort)) return $k + ['genau' => 'ort'];
        $n = count($kandidaten);
        return ['ort' => $kandidaten[0]['ort'], 'br' => array_sum(array_column($kandidaten, 'br')) / $n,
                'la' => array_sum(array_column($kandidaten, 'la')) / $n, 'genau' => 'plz'];
    }
    return isset($proOrt[$s]) ? $proOrt[$s] + ['genau' => 'nur-ort'] : null;
}

$status = (string)($_GET['status'] ?? '');
$fokus = (string)($_GET['nr'] ?? '');
$alle = abfrage('SELECT mitgliedsnr, name, vorname, adresse, plz, ort, status FROM tbl_mitglieder');
$statuswerte = array_values(array_unique(array_filter(array_map(fn($z) => (string)$z['status'], $alle), 'strlen')));
sort($statuswerte);
$liste = array_values(array_filter($alle, fn($z) => $status === '' || $z['status'] === $status));
nach_namen_sortieren($liste);

$plzGesucht = $orteGesucht = [];
foreach ($liste as $m) {
    if (preg_match('/^\d{5}$/', trim((string)$m['plz']))) $plzGesucht[trim($m['plz'])] = true;
    if (trim((string)$m['ort']) !== '') $orteGesucht[ort_schluessel((string)$m['ort'])] = true;
}
[$proPlz, $proOrt] = plz_eintraege($plzGesucht, $orteGesucht);

// Mitglieder am selben Punkt zusammenfassen
$gruppen = [];
$ohnePosition = [];
foreach ($liste as $m) {
    $pos = verorten(trim((string)$m['plz']), (string)$m['ort'], $proPlz, $proOrt);
    if (!$pos) { $ohnePosition[] = $m; continue; }
    $schluessel = sprintf('%.4f|%.4f', $pos['br'], $pos['la']);
    $gruppen[$schluessel] ??= ['br' => $pos['br'], 'la' => $pos['la'],
        'ort' => trim(($m['plz'] ?: '') . ' ' . ($m['ort'] ?: $pos['ort'])), 'genau' => $pos['genau'], 'mitglieder' => []];
    $gruppen[$schluessel]['mitglieder'][] = [
        'nr' => (string)$m['mitgliedsnr'],
        'name' => trim($m['name'] . ', ' . $m['vorname'], ', '),
        'adresse' => (string)$m['adresse'],
        'url' => url(['seite' => 'mitglied', 'nr' => $m['mitgliedsnr']]),
    ];
}
$gruppen = array_values($gruppen);
$verortet = array_sum(array_map(fn($g) => count($g['mitglieder']), $gruppen));

echo listenkopf('Karte', $verortet . ' von ' . count($liste) . ' Mitgliedern an ' . count($gruppen) . ' Orten');
?>
<form class="filter" method="get">
  <input type="hidden" name="seite" value="karte">
  <select name="status" onchange="this.form.submit()" aria-label="Status">
    <option value="">Alle Status</option>
    <?php foreach ($statuswerte as $s): ?><option<?= $s === $status ? ' selected' : '' ?>><?= e($s) ?></option><?php endforeach; ?>
  </select>
  <noscript><button class="knopf">Anzeigen</button></noscript>
</form>

<div id="karte" class="karte-flaeche" role="region" aria-label="Karte der Wohnorte"></div>
<p class="leise klein">Verortet nach Postleitzahl (Ortsmitte, nicht die Hausnummer) – Mitgliederdaten werden dafür nicht ins Internet geschickt.
  Kartenbilder: © OpenStreetMap-Mitwirkende · PLZ-Koordinaten: GeoNames (CC BY 4.0).</p>

<?php if ($ohnePosition): ?>
<section class="karte">
  <h2>Ohne Kartenposition (<?= count($ohnePosition) ?>)</h2>
  <p class="leise">Keine oder unbekannte Postleitzahl – über „Bearbeiten" ergänzen.</p>
  <ul class="spalten">
    <?php foreach ($ohnePosition as $m): ?>
      <li><?= mitglied_verweis($m['mitgliedsnr']) ?> <span class="leise"><?= e(trim($m['plz'] . ' ' . $m['ort'])) ?></span></li>
    <?php endforeach; ?>
  </ul>
</section>
<?php endif; ?>

<link rel="stylesheet" href="karte/leaflet/leaflet.css?v=1.9.4">
<script src="karte/leaflet/leaflet.js?v=1.9.4"></script>
<script>
(function () {
  const gruppen = <?= json_encode($gruppen, JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT | JSON_UNESCAPED_UNICODE) ?>;
  const fokus = <?= json_encode($fokus, JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT) ?>;
  const flaeche = document.getElementById('karte');
  if (!window.L) { flaeche.textContent = 'Die Karte konnte nicht geladen werden.'; return; }

  const karte = L.map(flaeche, { scrollWheelZoom: true });
  L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
    maxZoom: 18,
    referrerPolicy: 'strict-origin-when-cross-origin', // OSM verlangt eine Herkunftsangabe
    attribution: '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>'
  }).addTo(karte);

  // Popup-Inhalt als DOM bauen – Namen nie als HTML einsetzen
  const inhalt = g => {
    const box = document.createElement('div');
    box.className = 'karte-popup';
    const kopf = document.createElement('b');
    kopf.textContent = g.ort + (g.mitglieder.length > 1 ? ' – ' + g.mitglieder.length + ' Mitglieder' : '');
    box.append(kopf);
    if (g.genau === 'plz') {
      const h = document.createElement('div'); h.className = 'leise'; h.textContent = 'Lage: Mitte des PLZ-Gebiets';
      box.append(h);
    }
    const ul = document.createElement('ul');
    g.mitglieder.forEach(m => {
      const li = document.createElement('li');
      const a = document.createElement('a');
      a.href = m.url; a.textContent = m.name;
      li.append(a);
      if (m.adresse) { const s = document.createElement('span'); s.className = 'leise'; s.textContent = ' · ' + m.adresse; li.append(s); }
      ul.append(li);
    });
    box.append(ul);
    return box;
  };

  const punkte = [];
  let fokusMarker = null;
  gruppen.forEach(g => {
    const n = g.mitglieder.length;
    const groesse = Math.min(46, 24 + Math.round(Math.sqrt(n) * 5));
    const zeichen = L.divIcon({
      className: 'karte-punkt', html: '<span>' + n + '</span>',
      iconSize: [groesse, groesse], iconAnchor: [groesse / 2, groesse / 2]
    });
    const marker = L.marker([g.br, g.la], { icon: zeichen, title: g.ort, keyboard: true })
      .bindPopup(() => inhalt(g), { maxWidth: 320 })
      .addTo(karte);
    punkte.push([g.br, g.la]);
    if (fokus && g.mitglieder.some(m => m.nr === fokus)) fokusMarker = marker;
  });

  if (fokusMarker) {
    karte.setView(fokusMarker.getLatLng(), 12);
    fokusMarker.openPopup();
  } else if (punkte.length) {
    karte.fitBounds(punkte, { padding: [30, 30], maxZoom: 12 });
  } else {
    karte.setView([51.16, 10.45], 6); // Deutschland
  }
})();
</script>
