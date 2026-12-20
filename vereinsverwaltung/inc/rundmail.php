<?php
/*
 * Rundmail (seit 1.8.0): E-Mail an einen auswählbaren Kreis von Mitgliedern,
 * Wunsch des Nutzers statt „Supermailer". Jede Mail geht einzeln an einen
 * Empfänger über das IONOS-Postfach (inc/postausgang.php), mit Pause
 * dazwischen und Stundengrenze (Werte `rundmail_pause`, `rundmail_je_stunde`).
 *
 * Eine Rundmail = Zeile in vv_rundmail + Empfängerliste in
 * vv_rundmail_empfaenger (beim Speichern des Entwurfs ermittelt und
 * festgehalten). Gleiche Adresse bei mehreren Mitgliedern (Paare) → eine Mail.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

const RUNDMAIL_ANHANG_HOECHSTENS = 5_000_000; // Bytes; als Base64 in MEDIUMTEXT (16 MB)
const RUNDMAIL_TEXT_HOECHSTENS = 20000;        // Zeichen
const RUNDMAIL_SEKUNDEN_JE_SCHRITT = 20;       // so lange arbeitet eine Anfrage höchstens, dann lädt die Seite neu
const RUNDMAIL_PLATZHALTER = [
    'vorname' => 'Vorname (bei mehreren Mitgliedern mit derselben Adresse: „Erika und Max")',
    'name' => 'Nachname',
    'mitgliedsnr' => 'Mitgliedsnummer(n)',
];

function rundmail_tabellen_sql(): string
{
    $d = einstellungen()['db_name'] ?? 'kermel';
    return "CREATE TABLE IF NOT EXISTS $d.vv_rundmail (\n"
         . "  id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,\n"
         . "  angelegt DATETIME NOT NULL,\n"
         . "  angelegt_von VARCHAR(150) NOT NULL DEFAULT '',\n"
         . "  betreff VARCHAR(250) NOT NULL,\n"
         . "  text MEDIUMTEXT NOT NULL,\n"
         . "  absender_name VARCHAR(150) NOT NULL DEFAULT '',\n"
         . "  antwort_an VARCHAR(250) NOT NULL DEFAULT '',\n"
         . "  auswahl TEXT NOT NULL,\n"
         . "  anhang_name VARCHAR(200) NOT NULL DEFAULT '',\n"
         . "  anhang MEDIUMTEXT NULL,\n"
         . "  probe_gesendet DATETIME NULL,\n"
         . "  versand_start DATETIME NULL,\n"
         . "  verworfen DATETIME NULL\n"
         . ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;\n"
         . "CREATE TABLE IF NOT EXISTS $d.vv_rundmail_empfaenger (\n"
         . "  id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,\n"
         . "  rundmail INT NOT NULL,\n"
         . "  nummern VARCHAR(255) NOT NULL,\n"
         . "  vorname VARCHAR(255) NOT NULL DEFAULT '',\n"
         . "  name VARCHAR(255) NOT NULL DEFAULT '',\n"
         . "  anzeige VARCHAR(255) NOT NULL DEFAULT '',\n"
         . "  email VARCHAR(255) NOT NULL DEFAULT '',\n"
         . "  aktiv TINYINT(1) NOT NULL DEFAULT 1,\n"
         . "  gesendet DATETIME NULL,\n"
         . "  fehler VARCHAR(255) NULL,\n"
         . "  INDEX (rundmail),\n"
         . "  INDEX (gesendet)\n"
         . ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;";
}

function rundmail_tabellen_da(): bool
{
    return abfrage_still('SELECT 1 FROM vv_rundmail LIMIT 1') !== null
        && abfrage_still('SELECT 1 FROM vv_rundmail_empfaenger LIMIT 1') !== null;
}

/** Alle Mitgliedsstatus aus aktuellen und ehemaligen Mitgliedern; '' = ohne Status. */
function rundmail_status_liste(): array
{
    $liste = [];
    foreach (['tbl_mitglieder', 'tbl_mitglieder_ehemalig'] as $t) {
        foreach (abfrage_still("SELECT DISTINCT status FROM `$t`") ?? [] as $z) $liste[] = trim((string)$z['status']);
    }
    $liste = array_values(array_unique($liste));
    sort($liste, SORT_STRING | SORT_FLAG_CASE);
    return $liste;
}

/** „Erika", „Erika und Max", „Erika, Max und Paul" */
function aufzaehlen(array $teile): string
{
    $teile = array_values(array_unique(array_filter(array_map('trim', $teile), 'strlen')));
    if (count($teile) < 2) return $teile[0] ?? '';
    $letzter = array_pop($teile);
    return implode(', ', $teile) . ' und ' . $letzter;
}

/**
 * Empfänger nach der Auswahl ermitteln.
 * $auswahl: kreis (aktuell|ehemalig|beide), status (Liste; '' = ohne Status), nur_pacht, kinder.
 * Ergebnis: Liste von [nummern, vorname, name, email, anzeige]; email '' = keine gültige Adresse.
 * vorname/name sind für die Platzhalter („Hans und Erika"), anzeige für die Liste („Hans Beispiel, Erika Muster").
 */
