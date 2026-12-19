<?php
/* Benutzerkonten anlegen und verwalten (Recht „benutzer" = Rolle Verwaltung). */
declare(strict_types=1);
if (!defined('VV')) { http_response_code(403); exit; }

if (benutzer_anzahl() === null) {
    echo listenkopf('Benutzer');
    echo '<div class="hinweis"><p><b>Damit jedes Vorstandsmitglied ein eigenes Konto bekommt, fehlt noch eine Tabelle in der Datenbank.</b></p>'
       . '<p>In phpMyAdmin auf der Startseite den Reiter „SQL" öffnen, diesen Text einfügen, auf „OK" tippen und diese Seite neu laden:</p>'
       . '<pre class="code">' . e(benutzer_tabelle_sql()) . '</pre>'
       . '<p class="leise">Bis dahin gilt weiter das gemeinsame Zugangspasswort.</p></div>';
    return;
}

$ersterStart = !konten_aktiv();
$ich = aktueller_benutzer();
$id = (int)($_GET['id'] ?? 0);
$konto = $id ? benutzer_laden($id) : null;
if ($id && !$konto) {
    echo hinweis('Dieses Konto gibt es nicht.', 'fehler');
    return;
}
$rollenAuswahl = array_map(fn($r) => $r[0], ROLLEN);
$fehler = [];
$werte = ['anzeigename' => '', 'benutzername' => '', 'rolle' => 'ansehen'];
$GLOBALS['protokoll_link'] = ['seite' => 'benutzer'];

