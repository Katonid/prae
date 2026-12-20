<?php
/*
 * Zentrale Werte (seit 1.5.0): Preise, Vereinsdaten, E-Mail-Versand und
 * Brieftexte – alles, was sich im Lauf der Zeit ändern kann, an EINER
 * Stelle (Seite „Preise & Vereinsdaten", Tabelle vv_werte).
 *
 * Beiträge hängen am Mitgliedsstatus, Pachten an der Objektart des
 * Stellplatzes. Beide Listen stammen aus der Datenbank selbst, damit ein
 * neuer Status oder eine neue Objektart von allein auftaucht.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

/** Schlüssel-Vorsilben für die Listen, die aus der Datenbank kommen. */
const WERT_BEITRAG = 'beitrag:';   // + Mitgliedsstatus
const WERT_PACHT = 'pacht:';       // + Objektart aus tbl_stellplaetze

/**
 * Alle festen Werte: Schlüssel => [Gruppe, Beschriftung, Art, Vorgabe, Erklärung].
 * Art: geld | zahl (ganze Zahl) | text | email | lang (mehrzeilig) | passwort
 * Vereinsdaten haben bewusst KEINE Vorgabe – das Repository ist öffentlich.
 */
const WERTE = [
    'miete_schliessfach' => ['preise', 'Miete Schließfach (je Fach und Jahr)', 'geld', '12', ''],
    'miete_liegenfach' => ['preise', 'Miete Liegenfach (je Fach und Jahr)', 'geld', '12', ''],
    'miete_torsender' => ['preise', 'Miete Torsender (je Sender und Jahr)', 'geld', '12', ''],
    'strompreis' => ['preise', 'Strompreis je kWh', 'geld', '0.50', ''],
    'stundensatz' => ['preise', 'Betrag je nicht geleisteter Arbeitsstunde', 'geld', '25', 'Wird bei der Abrechnung der Arbeitsstunden verwendet (folgt).'],

    'verein_name' => ['verein', 'Name des Vereins', 'text', '', 'So steht er in Briefen und in der Lastschrift (höchstens 70 Zeichen).'],
    'verein_ruecksende' => ['verein', 'Absenderzeile über der Anschrift', 'text', '', 'Kleine Zeile über dem Adressfeld, z. B. „Verein e.V., Straße 1, 12345 Ort".'],
    'verein_briefkopf' => ['verein', 'Briefkopf (oben rechts, eine Angabe je Zeile)', 'lang', '', 'Name, Anschrift, Telefon, E-Mail, Bankverbindung, Registergericht …'],
    'verein_ort' => ['verein', 'Ort für das Briefdatum', 'text', '', 'z. B. „Witten" → „Witten, 20. Dezember 2026". Leer lassen für nur das Datum.'],
    'verein_iban' => ['verein', 'IBAN des Vereinskontos', 'text', '', 'Auf dieses Konto gehen die Lastschriften.'],
    'verein_bic' => ['verein', 'BIC des Vereinskontos', 'text', '', ''],
    'glaeubiger_id' => ['verein', 'Gläubiger-Identifikationsnummer', 'text', '', 'Beginnt mit DE und enthält „ZZZ", steht auf jedem SEPA-Mandat.'],
    'kassenwart_name' => ['verein', 'Unterschrift: Name', 'text', '', 'z. B. der Name des Kassenwarts.'],
    'kassenwart_rolle' => ['verein', 'Unterschrift: Aufgabe', 'text', 'Kassenwart', ''],

    'absender_adresse' => ['versand', 'Absender-Adresse', 'email', 'kasse@sun-witten.de', 'Von dieser Adresse kommen die E-Mails.'],
    'absender_name' => ['versand', 'Absender-Name', 'text', '', 'Steht im Postfach der Mitglieder als Absender, z. B. „Kasse SuN Witten".'],
    'smtp_server' => ['versand', 'Postausgangsserver', 'text', 'smtp.ionos.de', 'Bei IONOS: smtp.ionos.de'],
    'smtp_port' => ['versand', 'Anschluss (Port)', 'zahl', '587', '587 (STARTTLS) oder 465 (SSL) – IONOS kann beides.'],
    'smtp_benutzer' => ['versand', 'Benutzername', 'text', 'kasse@sun-witten.de', 'Bei IONOS die vollständige E-Mail-Adresse.'],
    'smtp_passwort' => ['versand', 'Passwort des Postfachs', 'passwort', '', 'Wird nur gespeichert, nie wieder angezeigt.'],
    'testadresse' => ['versand', 'Adresse für Probe-E-Mails', 'email', '', 'Hierhin gehen alle Probe-Mails, bevor echt verschickt wird.'],

    'beitrag_betreff' => ['beitraege', 'Betreff des Briefs', 'text',
        'Abbuchung des Mitgliedsbeitrags sowie der Mieten für Fächer und Torsender', ''],
    'beitrag_anrede' => ['beitraege', 'Anrede', 'text', 'Liebe Freundinnen und Freunde,', ''],
    'beitrag_text' => ['beitraege', 'Text vor den Beträgen', 'lang',
        "die Jahresbeiträge für das Jahr {jahr} werden fällig. Zugleich werden die Mieten für Schließfächer, Liegenfächer und Torsender eingezogen. Bitte stellt sicher, dass das angegebene Konto ausreichend gedeckt ist. Bei Unstimmigkeiten bitte nicht zurück buchen lassen, sondern Kontakt mit dem Kassenwart aufnehmen. Das spart unnötige Kosten.", ''],
    'beitrag_lastschrift' => ['beitraege', 'Text nach den Beträgen (mit Lastschrift)', 'lang',
        'Die Summe wird am {abbuchung} abgebucht, bezugnehmend auf die Mandatsreferenz {mandat}.', ''],
    'beitrag_ueberweisung' => ['beitraege', 'Text nach den Beträgen (ohne Lastschrift-Mandat)', 'lang',
        'Uns liegt kein SEPA-Lastschriftmandat vor. Bitte überweist die Summe bis zum {abbuchung} auf das Konto des Vereins, IBAN {vereins_iban}, mit dem Verwendungszweck „Mitgliedsbeitrag {jahr}, Nr. {mitgliedsnr}".', ''],
    'beitrag_gruss' => ['beitraege', 'Gruß', 'text', 'Mit freundlichen Grüßen', ''],
    'beitrag_mail_betreff' => ['beitraege', 'E-Mail: Betreff', 'text', 'Beitragsabrechnung {jahr}', ''],
    'beitrag_mail_text' => ['beitraege', 'E-Mail: Text', 'lang',
        "Hallo {vorname} {name},\n\nim Anhang findest du die Beitragsabrechnung für {jahr}. Die Summe von {summe} wird am {abbuchung} abgebucht.\n\nMit freundlichen Grüßen\n{unterschrift}", ''],
    'beitrag_mail_ueberweisung' => ['beitraege', 'E-Mail: Text (ohne Lastschrift-Mandat)', 'lang',
        "Hallo {vorname} {name},\n\nim Anhang findest du die Beitragsabrechnung für {jahr}. Uns liegt kein Lastschriftmandat vor – bitte überweise die Summe von {summe} bis zum {abbuchung}. Die Kontoverbindung steht im Brief.\n\nMit freundlichen Grüßen\n{unterschrift}", ''],
    'beitrag_verwendung' => ['beitraege', 'Verwendungszweck der Lastschrift', 'text',
        'Mitgliedsbeitrag {jahr} Gläubiger-ID {glaeubiger_id} Mandatsreferenz {mandat}', 'Höchstens 140 Zeichen.'],
];

