<?php
/* Anmeldung: eigene Konten (inc/benutzer.php) oder – solange es keine gibt – gemeinsames Zugangspasswort. */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

const SITZUNG_DAUER = 4 * 3600; // nach 4 Stunden ohne Klick abmelden
const BLEIBEN_TAGE = 30;        // „Auf diesem Gerät angemeldet bleiben" (seit 1.8.4)

function sitzung_starten(): void
{
    if (session_status() === PHP_SESSION_ACTIVE) return;
    // Eigener Cookie-Name je Installation (Ordner): Liegen zwei Kopien auf
    // demselben Server (z. B. „vereinsdemo" neben der echten), teilten sie
    // sich sonst die Anmeldung – wer in der einen angemeldet war, war es
    // ohne Passwort auch in der anderen (gefunden 1.8.1).
    session_name('vv_' . substr(sha1(dirname(__DIR__)), 0, 12));
    // PHP räumt Sitzungen sonst schon nach 24 Minuten ab (Vorgabe) – das war
    // ein Grund für die häufige Passwortabfrage (1.8.4).
    @ini_set('session.gc_maxlifetime', (string)SITZUNG_DAUER);
    session_set_cookie_params([
        'httponly' => true,
        'samesite' => 'Strict',
        'secure' => !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off',
    ]);
    session_start();
    if (!empty($_SESSION['angemeldet']) && time() - ($_SESSION['zuletzt'] ?? 0) > SITZUNG_DAUER) {
        $_SESSION = [];
    }
    $_SESSION['zuletzt'] = time();
    if (empty($_SESSION['formschutz'])) $_SESSION['formschutz'] = bin2hex(random_bytes(16));
}

function angemeldet(): bool
{
    return aktueller_benutzer() !== null;
}

/** Verstecktes Feld gegen untergeschobene Formulare. */
function formschutz_feld(): string
{
    return '<input type="hidden" name="formschutz" value="' . e($_SESSION['formschutz'] ?? '') . '">';
}

function formschutz_ok(): bool
{
    return hash_equals($_SESSION['formschutz'] ?? '', (string)($_POST['formschutz'] ?? ''));
}

/**
 * Anmelden. Liefert '' bei Erfolg, sonst den Fehlertext.
 * Mit Konten: Benutzername + Passwort, nach FEHLVERSUCHE_BIS_SPERRE falschen
 * Versuchen ist das Konto SPERRE_MINUTEN gesperrt.
 */
function anmelden_versuchen(string $benutzername, string $passwort, bool $bleiben = false): string
{
    if (!konten_aktiv()) {
        $hash = einstellungen()['zugang_hash'] ?? '';
        if ($hash !== '' && password_verify($passwort, $hash)) {
            session_regenerate_id(true);
            $_SESSION['angemeldet'] = true;
            $bleiben ? bleiben_setzen(0, passwort_stand($hash)) : bleiben_loeschen();
            return '';
        }
        sleep(2); // Durchprobieren bremsen
        return 'Das Passwort stimmt nicht.';
    }

    $falsch = 'Benutzername oder Passwort stimmen nicht.';
    $z = abfrage('SELECT *, ' . BENUTZER_GESPERRT . ' FROM vv_benutzer WHERE benutzername = ?', [mb_strtolower(trim($benutzername))])[0] ?? null;
    if (!$z) {
        password_verify($passwort, password_hash('kein-konto', PASSWORD_DEFAULT)); // ähnliche Dauer wie bei echtem Konto
        sleep(2);
        return $falsch;
    }
    if ((int)$z['ist_gesperrt'] === 1) {
        sleep(2);
        return 'Zu viele falsche Versuche – dieses Konto ist bis ' . substr((string)$z['gesperrt_bis'], 11, 5)
             . ' Uhr gesperrt. Die Verwaltung kann die Sperre auch vorher aufheben.';
    }
    if (!password_verify($passwort, $z['passwort_hash'])) {
        $versuche = (int)$z['fehlversuche'] + 1;
        if ($versuche >= FEHLVERSUCHE_BIS_SPERRE) {
            abfrage('UPDATE vv_benutzer SET fehlversuche = 0, gesperrt_bis = DATE_ADD(NOW(), INTERVAL ' . SPERRE_MINUTEN . ' MINUTE) WHERE id = ?', [$z['id']]);
        } else {
            abfrage('UPDATE vv_benutzer SET fehlversuche = ? WHERE id = ?', [$versuche, $z['id']]);
        }
        sleep(2);
        return $falsch;
    }
    if ((int)$z['aktiv'] !== 1) {
        sleep(2);
        return 'Dieses Konto ist abgeschaltet. Bitte an die Verwaltung wenden.';
    }
    if (password_needs_rehash($z['passwort_hash'], PASSWORD_DEFAULT)) {
        $z['passwort_hash'] = password_hash($passwort, PASSWORD_DEFAULT);
        abfrage('UPDATE vv_benutzer SET passwort_hash = ? WHERE id = ?', [$z['passwort_hash'], $z['id']]);
    }
    abfrage('UPDATE vv_benutzer SET fehlversuche = 0, gesperrt_bis = NULL, letzte_anmeldung = NOW() WHERE id = ?', [$z['id']]);
    sitzung_fuer($z);
    $bleiben ? bleiben_setzen((int)$z['id'], passwort_stand($z['passwort_hash'])) : bleiben_loeschen();
    return '';
}

