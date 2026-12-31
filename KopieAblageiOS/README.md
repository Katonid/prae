# Kopie & Ablage

Belege scannen, in Originalgröße drucken, auf Wunsch als durchsuchbares PDF ablegen.

1. **Scannen** – die eigene Kamera findet die Ecken, **misst die Größe** des Blattes (ARKit, mit LiDAR besonders schnell), löst von selbst aus und zieht die Seite gerade. Das ganze Foto bleibt erhalten, damit sich die Ecken später vollständig neu setzen lassen. (Apples Dokumentscanner ist in den Einstellungen weiter wählbar; oder: Foto aus der Mediathek.)
2. **Druckvorschau** – die App schätzt die Originalgröße (Seitenverhältnis + Schrifthöhe) und legt die Seite in dieser Größe aufs Blatt. Verschieben, mit zwei Fingern skalieren, Format oder Breite in mm einstellen; Bildstil, Helligkeit, Kontrast, Schärfe je Seite.
3. **Drucken** – im Maßstab 1 : 1, farbig oder schwarz-weiß.
4. **Ablegen?** – Texterkennung auf dem Gerät, PDF mit unsichtbarer Textebene: markierbar, kopierbar, durchsuchbar. Liegt in **iCloud Drive › Kopie & Ablage** und erscheint auf allen Geräten (ohne iCloud: „Auf meinem iPhone › Kopie & Ablage“).

**Geteilte Ordner** – einen Ordner über iCloud Drive mit anderen teilen („Neuer geteilter Ordner …“, dann „Personen einladen“) oder einen Ordner verbinden, den jemand mit dir teilt („Geteilten Ordner verbinden …“). Er erscheint als Mappe mit Personen-Symbol; Ablegen, Verschieben und Suchen funktionieren darin wie überall.

**Ordner** – Belege in Ordnern und Unterordnern sortieren (anlegen, umbenennen, auflösen, Dokumente hineinziehen oder „Verschieben nach …“). Es sind echte Ordner: In iCloud Drive, der Dateien-App und im Finder sieht man dieselbe Ordnung. Beim Ablegen **schlägt die App einen Ordner vor** – sie lernt aus dem, was schon einsortiert ist (gleicher Absender → gleicher Ordner). Die Suche durchsucht alle Ordner.

**Frag die Ablage** – Suche mit einer Frage („alle Dokumente zu Simons Krankenversicherung“). Apple Intelligence versteht die Frage, kennt Synonyme und prüft die Treffer – alles auf dem Gerät. Ohne Apple Intelligence wird mit den Wörtern der Frage gesucht.

**Datum aus dem Dokument** – beim Ablegen wird das Datum des Schreibens erkannt und vorn in den Namen gesetzt; die Ablage ordnet danach.

**Fotos** aus der Mediathek oder per „Teilen“ gesendet (auch PDFs in ihrer echten Größe) lassen sich genauso drucken.

**Text drucken** – z. B. eine KI-Antwort einfügen, ergänzen, Schrift, Größe, Zeilenabstand und Rand wählen; Markdown wird umgesetzt.

**iCloud** – Dokumente, Einstellungen und der Textentwurf werden über iCloud Drive abgeglichen. Einmalig in Xcode: Ziel „KopieAblage“ → Signing & Capabilities → iCloud → „iCloud Documents“ und den Container `iCloud.de.familie.kopieablage` anhaken.

Tests ohne iPhone: `sh KopieAblageiOS/Tests/pruefen.sh`