if (speichern_angefragt()) {
    $aktion = (string)($_POST['aktion'] ?? '');
    try {
        /* ---- neues Konto ---- */
        if ($aktion === 'anlegen') {
            $werte = ['anzeigename' => eingabe('anzeigename'), 'benutzername' => mb_strtolower(eingabe('benutzername')),
                      'rolle' => $ersterStart ? 'verwaltung' : eingabe('rolle')];
            if ($werte['anzeigename'] === '') $fehler[] = 'Bitte den Namen angeben, z. B. „Petra Muster (Kassenwartin)".';
            if (mb_strlen($werte['anzeigename']) > 100) $fehler[] = 'Der Name ist zu lang.';
            if (!preg_match('/^[a-z0-9._-]{2,30}$/', $werte['benutzername'])) {
                $fehler[] = 'Der Benutzername darf nur Kleinbuchstaben ohne Umlaute, Ziffern, Punkt, Binde- und Unterstrich enthalten (2 bis 30 Zeichen), z. B. „petra.muster".';
            }
            if (!isset(ROLLEN[$werte['rolle']])) $fehler[] = 'Bitte eine Rolle wählen.';
            $passwort = (string)($_POST['passwort'] ?? '');
            $fehlerPw = passwort_fehler($passwort, $ersterStart ? (string)($_POST['passwort2'] ?? '') : $passwort, $werte['benutzername']);
            if ($fehlerPw) $fehler[] = $fehlerPw;
            if (!$fehler) {
                ausfuehren('INSERT INTO vv_benutzer (benutzername, anzeigename, rolle, passwort_hash, passwort_neu, angelegt, letzte_anmeldung)
                            VALUES (?, ?, ?, ?, ?, NOW(), ' . ($ersterStart ? 'NOW()' : 'NULL') . ')',
                    [$werte['benutzername'], $werte['anzeigename'], $werte['rolle'],
                     password_hash($passwort, PASSWORD_DEFAULT), $ersterStart ? 0 : 1]);
                $neuId = (int)db()->insert_id;
                protokollieren('angelegt', 'vv_benutzer', 'Benutzerkonto ' . $werte['benutzername'], [],
                    ['benutzername' => $werte['benutzername'], 'anzeigename' => $werte['anzeigename'], 'rolle' => rolle_name($werte['rolle'])]);
                if ($ersterStart) {
                    sitzung_fuer(benutzer_laden($neuId));
                    meldung('Dein Konto ist angelegt und du bist damit angemeldet. Das gemeinsame Passwort gilt ab jetzt nicht mehr – '
                          . 'lege nun für die anderen Vorstandsmitglieder eigene Konten an.');
                } else {
                    $_SESSION['startpasswort'] = ['name' => $werte['anzeigename'], 'benutzername' => $werte['benutzername'], 'passwort' => $passwort];
                }
                weiter(['seite' => 'benutzer']);
            }
        }

        /* ---- Konto ändern ---- */
        if ($aktion === 'aendern' && $konto) {
            $neu = ['anzeigename' => eingabe('anzeigename'), 'rolle' => eingabe('rolle'), 'aktiv' => !empty($_POST['aktiv']) ? 1 : 0];
            if ($neu['anzeigename'] === '' || mb_strlen($neu['anzeigename']) > 100) $fehler[] = 'Bitte einen Namen angeben (höchstens 100 Zeichen).';
            if (!isset(ROLLEN[$neu['rolle']])) $fehler[] = 'Bitte eine Rolle wählen.';
            $warVerwaltung = $konto['rolle'] === 'verwaltung' && (int)$konto['aktiv'] === 1;
            if ($warVerwaltung && ($neu['rolle'] !== 'verwaltung' || !$neu['aktiv']) && verwaltungs_konten() <= 1) {
                $fehler[] = 'Das ist das letzte Konto mit der Rolle „Verwaltung". Lege zuerst ein zweites an – sonst könnte niemand mehr Konten verwalten.';
            }
            if ((int)$konto['id'] === (int)$ich['id'] && !$neu['aktiv']) $fehler[] = 'Das eigene Konto kann man nicht abschalten.';
            if (!$fehler) {
                $n = zeile_aendern('vv_benutzer', ['id' => $konto['id']], $konto, $neu, 'Benutzerkonto ' . $konto['benutzername']);
                meldung($n ? 'Gespeichert.' : 'Es war nichts geändert.');
                weiter(['seite' => 'benutzer']);
            }
            $konto = array_merge($konto, $neu);
        }

        /* ---- neues Startpasswort ---- */
        if ($aktion === 'passwort' && $konto) {
            $passwort = (string)($_POST['passwort'] ?? '');
            $fehlerPw = passwort_fehler($passwort, $passwort, $konto['benutzername']);
            if ($fehlerPw) {
                $fehler[] = $fehlerPw;
            } else {
                ausfuehren('UPDATE vv_benutzer SET passwort_hash = ?, passwort_neu = 1, fehlversuche = 0, gesperrt_bis = NULL WHERE id = ?',
                    [password_hash($passwort, PASSWORD_DEFAULT), $konto['id']]);
                protokollieren('geändert', 'vv_benutzer', 'Benutzerkonto ' . $konto['benutzername'], ['passwort' => '(bisheriges)'], ['passwort' => 'neues Startpasswort vergeben']);
                if ((int)$konto['id'] === (int)$ich['id']) {
                    sitzung_fuer(benutzer_laden((int)$konto['id']));
                }
                $_SESSION['startpasswort'] = ['name' => $konto['anzeigename'], 'benutzername' => $konto['benutzername'], 'passwort' => $passwort];
                weiter(['seite' => 'benutzer']);
            }
        }

        /* ---- Sperre aufheben ---- */
        if ($aktion === 'entsperren' && $konto) {
            ausfuehren('UPDATE vv_benutzer SET fehlversuche = 0, gesperrt_bis = NULL WHERE id = ?', [$konto['id']]);
            protokollieren('geändert', 'vv_benutzer', 'Benutzerkonto ' . $konto['benutzername'], ['sperre' => 'gesperrt'], ['sperre' => 'aufgehoben']);
            meldung('Die Sperre für ' . $konto['anzeigename'] . ' ist aufgehoben.');
            weiter(['seite' => 'benutzer']);
        }
    } catch (mysqli_sql_exception $f) {
        $fehler[] = $f->getCode() === 1062 ? 'Diesen Benutzernamen gibt es schon.' : schreibfehler_text($f);
    }
}

$fehlerHtml = $fehler ? '<div class="hinweis fehler"><ul><li>' . implode('</li><li>', array_map(
    fn($t) => str_contains($t, '<pre') ? $t : e($t), $fehler)) . '</li></ul></div>' : '';

