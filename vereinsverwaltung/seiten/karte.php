<?php
/*
 * Karte: Wohnorte der Mitglieder.
 *
 * Zwei Stufen:
 *  1. Ungefähr – über die Postleitzahl mit der mitgelieferten Liste
 *     karte/plz.tsv (GeoNames). Dafür verlässt nichts die DiskStation.
 *  2. Genau – auf Knopfdruck fragt der BROWSER die Adresssuche von
 *     OpenStreetMap (Nominatim) nach Straße, PLZ und Ort (ohne Namen) und
 *     schickt das Ergebnis hierher; gespeichert wird es in der Tabelle
 *     vv_koordinaten, damit jede Adresse nur einmal gesucht wird.
 *     Ändert sich eine Adresse, ändert sich ihr Schlüssel → wird neu gesucht.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

const PLZ_DATEI = __DIR__ . '/../karte/plz.tsv';

function koordinaten_sql(): string
{
    $d = einstellungen()['db_name'] ?? 'kermel';
    return "CREATE TABLE IF NOT EXISTS $d.vv_koordinaten (\n"
         . "  schluessel CHAR(40) NOT NULL PRIMARY KEY,\n"
         . "  adresse VARCHAR(255) NOT NULL,\n"
         . "  breite DECIMAL(9,6) NULL,\n"
         . "  laenge DECIMAL(9,6) NULL,\n"
         . "  zeit DATETIME NOT NULL\n"
         . ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;";
}

/** Adresse als eine Zeile, so wie sie gesucht wird. */
function adresse_zeile(array $m): string
{
    return trim(trim((string)$m['adresse']) . ', ' . trim(trim((string)$m['plz']) . ' ' . trim((string)$m['ort'])), ', ');
}

/** Fester Schlüssel je Adresse (Groß-/Kleinschreibung und Leerzeichen egal). */
function adress_schluessel(array $m): string
{
    return sha1(mb_strtolower(preg_replace('/\s+/u', ' ', adresse_zeile($m))));
}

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

/** Ungefähre Lage: PLZ + passender Ort, sonst PLZ-Mitte, sonst nur Ort. */
function verorten(string $plz, string $ort, array $proPlz, array $proOrt): ?array
{
    $s = ort_schluessel($ort);
    $kandidaten = $proPlz[$plz] ?? [];
    if ($kandidaten) {
        foreach ($kandidaten as $k) if (ort_schluessel($k['ort']) === $s) return $k;
        $erstesWort = explode(' ', $s)[0] ?? '';
        foreach ($kandidaten as $k) if ($erstesWort !== '' && str_starts_with(ort_schluessel($k['ort']), $erstesWort)) return $k;
        $n = count($kandidaten);
        return ['ort' => $kandidaten[0]['ort'], 'br' => array_sum(array_column($kandidaten, 'br')) / $n,
                'la' => array_sum(array_column($kandidaten, 'la')) / $n];
    }
    return $proOrt[$s] ?? null;
}

/* ---------- Ergebnis der Adresssuche speichern (Aufruf aus dem Browser) ---------- */

if ($_SERVER['REQUEST_METHOD'] === 'POST' && ($_POST['aktion'] ?? '') === 'koordinate') {
    while (ob_get_level() > 0) ob_end_clean();
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    $antwort = function (int $code, array $daten): never {
        http_response_code($code);
        echo json_encode($daten, JSON_UNESCAPED_UNICODE);
        exit;
    };
    if (!formschutz_ok()) $antwort(403, ['fehler' => 'Die Seite war zu lange offen – bitte neu laden.']);
    if (!darf('aendern')) $antwort(403, ['fehler' => 'Dafür hat dein Konto keine Berechtigung.']);
    $schluessel = (string)($_POST['schluessel'] ?? '');
    $treffer = null;
    if (preg_match('/^[0-9a-f]{40}$/', $schluessel)) {
        foreach (abfrage('SELECT adresse, plz, ort FROM tbl_mitglieder') as $m) {
            if (adress_schluessel($m) === $schluessel) { $treffer = $m; break; }
        }
    }
    if (!$treffer) $antwort(404, ['fehler' => 'Diese Adresse gibt es nicht (mehr).']);
    $br = $la = null;
    if (($_POST['br'] ?? '') !== '' && ($_POST['la'] ?? '') !== '') {
        $br = (float)$_POST['br'];
        $la = (float)$_POST['la'];
        if (abs($br) > 90 || abs($la) > 180) $antwort(400, ['fehler' => 'Ungültige Koordinaten.']);
        $br = sprintf('%.6f', $br);
        $la = sprintf('%.6f', $la);
    }
    try {
        ausfuehren('INSERT INTO vv_koordinaten (schluessel, adresse, breite, laenge, zeit) VALUES (?, ?, ?, ?, NOW())'
            . ' ON DUPLICATE KEY UPDATE adresse = VALUES(adresse), breite = VALUES(breite), laenge = VALUES(laenge), zeit = NOW()',
            [$schluessel, mb_substr(adresse_zeile($treffer), 0, 255), $br, $la]);
    } catch (mysqli_sql_exception $f) {
        $antwort(500, ['fehler' => trim(html_entity_decode(strip_tags(schreibfehler_text($f))))]);
    }
    $antwort(200, ['ok' => true]);
}