function rundmail_empfaenger_ermitteln(array $auswahl): array
{
    $tabellen = match ($auswahl['kreis'] ?? 'aktuell') {
        'ehemalig' => ['tbl_mitglieder_ehemalig'],
        'beide' => ['tbl_mitglieder', 'tbl_mitglieder_ehemalig'],
        default => ['tbl_mitglieder'],
    };
    $status = array_map('strval', (array)($auswahl['status'] ?? []));
    $mitAdresse = [];
    $ohne = [];
    foreach ($tabellen as $t) {
        foreach (abfrage_still("SELECT mitgliedsnr, name, vorname, email, status, personenstand, pacht FROM `$t` ORDER BY name, vorname") ?? [] as $m) {
            if (!in_array(trim((string)$m['status']), $status, true)) continue;
            if (!empty($auswahl['nur_pacht']) && ja_nein($m['pacht']) !== 'ja') continue;
            if (empty($auswahl['kinder']) && ist_kind($m['personenstand'])) continue;
            $email = mail_adresse($m['email']);
            $eintrag = [trim((string)$m['mitgliedsnr']), trim((string)$m['vorname']), trim((string)$m['name'])];
            if ($email === '') {
                $ohne[] = [[$eintrag[0]], $eintrag[1], $eintrag[2], '', trim($eintrag[1] . ' ' . $eintrag[2])];
            } else {
                $mitAdresse[mb_strtolower($email)][] = $eintrag + [3 => $email];
            }
        }
    }
    $liste = [];
    foreach ($mitAdresse as $gruppe) {
        $liste[] = [array_values(array_unique(array_column($gruppe, 0))), aufzaehlen(array_column($gruppe, 1)),
                    aufzaehlen(array_column($gruppe, 2)), $gruppe[0][3],
                    implode(', ', array_unique(array_map(fn($m) => trim($m[1] . ' ' . $m[2]), $gruppe)))];
    }
    return array_merge($liste, $ohne);
}

function rundmail_laden(int $id): ?array
{
    return abfrage('SELECT * FROM vv_rundmail WHERE id = ?', [$id])[0] ?? null;
}

function rundmail_empfaenger(int $id): array
{
    $liste = abfrage('SELECT id, nummern, vorname, name, anzeige, email, aktiv, gesendet, fehler FROM vv_rundmail_empfaenger WHERE rundmail = ? ORDER BY email = \'\', name, vorname', [$id]);
    foreach ($liste as &$e) { $e['id'] = (int)$e['id']; $e['aktiv'] = (int)$e['aktiv'] === 1; }
    return $liste;
}

/** Platzhalter für einen Empfänger. */
function rundmail_werte(array $e): array
{
    return ['vorname' => $e['vorname'], 'name' => $e['name'], 'mitgliedsnr' => str_replace(',', ', ', (string)$e['nummern'])];
}

/** [Betreff, Text] für einen Empfänger. */
function rundmail_inhalt(array $r, array $e): array
{
    $w = rundmail_werte($e);
    return [text_fuellen((string)$r['betreff'], $w), text_fuellen((string)$r['text'], $w)];
}

function rundmail_anhaenge(array $r): array
{
    if ((string)$r['anhang_name'] === '' || $r['anhang'] === null) return [];
    return [[(string)$r['anhang_name'], (string)base64_decode((string)$r['anhang'])]];
}

function rundmail_optionen(array $r): array
{
    return ['name' => (string)$r['absender_name'], 'antwort_an' => (string)$r['antwort_an']];
}

/** Wie viele Rundmail-E-Mails in der letzten Stunde rausgingen, und in wie vielen Sekunden wieder eine frei ist. */
function rundmail_stunde(): array
{
    $z = abfrage('SELECT COUNT(*) AS n, TIMESTAMPDIFF(SECOND, NOW(), MIN(gesendet) + INTERVAL 1 HOUR) AS frei
                  FROM vv_rundmail_empfaenger WHERE gesendet > NOW() - INTERVAL 1 HOUR')[0] ?? ['n' => 0, 'frei' => 0];
    return [(int)$z['n'], max(1, (int)$z['frei'])];
}

/** Kurzbeschreibung der Auswahl für die Übersicht. */
function rundmail_auswahl_text(array $a): string
{
    $kreis = ['aktuell' => 'aktuelle Mitglieder', 'ehemalig' => 'ehemalige Mitglieder', 'beide' => 'aktuelle und ehemalige Mitglieder'][$a['kreis'] ?? 'aktuell'] ?? '';
    $status = array_map(fn($s) => $s === '' ? 'ohne Status' : $s, (array)($a['status'] ?? []));
    return $kreis . ' · Status: ' . ($status ? implode(', ', $status) : '–')
        . (!empty($a['nur_pacht']) ? ' · nur mit Pacht' : '') . (!empty($a['kinder']) ? ' · mit Kindern' : '');
}