/* ================= Anzeige ================= */

if ($ersterStart):
    echo listenkopf('Eigene Benutzerkonten einrichten');
    echo $fehlerHtml; ?>
<div class="karte">
  <p>Bisher melden sich alle mit demselben Passwort an. Ab jetzt bekommt jedes Vorstandsmitglied ein <b>eigenes Konto</b>
    mit eigenem Passwort und einer Rolle, die festlegt, was es sehen und ändern darf. Im Änderungsprotokoll steht dann auch, wer etwas geändert hat.</p>
  <p><b>Schritt 1: dein eigenes Konto.</b> Es bekommt die Rolle „Verwaltung". Sobald es angelegt ist, gilt das gemeinsame Passwort nicht mehr.</p>
</div>
<form method="post" class="karte bearbeiten">
  <?= formschutz_feld() ?><input type="hidden" name="aktion" value="anlegen">
  <h2>Mein Konto</h2>
  <div class="zweispaltig">
    <?= feld('anzeigename', 'Dein Name (wird angezeigt)', $werte['anzeigename'], 100, 'text', 'required') ?>
    <?= feld('benutzername', 'Benutzername zum Anmelden', $werte['benutzername'], 30, 'text', 'required autocapitalize="none" autocorrect="off" spellcheck="false" autocomplete="username" placeholder="z. B. petra.muster"') ?>
    <?= feld('passwort', 'Passwort (mindestens ' . PASSWORT_MINDESTLAENGE . ' Zeichen)', '', 200, 'password', 'required autocomplete="new-password"') ?>
    <?= feld('passwort2', 'Passwort wiederholen', '', 200, 'password', 'required autocomplete="new-password"') ?>
  </div>
  <p class="aktionen"><button class="knopf">Konto anlegen</button></p>
</form>
<?php
    return;
endif;

// Startpasswort einmalig anzeigen
if (!empty($_SESSION['startpasswort'])):
    $sp = $_SESSION['startpasswort'];
    unset($_SESSION['startpasswort']); ?>
<div class="hinweis ok">
  <p><b>Startpasswort für <?= e($sp['name']) ?></b> (Benutzername <b><?= e($sp['benutzername']) ?></b>):</p>
  <p class="startpasswort"><?= e($sp['passwort']) ?></p>
  <p>Bitte persönlich oder am Telefon weitergeben – nicht in einer Gruppe. Bei der ersten Anmeldung muss ein eigenes Passwort gewählt werden.
    <b>Dieses Startpasswort wird nur jetzt angezeigt.</b></p>
</div>
<?php endif;

/* ---- ein Konto bearbeiten ---- */
if ($konto):
    $gesperrt = (int)$konto['ist_gesperrt'] === 1;
    echo listenkopf('Konto ' . $konto['anzeigename'], '<a href="' . e(url(['seite' => 'benutzer'])) . '">← alle Konten</a>');
    echo $fehlerHtml; ?>
<form method="post" class="karte bearbeiten">
  <?= formschutz_feld() ?><input type="hidden" name="aktion" value="aendern">
  <div class="zweispaltig">
    <?= feld('anzeigename', 'Name', $konto['anzeigename'], 100, 'text', 'required') ?>
    <label>Benutzername<input type="text" value="<?= e($konto['benutzername']) ?>" disabled></label>
    <?= auswahl('rolle', 'Rolle', $konto['rolle'], $rollenAuswahl) ?>
    <label class="schalter"><input type="checkbox" name="aktiv" value="1"<?= (int)$konto['aktiv'] ? ' checked' : '' ?>> Konto eingeschaltet</label>
    <p class="leise">Abgeschaltet = keine Anmeldung mehr möglich, angemeldete Geräte werden sofort abgemeldet.</p>
  </div>
  <p class="aktionen"><button class="knopf">Speichern</button></p>
</form>