/* Nicht gefundene Adressen noch einmal suchen lassen */
if (darf('aendern') && speichern_angefragt() && ($_POST['aktion'] ?? '') === 'nochmal') {
    ausfuehren('DELETE FROM vv_koordinaten WHERE breite IS NULL');
    meldung('Die nicht gefundenen Adressen werden beim nächsten „Jetzt genau verorten" noch einmal gesucht.');
    weiter(['seite' => 'karte']);
}

/* ---------- Seite ---------- */

$status = (string)($_GET['status'] ?? '');
$fokus = (string)($_GET['nr'] ?? '');
$alle = abfrage('SELECT mitgliedsnr, name, vorname, adresse, plz, ort, status FROM tbl_mitglieder');
$statuswerte = array_values(array_unique(array_filter(array_map(fn($z) => (string)$z['status'], $alle), 'strlen')));
sort($statuswerte);
$liste = array_values(array_filter($alle, fn($z) => $status === '' || $z['status'] === $status));
nach_namen_sortieren($liste);

// Gespeicherte genaue Koordinaten (Tabelle fehlt → null)
$gespeichert = null;
$zeilen = abfrage_still('SELECT schluessel, breite, laenge FROM vv_koordinaten');
if ($zeilen !== null) {
    $gespeichert = [];
    foreach ($zeilen as $z) $gespeichert[$z['schluessel']] = $z;
    // Einträge zu Adressen, die es nicht mehr gibt (umgezogen, ausgetreten), wegräumen
    $aktuell = array_flip(array_map('adress_schluessel', $alle));
    $veraltet = array_keys(array_diff_key($gespeichert, $aktuell));
    if ($veraltet) {
        abfrage_still('DELETE FROM vv_koordinaten WHERE schluessel IN (' . implode(',', array_fill(0, count($veraltet), '?')) . ')', $veraltet);
    }
}

$plzGesucht = $orteGesucht = [];
foreach ($liste as $m) {
    if (preg_match('/^\d{5}$/', trim((string)$m['plz']))) $plzGesucht[trim($m['plz'])] = true;
    if (trim((string)$m['ort']) !== '') $orteGesucht[ort_schluessel((string)$m['ort'])] = true;
}
[$proPlz, $proOrt] = plz_eintraege($plzGesucht, $orteGesucht);

