# DocFinder

Findet Dokumente an dem, was **in** ihnen steht — über iCloud Drive,
OneDrive, NAS und Festplatten hinweg. Der Mac liest einmal alles ein, iPhone
und iPad übernehmen den fertigen Suchindex und suchen darin auch ohne Netz und
bei ausgeschaltetem Mac.

Voraussetzung: macOS 15, iOS/iPadOS 18, Xcode 16.4 oder neuer.

## 1. In Xcode öffnen (einmalig)

1. `DocFinderiOS/DocFinder.xcodeproj` öffnen. **Nicht** den Ordner
   `Kernpruefung` — das ist nur der Prüfstand für die automatischen Tests.
2. Ziel **DocFinder** → *Signing & Capabilities* → *iCloud*: Bei „iCloud
   Documents“ muss der Haken sitzen und unter *Containers*
   `iCloud.de.familie.docfinder` angehakt sein. Ist er rot: einmal auf den
   Kreispfeil; fehlt er: mit **+** genau diesen Namen anlegen.

Team und automatisches Signieren sind eingetragen.

## 2. Auf den Mac

Oben als Ziel **My Mac** wählen, **Run** (▶). Zum dauerhaften Benutzen:
*Product › Archive* → *Distribute App* → *Custom* → *Copy App* bzw. *Direct
Distribution*, dann in den Ordner „Programme“ ziehen — oder über TestFlight.
In den Einstellungen gibt es „Beim Anmelden starten“.

**Mac mini:** Ein Bau mit Ziel „My Mac“ ruft am Ende das zentrale Skript
`~/bin/xcode-macmini-deploy.sh` auf (wenn vorhanden) und verteilt die App von
selbst. Der Mac mini muss dafür im Entwicklerkonto unter „Devices“ stehen.

## 3. Auf iPhone und iPad

Gerät als Ziel wählen, **Run** — oder beide Fassungen über TestFlight
(*Archive* → *App Store Connect*).

## 4. Quellen einbinden und indizieren

Auf dem Mac: **Quellen** → **+** → **Ordner …** und wählen:

| Was | Wo im Dateiwähler |
|---|---|
| iCloud Drive (ganz oder ein Ordner) | Seitenleiste „iCloud Drive“ |
| OneDrive über die Microsoft-App | Seitenleiste „OneDrive“ |
| Synology/NAS | **Quellen** → **+** → **DiskStation oder NAS …**, siehe unten |
| Festplatte, SSD, beliebiger Ordner | wie gewohnt |

Die Indizierung **startet von selbst**. Zuerst sind alle Dateinamen
durchsuchbar, dann kommen Office und Text, dann PDFs, zuletzt Bilder. Sie
lässt sich jederzeit anhalten; nach einem Neustart geht es dort weiter, wo sie
stand. Danach werden nur neue und geänderte Dateien gelesen (Vorgabe:
stündlich). Bei geschlossenem Fenster läuft DocFinder in der Menüleiste weiter.

### Welche Quelle zuerst?

Es wird immer eine Quelle zur Zeit eingelesen, in der Reihenfolge der Liste.
Quellen lassen sich dort **verschieben**. **Jetzt zuerst einlesen** (in der
Quelle oder per Rechtsklick/langem Druck) unterbricht die laufende Quelle; sie
macht danach dort weiter, wo sie stand. Die Reihenfolge übersteht Neustarts.

### E-Books

Gelesen werden EPUB, Kindle (MOBI, AZW, AZW3, PRC) und FB2; als Fundstelle
steht das Kapitel dabei. **Gekaufte Bücher mit Kopierschutz** (Apple Books,
Amazon, Adobe) sind nur über den Dateinamen zu finden, ebenso KFX. Auf iPhone
und iPad öffnet der Pfeil das Teilen-Blatt, dort „Bücher“ wählen.

### Ganzes iCloud Drive

In der Seitenleiste des Dialogs **iCloud Drive** anklicken und **Auswählen**.
**Nicht** dabei sind *Schreibtisch* und *Dokumente* und die Ordner einzelner
Apps (Pages, Scanner-Apps …): Der Finder zeigt sie nur gemeinsam an. Bei Bedarf
als eigene Quellen hinzufügen. Dateien, die nur in der Cloud liegen, werden zum
Lesen einzeln geladen und danach wieder ausgelagert; das dauert je nach Leitung.

### DiskStation (SMB)

