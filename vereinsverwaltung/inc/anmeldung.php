<?php
/* Anmeldung: eigene Konten (inc/benutzer.php) oder – solange es keine gibt – gemeinsames Zugangspasswort. */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

const SITZUNG_DAUER = 4 * 3600; // nach 4 Stunden ohne Klick abmelden

function sitzung_starten(): void
{
    if (session_status() === PHP_SESSION_ACTIVE) return;
    // Eigener Cookie-Name je Installation (Ordner): Liegen zwei Kopien auf
    // demselben Server (z. B. „vereinsdemo" neben der echten), teilten sie
    // sich sonst die Anmeldung – wer in der einen angemeldet war, war es
    // ohne Passwort auch in der anderen (gefunden 1.8.1).
    session_name('vv_' . substr(sha1(dirname(__DIR__)), 0, 12));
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
function anmelden_versuchen(string $benutzername, string $passwort): string
{
    if (!konten_aktiv()) {
        $hash = einstellungen()['zugang_hash'] ?? '';
        if ($hash !== '' && password_verify($passwort, $hash)) {
            session_regenerate_id(true);
            $_SESSION['angemeldet'] = true;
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
    return '';
}

function abmelden(): void
{
    $_SESSION = [];
    session_regenerate_id(true);
}