$gruppen = [];
$ohnePosition = [];
$nichtGefunden = [];
$offen = [];          // noch zu suchende Adressen (ohne Namen!)
$genauZahl = 0;
foreach ($liste as $m) {
    $s = adress_schluessel($m);
    $hatAdresse = trim((string)$m['adresse']) !== '' && (trim((string)$m['plz']) !== '' || trim((string)$m['ort']) !== '');
    $ungefaehr = verorten(trim((string)$m['plz']), (string)$m['ort'], $proPlz, $proOrt);
    $eintrag = $gespeichert[$s] ?? null;

    if ($eintrag && $eintrag['breite'] !== null) {
        $pos = ['br' => (float)$eintrag['breite'], 'la' => (float)$eintrag['laenge']];
        $genau = true;
        $genauZahl++;
    } else {
        $pos = $ungefaehr;
        $genau = false;
        if ($hatAdresse && $gespeichert !== null) {
            if ($eintrag) $nichtGefunden[] = $m;
            elseif (!isset($offen[$s])) $offen[$s] = ['s' => $s, 'strasse' => trim((string)$m['adresse']),
                'plz' => trim((string)$m['plz']), 'ort' => trim((string)$m['ort']),
                'br' => $ungefaehr['br'] ?? null, 'la' => $ungefaehr['la'] ?? null];
        }
    }
    if (!$pos) { $ohnePosition[] = $m; continue; }

    $gk = $genau ? sprintf('g%.6f|%.6f', $pos['br'], $pos['la']) : sprintf('u%.4f|%.4f', $pos['br'], $pos['la']);
    $gruppen[$gk] ??= ['br' => $pos['br'], 'la' => $pos['la'], 'genau' => $genau,
        'ort' => $genau ? adresse_zeile($m) : trim($m['plz'] . ' ' . ($m['ort'] ?: ($ungefaehr['ort'] ?? ''))),
        'mitglieder' => []];
    $gruppen[$gk]['mitglieder'][] = [
        'nr' => (string)$m['mitgliedsnr'],
        'name' => trim($m['name'] . ', ' . $m['vorname'], ', '),
        'adresse' => (string)$m['adresse'],
        'zeile' => adresse_zeile($m),
        'url' => url(['seite' => 'mitglied', 'nr' => $m['mitgliedsnr']]),
    ];
}
// Genaue Punkte: eine Adresse → steht im Kopf; mehrere Adressen am selben Punkt
// (Hausnummer unbekannt, nur die Straße gefunden) → Ort im Kopf, Straße je Mitglied
foreach ($gruppen as &$g) {
    $verschieden = count(array_unique(array_column($g['mitglieder'], 'zeile'))) > 1;
    if ($g['genau'] && $verschieden) $g['ort'] = trim($g['mitglieder'][0]['zeile'] === '' ? '' : preg_replace('/^.*,\s*/', '', $g['mitglieder'][0]['zeile']));
    foreach ($g['mitglieder'] as &$mm) {
        if ($g['genau'] && !$verschieden) $mm['adresse'] = '';
        unset($mm['zeile']);
    }
    unset($mm);
}
unset($g);
$gruppen = array_values($gruppen);
$offen = array_values($offen);
$verortet = array_sum(array_map(fn($g) => count($g['mitglieder']), $gruppen));
$json = JSON_HEX_TAG | JSON_HEX_AMP | JSON_HEX_APOS | JSON_HEX_QUOT | JSON_UNESCAPED_UNICODE;

echo listenkopf('Karte', $verortet . ' von ' . count($liste) . ' Mitgliedern'
    . ($genauZahl ? ', davon ' . $genauZahl . ' genau' : ''));
?>
<form class="filter" method="get">
  <input type="hidden" name="seite" value="karte">
  <select name="status" onchange="this.form.submit()" aria-label="Status">
    <option value="">Alle Status</option>
    <?php foreach ($statuswerte as $s): ?><option<?= $s === $status ? ' selected' : '' ?>><?= e($s) ?></option><?php endforeach; ?>
  </select>
  <noscript><button class="knopf">Anzeigen</button></noscript>
</form>

<?php if ($gespeichert === null): ?>
<div class="hinweis">
  <p><b>Für die genaue Lage (Hausadresse) fehlt noch eine Tabelle.</b> Bis dahin zeigt die Karte jedes Mitglied
    ungefähr – in der Mitte seines Orts bzw. Postleitzahl-Gebiets.</p>
  <p>Einmal in phpMyAdmin ausführen (Startseite → Reiter „SQL" → einfügen → „OK"), dann diese Seite neu laden:</p>
  <pre class="code"><?= e(koordinaten_sql()) ?></pre>
</div>
<?php elseif ($offen && darf('aendern')): ?>
<div class="hinweis" id="verorten">
  <p><b><?= count($offen) === 1 ? 'Eine Adresse ist' : count($offen) . ' Adressen sind' ?> erst ungefähr eingezeichnet</b> (Mitte des Orts).
    Für die genaue Lage werden Straße, PLZ und Ort – <b>ohne Namen</b> – an die Adresssuche von OpenStreetMap geschickt.
    Das dauert etwa eine Sekunde je Adresse und ist nur einmal nötig; neue oder geänderte Adressen kommen später hier wieder.</p>
  <p class="aktionen">
    <button type="button" class="knopf" id="verorten-start">Jetzt genau verorten</button>
    <button type="button" class="knopf leicht" id="verorten-halt" hidden>Anhalten</button>
    <span id="verorten-stand" class="leise" aria-live="polite"></span>
  </p>
