import CoreGraphics
import Foundation

// WIE BREIT DER RÜCKEN WIRD — und wo auf dem Umschlagbogen die drei
// Flächen liegen.
//
// Reine Arithmetik, wie `Bogenlage`: Gebraucht wird sie an vier Enden — in
// der Doppelseitenansicht, im Umschlag-PDF, in der Druckprüfung und im
// Einstellungsblatt. Vier Fassungen derselben Rechnung liefen auseinander,
// und dann zeigte die Vorschau einen anderen Rücken als die Datei.
//
// Die Koordinaten folgen der Regel dieser App: Der Ursprung liegt in der
// linken oberen Ecke des ENDFORMATS, der Anschnitt ist negativer Raum.
// Hier ist das Endformat der ganze Bogen — zwei Buchseiten nebeneinander
// und der Rücken dazwischen.
enum Umschlagmass {
    // DAS MASS DES UMSCHLAGS — aufgelöst an DIESER einen Stelle (ab 1.0.91).
    //
    // Gefragt vom Bildschirm, vom PDF, vom Ausgabesteckbrief und von der
    // Druckprüfung. Zwei Fassungen ergäben eine Vorschau, die anders
    // aussieht als die Datei — und der Unterschied fiele erst auf, wenn
    // der Umschlag beim Drucker liegt.
    //
    // `Seitenformat` ist hier das NETTOMASS EINER Hälfte, also das, was
    // nach dem Schneiden auf dem Deckel steht; der Rücken kommt dazu, der
    // Anschnitt liegt außen.
    static func seitenformat(_ format: Seitenformat, umschlag: Umschlag) -> Seitenformat {
        umschlag.format ?? format
    }

    /// Die Beschnittzugabe des Umschlagbogens in Millimetern.
    static func anschnitt(_ gestaltung: Gestaltung, umschlag: Umschlag) -> Double {
        max(0, umschlag.anschnitt ?? gestaltung.anschnitt)
    }

    static func anschnittPt(_ gestaltung: Gestaltung, umschlag: Umschlag) -> Double {
        Druckmass.pt(anschnitt(gestaltung, umschlag: umschlag))
    }

    /// Die randabfallende Fläche EINER Umschlaghälfte, in deren eigenen
    /// Koordinaten. Dasselbe wie `Gestaltung.randabfallend`, nur mit dem
    /// Maß und dem Anschnitt des Umschlags.
    static func randabfallend(_ format: Seitenformat, gestaltung: Gestaltung,
                              umschlag: Umschlag) -> CGRect
    {
        let groesse = seitenformat(format, umschlag: umschlag).groesse
        let a = anschnittPt(gestaltung, umschlag: umschlag)
        return CGRect(x: -a, y: -a,
                      width: groesse.width + 2 * a, height: groesse.height + 2 * a)
    }

    // Wie viele BLÄTTER der Innenteil hat. Ein Blatt trägt zwei Seiten,
    // und eine ungerade Seitenzahl wird bei der Bindung auf ein volles
    // Blatt aufgefüllt — das ist derselbe Grund, aus dem viele Druckdienste
    // eine gerade Seitenzahl verlangen.
    static func blaetter(innenseiten: Int) -> Int {
        max(0, (innenseiten + 1) / 2)
    }

