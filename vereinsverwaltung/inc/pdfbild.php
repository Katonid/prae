<?php
/*
 * FPDF mit Bildern aus der Datenbank (seit 1.6.0): Logo und Unterschrift
 * liegen in vv_werte als „jpg;BASE64" bzw. „png;BASE64". FPDF selbst liest
 * Bilder nur aus Dateien – die App darf aber nichts in ihren Ordner
 * schreiben (Lehre 1.1.1). Deshalb werden die Bilddaten hier direkt
 * zerlegt: JPEG mit getimagesizefromstring(), PNG über einen Datenstrom
 * im Speicher (php://memory, keine Erweiterung nötig).
 * Wird erst von pdf_laden() eingebunden, nachdem fpdf.php geladen ist.
 */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

final class VereinsPdf extends FPDF
{
    /**
     * Bild aus einem gespeicherten Wert setzen. Breite in mm; Höhe ergibt
     * sich aus dem Seitenverhältnis, höchstens $hoechstensHoch mm.
     * Liefert die tatsächliche Höhe (0, wenn kein Bild gespeichert ist).
     */
    public function bild(string $gespeichert, float $x, float $y, float $breite, float $hoechstensHoch = 0): float
    {
        $info = $this->bildInfo($gespeichert);
        if (!$info) return 0.0;
        [$schluessel, $w, $h] = $info;
        $hoch = $breite * $h / $w;
        if ($hoechstensHoch > 0 && $hoch > $hoechstensHoch) {
            $hoch = $hoechstensHoch;
            $breite = $hoch * $w / $h;
        }
        $this->Image($schluessel, $x, $y, $breite, $hoch);
        return $hoch;
    }

    /** Breite der Zeichnung in mm, wenn sie an $hoechstensHoch angepasst wird (für die Ausrichtung rechts). */
    public function bildBreite(string $gespeichert, float $breite, float $hoechstensHoch): float
    {
        $info = $this->bildInfo($gespeichert);
        if (!$info) return 0.0;
        [, $w, $h] = $info;
        return ($hoechstensHoch > 0 && $breite * $h / $w > $hoechstensHoch) ? $hoechstensHoch * $w / $h : $breite;
    }

    /** @return array{0:string,1:int,2:int}|null Schlüssel im Bildspeicher von FPDF, Breite, Höhe in Pixeln */
    private function bildInfo(string $gespeichert): ?array
    {
        [$typ, $daten] = bild_zerlegen($gespeichert);
        if ($daten === '') return null;
        $schluessel = 'vv-bild-' . md5($daten);
        if (!isset($this->images[$schluessel])) {
            $info = $typ === 'png' ? $this->pngAusDaten($daten) : $this->jpgAusDaten($daten);
            $info['i'] = count($this->images) + 1;
            $this->images[$schluessel] = $info;
        }
        return [$schluessel, (int)$this->images[$schluessel]['w'], (int)$this->images[$schluessel]['h']];
    }

    private function jpgAusDaten(string $daten): array
    {
        $a = @getimagesizefromstring($daten);
        if (!$a || $a[2] !== IMAGETYPE_JPEG) $this->Error('Das Bild ist kein lesbares JPEG.');
        $farben = !isset($a['channels']) || $a['channels'] == 3 ? 'DeviceRGB' : ($a['channels'] == 4 ? 'DeviceCMYK' : 'DeviceGray');
        return ['w' => $a[0], 'h' => $a[1], 'cs' => $farben, 'bpc' => $a['bits'] ?? 8, 'f' => 'DCTDecode', 'data' => $daten];
    }

    private function pngAusDaten(string $daten): array
    {
        $f = fopen('php://memory', 'r+b');
        fwrite($f, $daten);
        rewind($f);
        try {
            return $this->_parsepngstream($f, 'Bild');
        } finally {
            fclose($f);
        }
    }
}
