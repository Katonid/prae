<?php
/*
 * Benutzerkonten und Rechte (seit 1.4.0).
 *
 * Zwei Betriebsarten:
 *  - „gemeinsam": Tabelle vv_benutzer fehlt oder ist leer → Anmeldung wie
 *    früher mit dem gemeinsamen Zugangspasswort aus einstellungen.php; wer
 *    angemeldet ist, darf alles (und soll das erste eigene Konto anlegen).
 *  - „konten": es gibt mindestens ein Konto → nur noch Anmeldung mit
 *    Benutzername + eigenem Passwort; das gemeinsame Passwort gilt nicht mehr.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

const ROLLEN = [
    'ansehen' => ['Nur ansehen',
        'Sieht Mitglieder, Stellplätze, Strom, Arbeitsstunden und Karte – ohne Bankdaten und Kasse. Kann nichts ändern.',
        []],
    'bearbeiten' => ['Bearbeiten',
        'Wie „Nur ansehen", sieht dazu die Bankdaten und darf Mitgliederdaten, Zählerstände und Arbeitsstunden ändern.',
        ['aendern', 'bank']],
    'kasse' => ['Kasse',
        'Wie „Bearbeiten", sieht dazu Kasse & Guthaben, macht die Abrechnungen (Preise, Briefe, E-Mails, Lastschrift) und verschickt Rundmails.',
        ['aendern', 'bank', 'kasse', 'rundmail']],
    'verwaltung' => ['Verwaltung',
        'Darf alles – auch das Änderungsprotokoll sehen und Benutzerkonten verwalten.',
        ['aendern', 'bank', 'kasse', 'rundmail', 'protokoll', 'benutzer']],
];

const FEHLVERSUCHE_BIS_SPERRE = 5;
const SPERRE_MINUTEN = 15;
const PASSWORT_MINDESTLAENGE = 10;
// Sperre in der Datenbank vergleichen – PHP und MariaDB können verschiedene Zeitzonen haben
const BENUTZER_GESPERRT = '(gesperrt_bis IS NOT NULL AND gesperrt_bis > NOW()) AS ist_gesperrt';

function benutzer_tabelle_sql(): string
{
    $d = einstellungen()['db_name'] ?? 'kermel';
    return "CREATE TABLE IF NOT EXISTS $d.vv_benutzer (\n"
         . "  id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,\n"
         . "  benutzername VARCHAR(30) NOT NULL UNIQUE,\n"
         . "  anzeigename VARCHAR(100) NOT NULL,\n"
         . "  rolle VARCHAR(20) NOT NULL,\n"
         . "  passwort_hash VARCHAR(255) NOT NULL,\n"
         . "  passwort_neu TINYINT(1) NOT NULL DEFAULT 1,\n"
         . "  aktiv TINYINT(1) NOT NULL DEFAULT 1,\n"
         . "  fehlversuche INT NOT NULL DEFAULT 0,\n"
         . "  gesperrt_bis DATETIME NULL,\n"
         . "  letzte_anmeldung DATETIME NULL,\n"
         . "  angelegt DATETIME NOT NULL\n"
         . ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;";
}

/**
 * Anzahl der Konten; null = Tabelle gibt es (noch) nicht.
 * Andere Datenbankfehler werden NICHT verschluckt – sonst könnte ein
 * Störfall heimlich das gemeinsame Passwort wieder gültig machen.
 */
function benutzer_anzahl(): ?int
{
    static $anzahl = false;
    if ($anzahl === false) {
        try {
            $anzahl = (int)(abfrage('SELECT COUNT(*) AS n FROM vv_benutzer')[0]['n'] ?? 0);
        } catch (mysqli_sql_exception $f) {
            if ($f->getCode() !== 1146) throw $f; // 1146 = Tabelle fehlt
            $anzahl = null;
        }
    }
    return $anzahl;
}

function konten_aktiv(): bool
{
    return (benutzer_anzahl() ?? 0) > 0;
}

/** Ein Konto frisch aus der Datenbank (Rolle/Sperre gelten so sofort). */
function benutzer_laden(int $id): ?array
{
    return abfrage('SELECT *, ' . BENUTZER_GESPERRT . ' FROM vv_benutzer WHERE id = ?', [$id])[0] ?? null;
}