    // Die Rückenbreite in MILLIMETERN.
    //
    // **Gerechnet, nicht gemessen** — und genau deshalb sind beide Zahlen
    // einstellbar: Wie dick ein Blatt aufträgt, weiß der Druckdienst und
    // nicht diese App. Ein Hardcover legt die beiden Deckel obendrauf; bei
    // einem Softcover zählen sie nicht mit.
    // DIE BREITE HÄNGT NICHT AN DER BESCHRIFTUNG (ab 1.0.78).
    //
    // Gemeldet 09/2026: „bekomme ich in das Format des Umschlages offenbar
    // nicht die 2 mm Rückenbreite hineingesetzt. Ich kann sie zwar eingeben
    // und bestätigen lassen … aber nach wie vor steht dort als Gesamtbreite
    // 426 mm und nicht 428, wie es sein müsste."
    //
    // **Die Zahl ist der Beweis:** 426 = 2 × 210 + 2 × 3. Der Rücken zählte
    // also mit null, und die EINZIGE Stelle im ganzen Quelltext, die null
    // zurückgeben konnte, stand hier — `guard umschlag.rueckenZeigen`. Ein
    // gerechneter Wert wäre bei einem Hardcover nie null (allein die Deckel
    // tragen auf), und eine Tabelle sagt entweder etwas oder gar nichts.
    //
    // Der Schalter heißt „Text auf dem Rücken". Wer ihn abschaltet, will
    // keine Schrift — er sagt damit nichts darüber, wie dick sein Buch ist.
    // **Ein Schalter, der nach der Beschriftung heißt, darf nicht die
    // Geometrie ändern**; das ist dieselbe Trennung wie bei `Block.ohneGrund`
    // und bei `sicherheitsabstandInnen`. Wer wirklich keinen Rücken hat,
    // trägt 0 mm von Hand ein (das geht ausdrücklich) oder gibt den
    // Umschlag ohne Bogen aus.
    static func rueckenbreite(_ umschlag: Umschlag, format: Seitenformat,
                              innenseiten: Int) -> Double
    {
        // EINE VON HAND EINGETRAGENE ZAHL SCHLÄGT ALLES (ab 1.0.72). Wer
        // sie einträgt, hat sie vom Druckdienst — genauer wird es nicht.
        if let fest = umschlag.rueckenbreiteVonHand { return max(0, fest) }
        // DIE TABELLE DES DRUCKDIENSTES SCHLÄGT DIE RECHNUNG (ab 1.0.52).
        // Sie ist die einzige Angabe, die gilt — gerechnet wird nur, wo
        // keine dasteht oder wo sie über dieses Buch nichts sagt. Seit
        // 1.0.54 zählt dazu auch eine eingebaute, gemessene Tabelle; das
        // FORMAT entscheidet, welche das ist.
        if let aus = umschlag.tabellenbreite(innenseiten: innenseiten, format: format) {
            return aus
        }
        let papier = Double(blaetter(innenseiten: innenseiten)) * max(0, umschlag.papierstaerke)
        let decke = umschlag.einband == .hardcover ? max(0, umschlag.deckenstaerke) : 0
        return papier + decke
    }

    /// Woher die Zahl stammt. Gebraucht überall dort, wo die Breite
    /// hingeschrieben wird: Eine gerechnete Zahl als Messung auszugeben
    /// wäre genau die Art Lüge, die diese App nicht erzählen darf.
    static func rueckenherkunft(_ umschlag: Umschlag, format: Seitenformat,
                                innenseiten: Int) -> String
    {
        if umschlag.rueckenbreiteVonHand != nil {
            return "von Hand eingetragen"
        }
        if umschlag.eigeneTabellenbreite(innenseiten: innenseiten) != nil {
            return "aus der eingetragenen Tabelle des Druckdienstes"
        }
        if let vorlage = umschlag.vorlage(fuer: format),
           vorlage.breite(innenseiten: innenseiten) != nil
        {
            return "aus der gemessenen Tabelle \u{201E}" + vorlage.name + "\u{201C}"
        }
        return "aus Seitenzahl, Papierstärke und Einband GERECHNET"
    }

    static func rueckenbreitePt(_ umschlag: Umschlag, format: Seitenformat,
                                innenseiten: Int) -> Double
    {
        Druckmass.pt(rueckenbreite(umschlag, format: format, innenseiten: innenseiten))
    }

    // Das ENDFORMAT des Umschlagbogens: zwei Buchseiten plus Rücken.
    static func endformat(_ format: Seitenformat, umschlag: Umschlag,
                          innenseiten: Int) -> CGSize
    {
        // DIE HÄLFTE HAT IHR EIGENES MASS (ab 1.0.91), die Rückenbreite
        // dagegen wird weiter am Format des BUCHES nachgeschlagen: Die
        // Tabellen der Druckdienste sind nach dem Produkt benannt, und das
        // ist der Innenteil.
        let seite = seitenformat(format, umschlag: umschlag).groesse
        let ruecken = rueckenbreitePt(umschlag, format: format, innenseiten: innenseiten)
        return CGSize(width: seite.width * 2 + ruecken, height: seite.height)
    }