DocFinder nutzt **SMB**, und zwar über macOS selbst: Der Finder verbindet, das
Kennwort bleibt im Schlüsselbund des Systems. SFTP und WebDAV braucht es nicht.

1. DSM: *Systemsteuerung › Dateidienste › SMB* einschalten.
2. DocFinder: **Quellen** → **+** → **DiskStation oder NAS …**, Adresse
   eintragen (`diskstation.local` oder die IP-Adresse) → **Im Finder
   verbinden**. DSM-Benutzer eingeben, Freigabe wählen, „Passwort im
   Schlüsselbund sichern“ anhaken.
3. **Ordner wählen …** und in der Freigabe den gewünschten Ordner nehmen.

Ist die DiskStation einmal nicht erreichbar, bleibt der Index erhalten. Damit
sie nach einem Neustart wieder da ist: *Systemeinstellungen › Allgemein ›
Anmeldeobjekte* → **+** → die Freigabe wählen.

## 5. Index auf iPhone und iPad übernehmen

Je Quelle gibt es den Schalter **„Index auf meine anderen Geräte
übertragen“** — beim Hinzufügen und später in der Quelle. Die Vorgabe ist
**aus**: Der Index enthält den Text der Dokumente.

- **Ein:** Eine Kopie des Index liegt in deiner privaten iCloud (im Behälter
  der App, nicht sichtbar in iCloud Drive). iPhone und iPad mit derselben
  Apple-ID holen sie beim Öffnen der App von selbst. Auch Quellen, die auf dem
  Mac noch warten, stehen dort schon in der Liste. „vollständig“ heißt: Alles
  ist eingelesen; „ausstehend“ zählt, was der Mac noch vor sich hat. Dieser
  Stand kommt etwa jede Minute, soweit iCloud ihn zügig weiterreicht. Der Index
  selbst wird während des Einlesens etwa alle 20 Minuten übertragen.
- **Aus:** Der Index bleibt auf diesem Gerät. So für Dienstliches und
  Schulisches. Beim Ausschalten werden vorhandene Kopien gelöscht.

Will man auf iPhone oder iPad das **Original** öffnen, fragt DocFinder einmal
je Quelle, wo der Ordner dort liegt. Der Text ist auch ohne das lesbar.

Apple verschlüsselt iCloud-Daten bei der Übertragung und auf den Servern. Eine
zusätzliche eigene Verschlüsselung hat die Kopie nicht. Wer auch Apple
ausschließen will, schaltet in den iPhone-Einstellungen den „Erweiterten
Datenschutz“ ein.

## 6. OneDrive direkt (ohne die OneDrive-App)

Der einfachere Weg ist Punkt 4: den Ordner der OneDrive-App wählen. Der
direkte Weg lohnt, wenn nicht alles auf dem Mac liegen soll. Microsoft
verlangt dafür eine eigene, kostenlose App-Registrierung:

1. <https://entra.microsoft.com> → *Identität › Anwendungen ›
   App-Registrierungen* → **Neue Registrierung**.
2. Name „DocFinder“. Unterstützte Kontotypen: **Beliebiger Entra-ID-Mandant
   + persönliche Microsoft-Konten** (englisch „Any Entra ID Tenant + Personal
   Microsoft accounts“). Mit jeder anderen Wahl lehnt Microsoft ein privates
   OneDrive ab. Nachträglich ändern: *Manifest* → `signInAudience` auf
   `AzureADandPersonalMicrosoftAccount` → speichern.
3. Umleitungs-URI: Plattform **Öffentlicher Client/nativ (mobil und
   Desktop)**, Wert `docfinder://anmeldung`.
4. *API-Berechtigungen* → Microsoft Graph → *Delegiert*: `Files.Read`,
   `User.Read`, `offline_access`. Mehr nicht, keine Schreibrechte.
5. Die **Anwendungs-ID (Client)** in DocFinder eintragen: *Quellen › + ›
   OneDrive-Konto*. Sie ist kein Geheimnis. Ein „Clientgeheimnis“ braucht es
   **nicht**.

In DocFinder gibt es danach zwei Knöpfe: **Privates Konto** und **Arbeits- oder
Schulkonto**. Mehrere Konten gehen nebeneinander. Bei Schul- oder Firmenkonten kann die
Administration Apps sperren; DocFinder sagt dann, dass eine Freigabe fehlt.

## Datei öffnen

Der Knopf mit dem Pfeil rechts in jeder Trefferzeile öffnet die Datei sofort,
auf dem Mac auch ein **Doppelklick** oder die Eingabetaste. Ein einfacher Klick
zeigt wie bisher die Vorschau mit den Fundstellen.

