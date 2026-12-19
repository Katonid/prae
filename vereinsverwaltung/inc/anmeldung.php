<?php
/* Anmeldung mit einem gemeinsamen Zugangspasswort. */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

const SITZUNG_DAUER = 4 * 3600; // nach 4 Stunden ohne Klick abmelden

function sitzung_starten(): void
{
    if (session_status() === PHP_SESSION_ACTIVE) return;
    session_name('vereinsverwaltung');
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
    return !empty($_SESSION['angemeldet']);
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

function anmelden_versuchen(string $passwort): bool
{
    $hash = einstellungen()['zugang_hash'] ?? '';
    if ($hash !== '' && password_verify($passwort, $hash)) {
        session_regenerate_id(true);
        $_SESSION['angemeldet'] = true;
        return true;
    }
    sleep(2); // Durchprobieren bremsen
    return false;
}

function abmelden(): void
{
    $_SESSION = [];
    session_regenerate_id(true);
}