    // Die PDF-Seite: Endformat plus Anschnitt an allen vier Kanten.
    //
    // Am Bund gibt es hier NICHTS abzudecken — anders als bei einer
    // gewöhnlichen Doppelseite, wo die Nachbarseite ein eigenes Blatt ist
    // (siehe `Bogenlage`). Der Umschlag ist EIN Stück Papier; er wird
    // ringsum beschnitten und in der Mitte gefalzt.
    static func bogen(_ format: Seitenformat, gestaltung: Gestaltung,
                      umschlag: Umschlag, innenseiten: Int) -> CGSize
    {
        let end = endformat(format, umschlag: umschlag, innenseiten: innenseiten)
        let zugabe = anschnittPt(gestaltung, umschlag: umschlag) * 2
        return CGSize(width: end.width + zugabe, height: end.height + zugabe)
    }

    // Die Rückseite des Buches — links.
    static func rueckseite(_ format: Seitenformat, umschlag: Umschlag) -> CGRect {
        CGRect(origin: .zero, size: seitenformat(format, umschlag: umschlag).groesse)
    }

    // Der Rücken — in der Mitte. Bei einem Buch ohne Rücken ist er null
    // breit; wer damit zeichnet, prüft das vorher.
    static func ruecken(_ format: Seitenformat, umschlag: Umschlag,
                        innenseiten: Int) -> CGRect
    {
        let seite = seitenformat(format, umschlag: umschlag).groesse
        return CGRect(x: seite.width, y: 0,
                      width: rueckenbreitePt(umschlag, format: format, innenseiten: innenseiten),
                      height: seite.height)
    }

    // Die Titelseite — rechts. Das ist die Hälfte, die der Mensch im Laden
    // sieht, und deshalb liegt sie dort, wo sie im aufgeschlagenen Umschlag
    // liegt.
    static func vorderseite(_ format: Seitenformat, umschlag: Umschlag,
                            innenseiten: Int) -> CGRect
    {
        let seite = seitenformat(format, umschlag: umschlag).groesse
        let ruecken = rueckenbreitePt(umschlag, format: format, innenseiten: innenseiten)
        return CGRect(x: seite.width + ruecken, y: 0,
                      width: seite.width, height: seite.height)
    }

    // DAS GELENK (ab 1.0.67). Gemeldet 12/2026: „Ich habe das Gefühl, dass
    // die Titelseite falsch dargestellt wird." Die Maße stimmten — Hälfte
    // 216 × 302, 20 mm Einschlag —, aber mybuchdruck bemaßt die Hälfte als
    // 206 mm Deckel plus 10 mm Gelenk am Rücken. Die App kannte das Gelenk
    // nicht: Sie mittete den Titel auf 216 statt auf den 206 mm, die man
    // auf dem Deckel sieht (5 mm zu nah am Rücken), und ließ Texte bis in
    // die Rille stehen.
    //
    // Nachgeschlagen am PRODUKT des Umschlags, nicht gespeichert: Ein Buch,
    // dem das Produkt schon vor 1.0.67 zugewiesen war, bekommt den Wert
    // damit ohne Umweg.
    private static func vorgabe(_ umschlag: Umschlag) -> Druckprodukt.Umschlagvorgabe? {
        guard !umschlag.ohneVorlage else { return nil }
        return Druckprodukt.produkt(umschlag.tabellenvorlage)?.umschlag
    }

    /// Die Breite des Gelenks in Millimetern, `0` ohne Angabe.
    static func gelenk(_ umschlag: Umschlag) -> Double {
        max(0, vorgabe(umschlag)?.gelenk ?? 0)
    }

