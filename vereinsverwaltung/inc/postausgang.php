<?php
/*
 * E-Mails über einen Postausgangsserver (SMTP) verschicken – z. B. IONOS.
 * Eigene kleine Umsetzung statt PHPs mail(): mail() kann sich nicht beim
 * Postfach anmelden und ist auf dem Vereinsrechner meist nicht eingerichtet.
 *
 * Port 465: verschlüsselt von Anfang an (SSL). Port 587: STARTTLS.
 * Unverschlüsselt wird nie angemeldet (Ausnahme nur für den Test im
 * Container: Server „127.0.0.1").
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

final class PostFehler extends RuntimeException {}

final class Postausgang
{
    /** @var resource|null */
    private $verbindung = null;

    public function __construct(
        private string $server,
        private int $port,
        private string $benutzer,
        private string $passwort,
    ) {}

    public static function ausWerten(): self
    {
        foreach (['smtp_server', 'smtp_benutzer', 'smtp_passwort', 'absender_adresse'] as $k) {
            if (trim(wert($k)) === '') {
                throw new PostFehler('Der E-Mail-Versand ist noch nicht eingerichtet: „' . WERTE[$k][1] . '" fehlt (Seite „Preise & Vereinsdaten").');
            }
        }
        return new self(trim(wert('smtp_server')), (int)(wert('smtp_port') ?: 587), trim(wert('smtp_benutzer')), wert('smtp_passwort'));
    }

    private function nurTest(): bool
    {
        return in_array($this->server, ['127.0.0.1', 'localhost'], true);
    }

    public function verbinden(): void
    {
        if ($this->verbindung) return;
        if (!extension_loaded('openssl')) {
            throw new PostFehler('Für den verschlüsselten Versand fehlt in PHP die Erweiterung „openssl". DiskStation: Web Station → '
                . 'Skriptsprachen-Einstellungen → PHP-Profil bearbeiten → Erweiterungen → „openssl" anhaken → Speichern.');
        }
        $ssl = $this->port === 465;
        $kontext = stream_context_create(['ssl' => ['verify_peer' => true, 'verify_peer_name' => true, 'peer_name' => $this->server]]);
        $ziel = ($ssl ? 'ssl://' : 'tcp://') . $this->server . ':' . $this->port;
        $v = @stream_socket_client($ziel, $nr, $text, 20, STREAM_CLIENT_CONNECT, $kontext);
        if (!$v) {
            throw new PostFehler('Der Postausgangsserver ' . $this->server . ':' . $this->port . ' ist nicht erreichbar (' . trim((string)$text) . '). Darf der Vereinsrechner ins Internet?');
        }
        stream_set_timeout($v, 30);
        $this->verbindung = $v;
        $this->erwarten(220);
        $antwort = $this->befehl('EHLO ' . $this->eigenerName(), 250);

        if (!$ssl) {
            if (stripos($antwort, 'STARTTLS') !== false) {
                $this->befehl('STARTTLS', 220);
                $methode = STREAM_CRYPTO_METHOD_TLSv1_2_CLIENT | (defined('STREAM_CRYPTO_METHOD_TLSv1_3_CLIENT') ? STREAM_CRYPTO_METHOD_TLSv1_3_CLIENT : 0);
                if (!@stream_socket_enable_crypto($v, true, $methode)) {
                    throw new PostFehler('Die verschlüsselte Verbindung zum Postausgangsserver kam nicht zustande.');
                }
                $this->befehl('EHLO ' . $this->eigenerName(), 250);
            } elseif (!$this->nurTest()) {
                throw new PostFehler('Der Server bietet keine Verschlüsselung an – das Passwort wird so nicht verschickt.');
            }
        }
        try {
            $this->befehl('AUTH LOGIN', 334);
            $this->befehl(base64_encode($this->benutzer), 334);
            $this->befehl(base64_encode($this->passwort), 235, true);
        } catch (PostFehler $f) {
            throw new PostFehler('Das Postfach lehnt Benutzername oder Passwort ab. Bitte unter „Preise & Vereinsdaten" prüfen. (' . $f->getMessage() . ')');
        }
    }

    /**
     * Eine Nachricht verschicken.
     * @param array<array{0:string,1:string}> $anhaenge [Dateiname, Inhalt]
     * @param array{name?:string,antwort_an?:string} $optionen eigener Absendername, Antwort-Adresse (Rundmail)
     */
    public function senden(string $an, string $betreff, string $text, array $anhaenge = [], array $optionen = []): void
    {
        if (!filter_var($an, FILTER_VALIDATE_EMAIL)) throw new PostFehler('Keine gültige E-Mail-Adresse: ' . $an);
        $this->verbinden();
        $von = trim(wert('absender_adresse'));
        $this->befehl('MAIL FROM:<' . $von . '>', 250);
        $this->befehl('RCPT TO:<' . $an . '>', [250, 251]);
        $this->befehl('DATA', 354);
        $vonName = trim((string)($optionen['name'] ?? '')) ?: trim(wert('absender_name'));
        $nachricht = self::nachricht($von, $vonName, $an, $betreff, $text, $anhaenge, trim((string)($optionen['antwort_an'] ?? '')));
        // Zeilen, die mit einem Punkt beginnen, verdoppeln (sonst hält der Server sie für das Ende)
        $nachricht = preg_replace('/^\./m', '..', $nachricht);
        fwrite($this->verbindung, $nachricht . "\r\n.\r\n");
        $this->erwarten(250);
    }

    public function trennen(): void
    {
        if ($this->verbindung) {
            @fwrite($this->verbindung, "QUIT\r\n");
            @fclose($this->verbindung);
            $this->verbindung = null;
        }
    }

    public function __destruct()
    {
        $this->trennen();
    }

    /** Fertige Nachricht (Kopf + Inhalt) im MIME-Format. */
    public static function nachricht(string $von, string $vonName, string $an, string $betreff, string $text, array $anhaenge, string $antwortAn = ''): string
    {
        $grenze = 'vv-' . bin2hex(random_bytes(12));
        $domain = substr(strrchr($von, '@') ?: '@verein.invalid', 1);
        $kopf = [
            'Date: ' . date('r'),
            'From: ' . ($vonName !== '' ? self::kopfText($vonName) . ' ' : '') . '<' . $von . '>',
            'To: <' . $an . '>',
            'Subject: ' . self::kopfText($betreff),
            'Message-ID: <' . bin2hex(random_bytes(16)) . '@' . $domain . '>',
            'MIME-Version: 1.0',
        ];
        if ($antwortAn !== '' && filter_var($antwortAn, FILTER_VALIDATE_EMAIL)) $kopf[] = 'Reply-To: <' . $antwortAn . '>';
        $textTeil = "Content-Type: text/plain; charset=UTF-8\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\n"
            . quoted_printable_encode(str_replace("\n", "\r\n", str_replace(["\r\n", "\r"], "\n", $text)));
        $textTeil = preg_replace("/(?<!\r)\n/", "\r\n", $textTeil);
        if (!$anhaenge) {
            return implode("\r\n", $kopf) . "\r\n" . $textTeil;
        }
        $kopf[] = 'Content-Type: multipart/mixed; boundary="' . $grenze . '"';
        $teile = implode("\r\n", $kopf) . "\r\n\r\nDies ist eine Nachricht im MIME-Format.\r\n\r\n--" . $grenze . "\r\n" . $textTeil . "\r\n";
        foreach ($anhaenge as [$name, $inhalt]) {
            $name = strtr($name, ['ä' => 'ae', 'ö' => 'oe', 'ü' => 'ue', 'Ä' => 'Ae', 'Ö' => 'Oe', 'Ü' => 'Ue', 'ß' => 'ss', ' ' => '_']);
            $name = preg_replace('/[^A-Za-z0-9._-]/', '_', $name);
            $teile .= '--' . $grenze . "\r\n"
                . 'Content-Type: ' . self::dateiart($name) . '; name="' . $name . "\"\r\n"
                . "Content-Transfer-Encoding: base64\r\n"
                . 'Content-Disposition: attachment; filename="' . $name . "\"\r\n\r\n"
                . rtrim(chunk_split(base64_encode($inhalt), 76, "\r\n")) . "\r\n";
        }
        return $teile . '--' . $grenze . '--';
    }

    /** Art eines Anhangs nach der Endung (ohne fileinfo – die Erweiterung ist nicht überall da). */
    public static function dateiart(string $name): string
    {
        return [
            'pdf' => 'application/pdf', 'jpg' => 'image/jpeg', 'jpeg' => 'image/jpeg', 'png' => 'image/png',
            'txt' => 'text/plain', 'csv' => 'text/csv',
            'doc' => 'application/msword', 'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
            'xls' => 'application/vnd.ms-excel', 'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            'odt' => 'application/vnd.oasis.opendocument.text', 'ods' => 'application/vnd.oasis.opendocument.spreadsheet',
        ][strtolower(pathinfo($name, PATHINFO_EXTENSION))] ?? 'application/octet-stream';
    }

    /** Umlaute im Kopf (Betreff, Name) nach RFC 2047. */
    private static function kopfText(string $s): string
    {
        $s = str_replace(["\r", "\n"], ' ', $s);
        if (!preg_match('/[^\x20-\x7E]/', $s)) {
            return preg_match('/[(),:;<>@"\[\]\\\\]/', $s) ? '"' . addcslashes($s, '"\\') . '"' : $s;
        }
        return mb_encode_mimeheader($s, 'UTF-8', 'B', "\r\n");
    }

    private function eigenerName(): string
    {
        $n = (string)($_SERVER['SERVER_NAME'] ?? '');
        return preg_match('/^[A-Za-z0-9.-]+$/', $n) && str_contains($n, '.') ? $n : 'localhost';
    }

    /** @param int|int[] $codes */
    private function befehl(string $zeile, int|array $codes, bool $geheim = false): string
    {
        fwrite($this->verbindung, $zeile . "\r\n");
        return $this->erwarten($codes, $geheim ? '' : $zeile);
    }

    /** @param int|int[] $codes */
    private function erwarten(int|array $codes, string $befehl = ''): string
    {
        $antwort = '';
        while (($zeile = fgets($this->verbindung, 1024)) !== false) {
            $antwort .= $zeile;
            if (strlen($zeile) < 4 || $zeile[3] === ' ') break;
        }
        $code = (int)substr($antwort, 0, 3);
        if (!in_array($code, (array)$codes, true)) {
            $meta = stream_get_meta_data($this->verbindung);
            $grund = $antwort === '' ? ($meta['timed_out'] ? 'keine Antwort' : 'Verbindung getrennt') : trim($antwort);
            throw new PostFehler('Server: ' . $grund . ($befehl !== '' && !str_starts_with($befehl, 'AUTH') ? ' (bei „' . strtok($befehl, ':') . '")' : ''));
        }
        return $antwort;
    }
}