## Suchen

| Eingabe | Findet |
|---|---|
| `miete strom` | beide Wörter irgendwo im Dokument |
| `„große Bleiche“` | genau diese Wortfolge |
| `Miete ODER Pacht`, `Miete \| Pacht` | eins von beiden |
| `Rechnung -Telekom`, `Rechnung NICHT Telekom` | das eine ohne das andere |
| `(Miete ODER Pacht) 2024` | mit Klammern |

Wer das nicht tippen mag: **Verknüpfen** unter dem Suchfeld öffnet eine Maske mit
den Feldern „Alle diese Wörter“, „Genau diese Wortfolge“, „Eines dieser Wörter“
und „Ohne diese Wörter“. Alles gilt für das ganze Dokument, nicht je Seite.

Auch Ausschlüsse greifen mitten im Wort: `-miete` lässt „Vermieter“ mit weg;
`-"miete"` meint nur das ganze Wort.

`versicher` findet auch „Kranken**versicher**ung“ (abschaltbar unter
*Genauigkeit*). Müller = Mueller, Straße = Strasse. Am Zeilenende getrennte
Wörter werden zusammengesetzt. „Schreibfehler tolerieren“ verzeiht 1 bis 2
Buchstaben, auch solche der Texterkennung.

### Fundstellen im geöffneten Dokument

Unter **Original** sind die Suchwörter gelb markiert, die aktuelle Stelle
orange. Mit den Pfeilen (Mac: ⌘G und ⇧⌘G) geht es zur nächsten und vorigen.

| Dateiart | Mac | iPhone/iPad |
|---|---|---|
| PDF, gescannte PDFs, Bilder | ja | ja |
| Word (DOCX, DOC), RTF, Text, HTML | ja | ja |
| ODT | ja | nur im Text |
| PowerPoint (PPTX, PPT) | nur im Text | ja |
| Excel, Pages, Numbers, Keynote, E-Books | nur im Text | nur im Text |

Word-Dateien erscheinen auf dem Mac mit Markierungen vereinfacht, ohne Bilder;
**Originallayout** zeigt sie wie gewohnt. In gescannten Seiten dauert das
Markieren einige Sekunden. Die Dateien werden dabei nicht verändert.

## Stand: was geprüft ist und was nicht

**Automatisch getestet** (`Kernpruefung/`, läuft bei jeder Änderung auf einem
Mac in GitHub Actions, nur mit erfundenen Dokumenten): alle Formen der Suche;
Lesen von PDF, DOCX, XLSX, PPTX, DOC, XLS, PPT, ODT, ODS, ODP, RTF, HTML, EML,
EPUB, MOBI, AZW3, FB2 (mit Calibre erzeugte Bücher),
Text; Texterkennung auf gescannten PDF-Seiten und Bildern; Umbenennen,
Verschieben, Ändern, Löschen; Anhalten und Fortsetzen; nicht erreichbares
Laufwerk; Übertragung auf ein zweites Gerät samt Abbruch, Beschädigung,
Rückzug und Gerätewechsel. Der OneDrive-Ablauf ist gegen eine
**nachgespielte** Schnittstelle getestet.

**Nur übersetzt, noch auf keinem Gerät ausprobiert:** Oberfläche, Signieren,
echte iCloud, echte Microsoft-Anmeldung, Laden und Wieder-Auslagern von
Dateien, die nur in der Cloud liegen, NAS nach Neustart.

**Mit Einschränkung:** Pages/Numbers/Keynote — Apple legt das Format nicht
offen; geprüft nur mit nachgebauten Daten. Alte PPT: ohne Tabelleninhalte in
eingebetteten Objekten.

**Noch nicht vorhanden:** SharePoint und mit dir geteilte OneDrive-Dateien,
Dropbox, Google Drive, WebDAV; Outlook-MSG; Indizieren im Hintergrund auf
iPhone/iPad (lässt iOS für so lange Arbeiten nicht zu); andere Sprachen.

**Gemessen** (Linux-Rechner, 100.000 erfundene Dokumente mit je 250 Wörtern):
übliche Suchen 0,1–0,3 s; sehr allgemeine Silben wie „ung“ 2 s, drei
sehr allgemeine Wörter zusammen 7 s. Index 603 MB, Übertragungskopie 190 MB.
Echte Bestände haben mehr Text je Dokument und werden entsprechend größer.