function abmelden(): void
{
    bleiben_loeschen();
    $_SESSION = [];
    session_regenerate_id(true);
}

/*
 * „Angemeldet bleiben" (seit 1.8.4, Wunsch des Nutzers: die Passwortabfrage kam
 * zu oft). Ein unterschriebenes Cookie für 30 Tage: Konto-Nr. (0 = gemeinsames
 * Passwort) | Ablauf | Fingerabdruck des Passworts. Unterschrieben mit einem
 * Schlüssel, den nur der Server kennt (DB-Passwort + Hash des Zugangspassworts
 * aus einstellungen.php) – keine neue Tabelle nötig. Ungültig wird es, sobald
 * das Passwort geändert, das Konto abgeschaltet oder (gemeinsamer Zugang)
 * Benutzerkonten eingerichtet werden. „Abmelden" löscht es.
 */
function bleiben_cookie(): string
{
    return session_name() . '_bleiben';
}

function bleiben_schluessel(): string
{
    $e = einstellungen() ?? [];
    return hash('sha256', 'vv-bleiben|' . ($e['db_passwort'] ?? '') . '|' . ($e['zugang_hash'] ?? '') . '|' . dirname(__DIR__), true);
}

function bleiben_optionen(int $ablauf): array
{
    return ['expires' => $ablauf, 'path' => '/', 'httponly' => true, 'samesite' => 'Strict',
            'secure' => !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off'];
}

function bleiben_setzen(int $id, string $stand): void
{
    $ablauf = time() + BLEIBEN_TAGE * 86400;
    $daten = $id . '|' . $ablauf . '|' . $stand;
    $wert = rtrim(strtr(base64_encode($daten), '+/', '-_'), '=') . '.' . hash_hmac('sha256', $daten, bleiben_schluessel());
    if (!headers_sent()) setcookie(bleiben_cookie(), $wert, bleiben_optionen($ablauf));
    $_COOKIE[bleiben_cookie()] = $wert;
}

function bleiben_loeschen(): void
{
    if (!isset($_COOKIE[bleiben_cookie()])) return;
    if (!headers_sent()) setcookie(bleiben_cookie(), '', bleiben_optionen(time() - 3600));
    unset($_COOKIE[bleiben_cookie()]);
}

/** Vor der Anmeldeprüfung: Sitzung abgelaufen, aber gültiges Cookie → wieder angemeldet. */
function bleiben_wiederherstellen(): void
{
    if (!empty($_SESSION['angemeldet'])) return;
    $wert = (string)($_COOKIE[bleiben_cookie()] ?? '');
    if ($wert === '') return;
    [$teil, $mac] = array_pad(explode('.', $wert, 2), 2, '');
    $daten = (string)base64_decode(strtr($teil, '-_', '+/'));
    if ($mac === '' || !hash_equals(hash_hmac('sha256', $daten, bleiben_schluessel()), $mac)) { bleiben_loeschen(); return; }
    [$id, $ablauf, $stand] = array_pad(explode('|', $daten), 3, '');
    if ((int)$ablauf < time()) { bleiben_loeschen(); return; }
    if ((int)$id === 0) {
        $hash = (string)(einstellungen()['zugang_hash'] ?? '');
        if (konten_aktiv() || $hash === '' || !hash_equals(passwort_stand($hash), $stand)) { bleiben_loeschen(); return; }
        session_regenerate_id(true);
        $_SESSION['angemeldet'] = true;
        bleiben_setzen(0, $stand); // 30 Tage ab der letzten Nutzung
        return;
    }
    $z = benutzer_laden((int)$id);
    if (!$z || (int)$z['aktiv'] !== 1 || !hash_equals(passwort_stand((string)$z['passwort_hash']), $stand)) { bleiben_loeschen(); return; }
    sitzung_fuer($z); // erneuert das Cookie
}