    static func gelenkPt(_ umschlag: Umschlag) -> Double {
        Druckmass.pt(gelenk(umschlag))
    }

    /// Der Streifen des Gelenks auf EINER Umschlaghälfte, in deren
    /// Koordinaten. `ruecken` sagt, an welcher Kante der Rücken liegt —
    /// bei der Titelseite links, bei der Rückseite rechts.
    static func gelenkstreifen(_ format: Seitenformat, umschlag: Umschlag,
                               ruecken: Bundlage) -> CGRect?
    {
        let g = gelenkPt(umschlag)
        guard g > 0.5 else { return nil }
        let groesse = seitenformat(format, umschlag: umschlag).groesse
        switch ruecken {
        case .links: return CGRect(x: 0, y: 0, width: g, height: groesse.height)
        case .rechts: return CGRect(x: groesse.width - g, y: 0, width: g, height: groesse.height)
        case .ohne: return nil
        }
    }

    // Die SCHUTZZONE einer Umschlaghälfte (ab 1.0.67). Bis dahin galt dort
    // die der Innenseiten, gerechnet auf dem Format des BUCHES (210 × 297
    // statt 216 × 302) und ohne Gelenk. Jetzt: der Wert der Druckerei für
    // den Umschlag (mybuchdruck 5 mm vom Endformat), sonst der des Buches;
    // am Rücken kommt das Gelenk dazu.
    static func schutzzone(_ format: Seitenformat, gestaltung: Gestaltung,
                           umschlag: Umschlag, ruecken: Bundlage) -> CGRect?
    {
        let aussenMm = vorgabe(umschlag)?.sicherheit ?? gestaltung.sicherheitsabstand
        let g = gelenkPt(umschlag)
        guard aussenMm > 0.5 || g > 0.5 else { return nil }
        let aussen = Druckmass.pt(max(0, aussenMm))
        let innen = aussen + g
        let groesse = seitenformat(format, umschlag: umschlag).groesse
        let links = ruecken == .links ? innen : aussen
        let rechts = ruecken == .rechts ? innen : aussen
        return CGRect(x: links, y: aussen,
                      width: max(0, groesse.width - links - rechts),
                      height: max(0, groesse.height - 2 * aussen))
    }

    // Der Satzspiegel EINER Umschlagseite. Er nimmt den Rand des Umschlags,
    // wenn einer gesetzt ist, sonst den des Buches — und den Bundsteg NIE:
    // Ein Umschlag wird nicht gebunden, er wird umgelegt.
    //
    // Seit 1.0.67 steht er auf der FLACHEN DECKELFLÄCHE: Das Gelenk an der
    // Rückenkante (`ruecken`) geht vorher ab, die Ränder gelten auf dem
    // Rest. So steht ein mittiger Titel in der Mitte dessen, was man sieht.
    static func satzspiegel(_ format: Seitenformat, gestaltung: Gestaltung,
                            umschlag: Umschlag, ruecken: Bundlage = .ohne) -> CGRect
    {
        let voll = seitenformat(format, umschlag: umschlag)
        let gMm = ruecken == .ohne ? 0 : gelenk(umschlag)
        let g = Druckmass.pt(gMm)
        let flach = Seitenformat(breite: max(1, voll.breite - gMm), hoehe: voll.hoehe)
        let versatz = ruecken == .links ? g : 0
        let groesse = flach.groesse
        guard let eigener = umschlag.rand else {
            var satz = gestaltung.satzspiegel(flach)
            // Ohne Bundsteg: `satzspiegel` rechnet ihn auf beide Ränder,
            // und auf dem Umschlag gibt es keine Heftung.
            let bund = Druckmass.pt(gestaltung.bundsteg)
            satz = satz.insetBy(dx: -bund, dy: 0)
            return satz.offsetBy(dx: versatz, dy: 0)
        }
        let rand = Druckmass.pt(max(0, eigener))
        return CGRect(x: rand + versatz, y: rand,
                      width: groesse.width - 2 * rand,
                      height: groesse.height - 2 * rand)
    }
}