</div>
<?php endif; ?>

<div id="karte" class="karte-flaeche" role="region" aria-label="Karte der Wohnorte"></div>
<p class="leise klein">
  <span class="karte-zeichen"></span> genaue Adresse ·
  <span class="karte-zeichen ungefaehr"></span> ungefähr (Ortsmitte) ·
  Kartenbilder und Adresssuche: © OpenStreetMap-Mitwirkende · PLZ-Koordinaten: GeoNames (CC BY 4.0).</p>

<?php if ($nichtGefunden): ?>
<section class="karte">
  <div class="kartenkopf">
    <h2>Adresse nicht gefunden (<?= count($nichtGefunden) ?>)</h2>
    <?php if (darf('aendern')): ?><form method="post"><?= formschutz_feld() ?><input type="hidden" name="aktion" value="nochmal">
      <button class="knopf leicht">Noch einmal suchen</button></form><?php endif; ?>
  </div>
  <p class="leise">Diese Mitglieder stehen nur ungefähr auf der Karte. Meist hilft es, die Schreibweise der Straße
    über „Bearbeiten" zu korrigieren – dann wird die Adresse beim nächsten „Jetzt genau verorten" neu gesucht.</p>
  <ul class="spalten">
    <?php foreach ($nichtGefunden as $m): ?>
      <li><?= mitglied_verweis($m['mitgliedsnr']) ?> <span class="leise"><?= e(adresse_zeile($m)) ?></span></li>
    <?php endforeach; ?>
  </ul>