const WERTE_GRUPPEN = [
    'preise' => 'Preise',
    'verein' => 'Vereinsdaten für Briefe und Lastschrift',
    'versand' => 'E-Mail-Versand (IONOS)',
    'beitraege' => 'Texte der Beitragsabrechnung',
];

const PLATZHALTER_HILFE = '{jahr}, {abbuchung}, {mandat}, {mitgliedsnr}, {vorname}, {name}, {summe}, {vereins_iban}, {glaeubiger_id}, {unterschrift}';

function werte_tabelle_sql(): string
{
    $d = einstellungen()['db_name'] ?? 'kermel';
    return "CREATE TABLE IF NOT EXISTS $d.vv_werte (\n"
         . "  schluessel VARCHAR(150) NOT NULL PRIMARY KEY,\n"
         . "  wert TEXT NOT NULL,\n"
         . "  geaendert DATETIME NOT NULL\n"
         . ") ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;";
}

/** Gespeicherte Werte; null = Tabelle fehlt noch. */
function werte_gespeichert(bool $neu = false): ?array
{
    static $werte = false;
    if ($werte === false || $neu) {
        $zeilen = abfrage_still('SELECT schluessel, wert FROM vv_werte');
        if ($zeilen === null) { $werte = null; return null; }
        $werte = [];
        foreach ($zeilen as $z) $werte[(string)$z['schluessel']] = (string)$z['wert'];
    }
    return $werte;
}

