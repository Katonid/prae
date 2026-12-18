# Kopie & Ablage

Belege scannen, in Originalgröße drucken, auf Wunsch als durchsuchbares PDF ablegen.

1. **Scannen** – Apples Dokumentscanner findet die Ecken, löst aus und zieht die Seite gerade (oder: Foto aus der Mediathek).
2. **Druckvorschau** – die App schätzt die Originalgröße (Seitenverhältnis + Schrifthöhe) und legt die Seite in dieser Größe aufs Blatt. Verschieben, mit zwei Fingern skalieren, Format oder Breite in mm einstellen; Bildstil, Helligkeit, Kontrast, Schärfe je Seite.
3. **Drucken** – im Maßstab 1 : 1, farbig oder schwarz-weiß.
4. **Ablegen?** – Texterkennung auf dem Gerät, PDF mit unsichtbarer Textebene: markierbar, kopierbar, durchsuchbar. Liegt in **iCloud Drive › Kopie & Ablage** und erscheint auf allen Geräten (ohne iCloud: „Auf meinem iPhone › Kopie & Ablage“).

**Fotos** aus der Mediathek oder per „Teilen“ gesendet (auch PDFs in ihrer echten Größe) lassen sich genauso drucken.

**Text drucken** – z. B. eine KI-Antwort einfügen, ergänzen, Schrift, Größe, Zeilenabstand und Rand wählen; Markdown wird umgesetzt.

**iCloud** – Dokumente, Einstellungen und der Textentwurf werden über iCloud Drive abgeglichen. Einmalig in Xcode: Ziel „KopieAblage“ → Signing & Capabilities → iCloud → „iCloud Documents“ und den Container `iCloud.de.familie.kopieablage` anhaken.

Tests ohne iPhone: `sh KopieAblageiOS/Tests/pruefen.sh`