</section>
<?php endif; ?>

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
  const gruppen = <?= json_encode($gruppen, $json) ?>;
  const offen = <?= json_encode($offen, $json) ?>;
  const formschutz = <?= json_encode($_SESSION['formschutz'] ?? '', $json) ?>;
  const fokus = <?= json_encode($fokus, $json) ?>;
  const flaeche = document.getElementById('karte');

  /* ---------- Karte ---------- */
  if (!window.L) {
    flaeche.textContent = 'Die Karte konnte nicht geladen werden.';
  } else {
    const karte = L.map(flaeche, { scrollWheelZoom: true });
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
      maxZoom: 19,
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
      if (!g.genau) {
        const h = document.createElement('div'); h.className = 'leise'; h.textContent = 'Lage ungefähr (Ortsmitte)';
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
      const groesse = g.genau && n === 1 ? 16 : Math.min(46, 22 + Math.round(Math.sqrt(n) * 5));
      const zeichen = L.divIcon({
        className: 'karte-punkt' + (g.genau ? '' : ' ungefaehr'),
        html: n > 1 || !g.genau ? '<span>' + n + '</span>' : '',
        iconSize: [groesse, groesse], iconAnchor: [groesse / 2, groesse / 2]
      });
      const marker = L.marker([g.br, g.la], { icon: zeichen, title: g.ort, keyboard: true, riseOnHover: true,
                                              zIndexOffset: g.genau ? 100 : 0 })
        .bindPopup(() => inhalt(g), { maxWidth: 320 })
        .addTo(karte);
      punkte.push([g.br, g.la]);
      if (fokus && g.mitglieder.some(m => m.nr === fokus)) fokusMarker = marker;
    });

    if (fokusMarker) {
      karte.setView(fokusMarker.getLatLng(), 15);
      fokusMarker.openPopup();
    } else if (punkte.length) {
      karte.fitBounds(punkte, { padding: [30, 30], maxZoom: 13 });
    } else {
      karte.setView([51.16, 10.45], 6); // Deutschland
    }
  }

  /* ---------- Genaue Verortung über Nominatim (OpenStreetMap) ---------- */
  const start = document.getElementById('verorten-start');
  if (!start || !offen.length) return;
  const halt = document.getElementById('verorten-halt');
  const stand = document.getElementById('verorten-stand');
  const pause = ms => new Promise(r => setTimeout(r, ms));
  let anhalten = false;
  let letzteAnfrage = 0;

  // Höchstens eine Anfrage pro Sekunde (Nutzungsregeln von Nominatim)
  async function suche(parameter) {
    const warten = letzteAnfrage + 1100 - Date.now();
    if (warten > 0) await pause(warten);
    letzteAnfrage = Date.now();
    const p = new URLSearchParams({ format: 'jsonv2', limit: '1', countrycodes: 'de', ...parameter });
    const holen = () => fetch('https://nominatim.openstreetmap.org/search?' + p, {
      referrerPolicy: 'strict-origin-when-cross-origin', headers: { 'Accept-Language': 'de' }
    });
    let r;
    try {
      r = await holen();
    } catch (f) {
      // Eine Ablehnung wegen zu vieler Anfragen kommt ohne CORS-Freigabe an und
      // sieht dann aus wie „keine Verbindung" – kurz warten, einmal neu versuchen.
      await pause(5000);
      letzteAnfrage = Date.now();
      try { r = await holen(); } catch (f2) { throw new Error('weg'); }
    }
    if (r.status === 429 || r.status === 403) throw new Error('voll');
    if (!r.ok) throw new Error('Die Adresssuche antwortet mit Fehler ' + r.status + '.');
    const daten = await r.json();
    return daten.length ? { br: +daten[0].lat, la: +daten[0].lon } : null;
  }

  // Abstand in km – ein Treffer weit weg vom eigenen Ort ist ein Irrtum
  function km(a, b) {
    const r = Math.PI / 180, x = (b.la - a.la) * r * Math.cos((a.br + b.br) / 2 * r), y = (b.br - a.br) * r;
    return Math.sqrt(x * x + y * y) * 6371;
  }
  const plausibel = (t, o) => t && (o.br === null || km(t, o) < 30);

  async function verorte(o) {
    let t = null;
    if (o.plz || o.ort) {
      t = await suche({ street: o.strasse, ...(o.plz ? { postalcode: o.plz } : {}), ...(o.ort ? { city: o.ort } : {}) });
      if (!plausibel(t, o)) t = null;
    }
    if (!t) {
      t = await suche({ q: o.strasse + ', ' + (o.plz + ' ' + o.ort).trim() });
      if (!plausibel(t, o)) t = null;
    }
    return t;
  }

  async function speichern(o, t) {
    const f = new FormData();
    f.append('aktion', 'koordinate'); f.append('formschutz', formschutz); f.append('schluessel', o.s);
    f.append('br', t ? String(t.br) : ''); f.append('la', t ? String(t.la) : '');
    const r = await fetch('?seite=karte', { method: 'POST', body: f, credentials: 'same-origin' });
    const antwort = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(antwort.fehler || 'Speichern ging nicht (' + r.status + ').');
  }

  start.addEventListener('click', async () => {
    start.disabled = true; halt.hidden = false; anhalten = false;
    let fertig = 0, gefunden = 0;
    const gesamt = offen.length;
    try {
      while (offen.length && !anhalten) {
        const o = offen[0];
        stand.textContent = 'Suche Adresse ' + (fertig + 1) + ' von ' + gesamt + ' …';
        const t = await verorte(o);
        await speichern(o, t);
        offen.shift(); // erledigt – beim nächsten Tippen geht es mit dem Rest weiter
        fertig++; if (t) gefunden++;
      }
      stand.textContent = gefunden + ' von ' + fertig + ' gefunden – Karte wird neu geladen …';
      location.reload();
    } catch (f) {
      start.disabled = false; halt.hidden = true;
      stand.textContent = (f.message === 'voll'
        ? 'Die Adresssuche von OpenStreetMap möchte gerade keine weiteren Anfragen. Bitte später noch einmal tippen.'
        : f.message === 'weg' ? 'Die Adresssuche ist gerade nicht erreichbar oder überlastet. Bitte in ein paar Minuten noch einmal tippen.'
        : f instanceof TypeError ? 'Keine Verbindung zum Server der Vereinsverwaltung.' : f.message)
        + (fertig ? ' Bisher ' + fertig + ' Adressen gespeichert – es geht beim nächsten Mal mit dem Rest weiter.' : '');
    }
  });
  halt.addEventListener('click', () => { anhalten = true; stand.textContent = 'Wird angehalten …'; });
})();
</script>