/** Ein Wert: gespeichert, sonst die Vorgabe aus WERTE, sonst ''. */
function wert(string $schluessel): string
{
    $g = werte_gespeichert() ?? [];
    if (array_key_exists($schluessel, $g)) return $g[$schluessel];
    return (string)(WERTE[$schluessel][3] ?? '');
}

/** Geldbetrag als Zahl; null = nicht eingetragen. */
function wert_geld(string $schluessel): ?float
{
    $w = trim(wert($schluessel));
    return $w === '' ? null : (float)$w;
}

function wert_setzen(string $schluessel, string $wert): void
{
    abfrage('INSERT INTO vv_werte (schluessel, wert, geaendert) VALUES (?, ?, NOW())
             ON DUPLICATE KEY UPDATE wert = VALUES(wert), geaendert = NOW()', [$schluessel, $wert]);
}

/** Alle Mitgliedsstatus, die es in der Datenbank gibt (ohne leere). */
function alle_status(): array
{
    $liste = [];
    foreach (abfrage('SELECT DISTINCT status FROM tbl_mitglieder') as $z) {
        $s = trim((string)$z['status']);
        if ($s !== '') $liste[] = $s;
    }
    // Status, für die schon ein Beitrag gespeichert ist, auch dann zeigen, wenn gerade niemand ihn hat
    foreach (array_keys(werte_gespeichert() ?? []) as $k) {
        if (str_starts_with($k, WERT_BEITRAG)) $liste[] = substr($k, strlen(WERT_BEITRAG));
    }
    $liste = array_values(array_unique($liste));
    sort($liste, SORT_STRING | SORT_FLAG_CASE);
    return $liste;
}

function alle_objektarten(): array
{
    $liste = [];
    foreach (abfrage_still('SELECT DISTINCT objekt FROM tbl_stellplaetze') ?? [] as $z) {
        $s = trim((string)$z['objekt']);
        if ($s !== '') $liste[] = $s;
    }
    sort($liste, SORT_STRING | SORT_FLAG_CASE);
    return $liste;
}

/** Jahresbeitrag für einen Status; null = Status wird nicht abgerechnet. */
function beitrag_fuer(string $status): ?float
{
    return wert_geld(WERT_BEITRAG . trim($status));
}

/** Platzhalter {name} im Text ersetzen. */
function text_fuellen(string $text, array $werte): string
{
    return preg_replace_callback('/\{([a-z_]+)\}/', fn($m) => array_key_exists($m[1], $werte) ? (string)$werte[$m[1]] : $m[0], $text);
}

/** Gläubiger-ID prüfen (Prüfziffer wie bei der IBAN, Geschäftsbereich zählt nicht mit). */
function glaeubiger_id_gueltig(string $id): bool
{
    $id = strtoupper(preg_replace('/\s+/', '', $id));
    if (!preg_match('/^([A-Z]{2})(\d{2})[A-Z0-9]{3}([A-Z0-9]{1,28})$/', $id, $t)) return false;
    $ziffern = preg_replace_callback('/[A-Z]/', fn($m) => (string)(ord($m[0]) - 55), $t[3] . $t[1] . $t[2]);
    $rest = 0;
    foreach (str_split($ziffern, 7) as $teil) $rest = (int)(($rest . $teil) % 97);
    return $rest === 1;
}

/** Datum ausgeschrieben: „20. Dezember 2026". */
function datum_lang($wert): string
{
    $d = als_datum($wert);
    if (!$d) return '';
    $monate = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];
    return $d->format('j') . '. ' . $monate[(int)$d->format('n') - 1] . ' ' . $d->format('Y');
}