<form method="post" class="karte bearbeiten">
  <?= formschutz_feld() ?><input type="hidden" name="aktion" value="passwort">
  <h2>Passwort vergessen?</h2>
  <p class="leise">Vergibt ein neues Startpasswort. Das alte gilt sofort nicht mehr, angemeldete Geräte werden abgemeldet.</p>
  <div class="zweispaltig"><?= feld('passwort', 'Neues Startpasswort', passwort_vorschlag(), 200, 'text', 'required autocomplete="off"') ?></div>
  <p class="aktionen"><button class="knopf leicht">Neues Startpasswort vergeben</button></p>
</form>

<?php if ($gesperrt): ?>
<form method="post" class="karte bearbeiten">
  <?= formschutz_feld() ?><input type="hidden" name="aktion" value="entsperren">
  <p>Nach zu vielen falschen Passwörtern ist dieses Konto bis <?= e(substr((string)$konto['gesperrt_bis'], 11, 5)) ?> Uhr gesperrt.</p>
  <button class="knopf leicht">Sperre jetzt aufheben</button>
</form>
<?php endif;
    return;
endif;

/* ---- Übersicht ---- */
$konten = abfrage('SELECT *, ' . BENUTZER_GESPERRT . ' FROM vv_benutzer ORDER BY aktiv DESC, anzeigename');
echo listenkopf('Benutzer', count($konten) . ' Konten');
echo $fehlerHtml;
?>
<div class="tabellenrahmen">
<table class="liste">
  <thead><tr><th>Name</th><th>Benutzername</th><th>Rolle</th><th>Zustand</th><th>Zuletzt angemeldet</th></tr></thead>
  <tbody>
  <?php foreach ($konten as $k):
      $gesperrt = (int)$k['ist_gesperrt'] === 1; ?>
    <tr<?= (int)$k['aktiv'] ? '' : ' class="leise"' ?>>
      <td><a href="<?= e(url(['seite' => 'benutzer', 'id' => $k['id']])) ?>"><b><?= e($k['anzeigename']) ?></b></a>
        <?= (int)$k['id'] === (int)$ich['id'] ? ' <span class="leise">(du)</span>' : '' ?></td>
      <td><?= e($k['benutzername']) ?></td>
      <td><?= e(rolle_name($k['rolle'])) ?></td>
      <td><?php
        if (!(int)$k['aktiv']) echo '<span class="etikett">abgeschaltet</span>';
        elseif ($gesperrt) echo '<span class="etikett warnung">gesperrt</span>';
        elseif ((int)$k['passwort_neu']) echo '<span class="etikett">Startpasswort</span>';
        else echo '<span class="etikett gut">aktiv</span>'; ?></td>
      <td><?= $k['letzte_anmeldung'] ? e(zeitpunkt($k['letzte_anmeldung'])) : '<span class="leise">noch nie</span>' ?></td>
    </tr>
  <?php endforeach; ?>
  </tbody>
</table>
</div>

<form method="post" class="karte bearbeiten">
  <?= formschutz_feld() ?><input type="hidden" name="aktion" value="anlegen">
  <h2>Neues Konto</h2>
  <div class="zweispaltig">
    <?= feld('anzeigename', 'Name (wird angezeigt)', $werte['anzeigename'], 100, 'text', 'required placeholder="z. B. Petra Muster"') ?>
    <?= feld('benutzername', 'Benutzername zum Anmelden', $werte['benutzername'], 30, 'text', 'required autocapitalize="none" autocorrect="off" spellcheck="false" placeholder="z. B. petra.muster"') ?>
    <?= auswahl('rolle', 'Rolle', $werte['rolle'], $rollenAuswahl) ?>
    <?= feld('passwort', 'Startpasswort (zum Weitergeben)', passwort_vorschlag(), 200, 'text', 'required autocomplete="off"') ?>
  </div>
  <p class="aktionen"><button class="knopf">Konto anlegen</button></p>
</form>

<section class="karte">
  <h2>Was die Rollen dürfen</h2>
  <table class="liste rollen">
    <?php foreach (ROLLEN as $r): ?><tr><td><?= e($r[0]) ?></td><td><?= e($r[1]) ?></td></tr><?php endforeach; ?>
  </table>
  <p class="leise">Ein Konto wird nie gelöscht, sondern abgeschaltet – so bleibt im Änderungsprotokoll erkennbar, wer etwas geändert hat.</p>
</section>