/** Wer ist angemeldet? Im gemeinsamen Betrieb ein „Gemeinsamer Zugang" mit allen Rechten. */
function aktueller_benutzer(): ?array
{
    static $b = false;
    if ($b !== false) return $b;
    $b = null;
    if (empty($_SESSION['angemeldet'])) return $b;
    if (!konten_aktiv()) {
        // Hat sich jemand gerade das erste Konto angelegt, gilt schon dieses.
        $b = ['id' => 0, 'benutzername' => '', 'anzeigename' => 'Gemeinsamer Zugang', 'rolle' => 'verwaltung', 'passwort_neu' => 0];
        return $b;
    }
    $id = (int)($_SESSION['benutzer_id'] ?? 0);
    $z = $id ? benutzer_laden($id) : null;
    // Deaktiviert oder Passwort inzwischen (von der Verwaltung) neu gesetzt → abgemeldet
    if ($z && (int)$z['aktiv'] === 1 && hash_equals((string)($_SESSION['passwort_stand'] ?? ''), passwort_stand($z['passwort_hash']))) {
        $b = $z;
    }
    return $b;
}

/** Kurzer Fingerabdruck des Passwort-Hashs: ändert sich mit jedem neuen Passwort. */
function passwort_stand(string $hash): string
{
    return substr(hash('sha256', $hash), 0, 16);
}

function darf(string $recht): bool
{
    $b = aktueller_benutzer();
    return $b !== null && in_array($recht, ROLLEN[$b['rolle']][2] ?? [], true);
}

function rolle_name(string $rolle): string
{
    return ROLLEN[$rolle][0] ?? $rolle;
}

/** Wer etwas ändert – steht im Änderungsprotokoll. */
function wer(): string
{
    $b = aktueller_benutzer();
    if (!$b) return '';
    return $b['id'] ? $b['anzeigename'] . ' (' . $b['benutzername'] . ')' : $b['anzeigename'];
}

/** Startpasswort zum Weitergeben: gut lesbar, ohne leicht verwechselbare Zeichen. */
function passwort_vorschlag(): string
{
    $zeichen = 'abcdefghjkmnpqrstuvwxyz23456789';
    $teile = [];
    for ($t = 0; $t < 3; $t++) {
        $s = '';
        for ($i = 0; $i < 4; $i++) $s .= $zeichen[random_int(0, strlen($zeichen) - 1)];
        $teile[] = $s;
    }
    return implode('-', $teile);
}

/** Prüft ein neues Passwort; liefert den Fehlertext oder ''. */
function passwort_fehler(string $neu, string $wiederholung, string $benutzername): string
{
    if (mb_strlen($neu) < PASSWORT_MINDESTLAENGE) return 'Das Passwort braucht mindestens ' . PASSWORT_MINDESTLAENGE . ' Zeichen.';
    if ($neu !== $wiederholung) return 'Die beiden Passwörter stimmen nicht überein.';
    if ($benutzername !== '' && mb_stripos($neu, $benutzername) !== false) return 'Das Passwort darf den Benutzernamen nicht enthalten.';
    return '';
}

/** Sitzung auf ein Konto setzen (nach Anmeldung oder eigenem Passwortwechsel). */
function sitzung_fuer(array $z): void
{
    session_regenerate_id(true);
    $_SESSION['angemeldet'] = true;
    $_SESSION['benutzer_id'] = (int)$z['id'];
    $_SESSION['passwort_stand'] = passwort_stand($z['passwort_hash']);
    // Angemeldet bleiben: mit neuem Passwort/neuem Konto das Cookie gleich mitziehen
    if (function_exists('bleiben_cookie') && isset($_COOKIE[bleiben_cookie()])) {
        bleiben_setzen((int)$z['id'], $_SESSION['passwort_stand']);
    }
}

/** Anzahl aktiver Verwaltungs-Konten (die letzte darf nicht verschwinden). */
function verwaltungs_konten(): int
{
    return (int)(abfrage("SELECT COUNT(*) AS n FROM vv_benutzer WHERE aktiv = 1 AND rolle = 'verwaltung'")[0]['n'] ?? 0);
}
