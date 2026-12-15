import Foundation

// Der Schlüssel, unter dem bis 1.0.2 der Kartenstil stand. Er hat keine
// Eigenschaft mehr, wird aber weiter GELESEN — sonst verlöre jedes Buch
// von damals seine Karteneinstellung.
fileprivate enum AlteSchluessel: String, CodingKey {
    case kartenstil
}

// Ein Tag des Tagebuchs. Er trägt den INHALT (Text, Fotos, Spur) und
// daneben die daraus GESETZTEN Seiten. Beides getrennt zu halten ist der
// ganze Trick dieser App: Der Inhalt ist das, was der Nutzer eingegeben
// hat, die Seiten sind ein Vorschlag darüber — und der darf jederzeit neu
// gerechnet werden, ohne dass Inhalt verloren geht.
struct Reisetag: Identifiable, Codable, Hashable {
    var id = UUID()
    var datum: Tagesdatum
    var ueberschrift: String = ""
    // Die ZWEITE Überschrift — der Ort des Geschehens oder ein Schlagwort
    // (ab 1.0.48). Sie steht am TAG und nicht im Block, aus demselben Grund
    // wie Überschrift und Datumszeile: Der Block ist ein Vorschlag über dem
    // Inhalt und wird beim Neuanordnen neu gerechnet.
    var unterueberschrift: String = ""
    // Das WETTER des Tages als eine Zeile (ab 1.0.108) — eingelesen aus
    // Fernweh oder von Hand geschrieben. Leer heißt: Auf der Seite steht
    // keine Wetterzeile. Es ist bewusst TEXT und keine Messreihe: Was im
    // Buch steht, soll sich ändern lassen wie jede andere Zeile.
    var wetter: String = ""
    // Dasselbe Wetter als TABELLE mit Symbolen (ab 1.0.116, aus Fernweh).
    // Steht sie da, zeichnet der Wetterblock sie statt der Zeile; `nil`
    // heißt: die Zeile gilt.
    var wettertabelle: Wettertabelle?
    var text: String = ""
    var fotos: [UUID] = []
    var spur: [Reisepunkt] = []
    var seiten: [Seite] = []
    var karteZeigen: Bool = true
    var muster: Seitenmuster?
    var kartenausschnitt: Kartenausschnitt?
    // Die Karte DIESES Tages. Leer heißt: Es gilt, was im Buch eingestellt
    // ist — Quelle, Stil und Helligkeit zusammen.
    var kartenbild: Kartenbild?
    // Überschreibt die Datumszeile dieses einen Tages. Leer heißt: Es gilt,
    // was im Buch eingestellt ist.
    var datumstext: String?
    // DIE KARTE IST AUCH NUR EIN BILD (ab 1.0.87).
    //
    // Wunsch des Nutzers, 09/2026: „Nicht nur Bilder sollen eine
    // Bildunterschrift tragen können, sondern auch die Kartendarstellungen.
    // Die sind ja im Endeffekt auch nichts anderes als Bilder."
    //
    // Der Text steht am TAG und nicht im Block — dieselbe Regel wie bei
    // Überschrift, zweiter Überschrift und Datumszeile: Der Block ist ein
    // Vorschlag über dem Inhalt und wird beim Neuanordnen neu gerechnet.
    // Beim FOTO steht er am Foto, weil ein Foto den Tag wechseln kann; eine
    // Karte kann das nicht, sie zeigt die Spur DIESES Tages.
    var kartentext: String = ""
    var kartentextZeigen: Bool = false
    // Dieselbe Ausnahme wie beim Foto (ab 1.0.88): `nil` heißt „wie im
    // Buch".
    var kartentextAusrichtung: Ausrichtung?
    // Ein ausgeblendeter Tag bleibt vollständig erhalten, kommt aber nicht
    // ins Buch. Ihn zu löschen wäre der einzige andere Weg gewesen — und
    // ein gelöschter Tagebuchtag ist weg.
    var ausgeblendet: Bool = false
    // KAPITELWEISE (ab 1.0.4, Vorlage des Nutzers „Simon 18"): Jedes
    // Kapitel kann mit einer ZEITUNGSSEITE beginnen — der Titelseite einer
    // Tageszeitung vom Stichtag (meist dem Geburtstag), daneben ein kurzer
    // Text — und einer Seite mit MELDUNGEN („Was an deinem Geburtstag
    // geschah"). Beides setzt `Layoutautomat.sonderseiten` vor die
    // Fotoseiten des Kapitels. Die Bilder sind Grafiken (`Foto.grafik`):
    // Sie haben kein Kapitel und stehen in keiner Fotoliste.
    var zeitung: UUID?
    var zeitungstitel: String = ""
    var zeitungstext: String = ""
    var meldungen: [Meldung] = []
    // KAPITELWEISE (ab 1.0.15): Dieser „Tag" ist das VORWORT — der Abschnitt
    // vor dem ersten Kapitel. Er trägt das Datum 1. Januar 1900, damit er in
    // der sortierten Liste vorn steht, gehört aber zu keinem Zeitraster:
    // `kapitelNeuEinteilen` lässt ihn stehen, der Zeitraum des Buches zählt
    // ihn nicht mit, und gesetzt wird er zweispaltig mit umflossenen Fotos
    // (`Layoutautomat.vorwortseiten`).
    var vorwort: Bool = false
    // KAPITELWEISE (ab 1.0.17): die eigene Schrift des Vorworts. `nil`
    // heißt: der Fließtext des Buches, gerade, im Blocksatz mit Trennung
    // (`Layoutautomat.vorwortbild`).
    var vorwortschrift: Schriftbild?
    // KAPITELWEISE (ab 1.0.26): Abstand zwischen Vorworttext und Foto in
    // Punkt (außerhalb des weißen Fotorands). `nil` = 6 pt.
    var vorwortabstand: Double?
    // KAPITELWEISE (ab 1.0.74, Ansage des Nutzers 12/2026: „Nun brauche ich
    // tatsächlich noch einen letzten Bereich des Buches, nämlich das
    // Nachwort. Im Endeffekt sollen hierfür dieselben Regeln wie für das
    // Vorwort gelten."). Das NACHWORT ist derselbe Sonderteil am Ende: Datum
    // 31.12.2200 (steht in der sortierten Liste hinten), Schrift und Abstand
    // in denselben Feldern (`vorwortschrift`, `vorwortabstand`), gesetzt und
    // umflossen wie das Vorwort.
    var nachwort: Bool = false
    /// Vorwort ODER Nachwort — beide gehören zu keinem Zeitraster und
    /// werden zweispaltig mit umflossenen Fotos gesetzt. Fast jede Frage
    /// „ist das ein Kapitel?" fragt das, nicht `vorwort` allein.
    var sonderteil: Bool { vorwort || nachwort }
    /// Name für Menüs und Kopfzeile: die Überschrift, sonst „Vorwort"/„Nachwort".
    var sonderteilname: String {
        ueberschrift.isEmpty ? (nachwort ? "Nachwort" : "Vorwort") : ueberschrift
    }
    // KAPITELWEISE (ab 1.0.28, Wunsch des Nutzers 11/2026: „ein Kapitel,
    // nachdem ich es fertig bearbeitet habe, so sperren können, dass es nicht
    // versehentlich noch einmal zurückgesetzt [wird]"). Gesperrt heißt: KEIN
    // Neusetzen — weder „Automatisch neu verteilen" noch „Alles neu
    // verteilen", Stilwechsel, Seitenmuster, „Ab hier …" oder Neueinteilen.
    // Bearbeiten von Hand bleibt möglich (Sperre = Schutz vor dem Automaten).
    var gesperrt: Bool = false
    // KAPITELWEISE (ab 1.0.48, Wunsch des Nutzers 11/2026: „dass alle
    // Doppelseiten des Buches denselben Hintergrund tragen. Oder aber, dass
    // dieser für jedes Kapitel individuell festgelegt werden kann"). Leer
    // heißt: Es gilt der des Buches. Eine einzelne Seite darf weiterhin
    // einen eigenen haben — Seite vor Kapitel vor Buch
    // (`Buchseite.grund`). Bewusst NICHT an `gesperrt` gebunden: Der
    // Hintergrund verschiebt nichts und setzt nichts neu.
    var hintergrund: Seitenhintergrund?
    // In welcher Zeitzone die Uhrzeiten dieses Tages gelten (Kennung, z. B.
    // `America/Toronto`). Gesetzt beim Einlesen der Reisespur; leer heißt,
    // dass es niemand feststellen konnte. **Die Uhrzeiten selbst sind schon
    // umgerechnet** — dieses Feld sagt nur, WORAUF sie sich beziehen, und
    // ist damit eine Auskunft und keine Rechenvorschrift. Wer es zum Umrechnen
    // benutzt, rechnet ein zweites Mal.
    var zeitzone: String?

    // Ein Leser von Hand, damit ein Tagebuch eine neue Fassung überlebt
    // (siehe `Model/Nachsicht.swift`). Der einzige Sonderfall ist die alte
    // Angabe `kartenstil`: Bis 1.0.2 stand dort nur Apples Stil, und ein
    // Buch von damals soll ihn behalten.
    init(from decoder: Decoder) throws {
        let b = try decoder.container(keyedBy: CodingKeys.self)
        id = b.wert(.id, UUID())
        datum = try b.decode(Tagesdatum.self, forKey: .datum)
        ueberschrift = b.wert(.ueberschrift, "")
        unterueberschrift = b.wert(.unterueberschrift, "")
        wetter = b.wert(.wetter, "")
        wettertabelle = b.wahlweise(.wettertabelle)
        text = b.wert(.text, "")
        fotos = b.wert(.fotos, [])
        spur = b.wert(.spur, [])
        seiten = b.wert(.seiten, [])
        karteZeigen = b.wert(.karteZeigen, true)
        muster = b.wahlweise(.muster)
        kartenausschnitt = b.wahlweise(.kartenausschnitt)
        datumstext = b.wahlweise(.datumstext)
        kartentext = b.wert(.kartentext, "")
        kartentextZeigen = b.wert(.kartentextZeigen, false)
        kartentextAusrichtung = b.wahlweise(.kartentextAusrichtung)
        ausgeblendet = b.wert(.ausgeblendet, false)
        zeitung = b.wahlweise(.zeitung)
        zeitungstitel = b.wert(.zeitungstitel, "")
        zeitungstext = b.wert(.zeitungstext, "")
        meldungen = b.wert(.meldungen, [Meldung]())
        vorwort = b.wert(.vorwort, false)
        nachwort = b.wert(.nachwort, false)
        vorwortschrift = b.wahlweise(.vorwortschrift)
        vorwortabstand = b.wahlweise(.vorwortabstand)
        gesperrt = b.wert(.gesperrt, false)
        hintergrund = b.wahlweise(.hintergrund)
        zeitzone = b.wahlweise(.zeitzone)
        if let neu: Kartenbild = b.wahlweise(.kartenbild) {
            kartenbild = neu
        } else if let alt = Reise.alterStil(decoder) {
            kartenbild = Kartenbild(quelle: .apple, stil: alt, helle: .hell)
        } else {
            kartenbild = nil
        }
    }

    init(datum: Tagesdatum) { self.datum = datum }

    // Die Tabelle, wenn sie etwas zeigt.
    var geltendeWettertabelle: Wettertabelle? {
        guard let t = wettertabelle, !t.leer else { return nil }
        return t
    }

    var hatWetter: Bool {
        geltendeWettertabelle != nil || !wetter.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hatSpur: Bool { spur.count >= 1 }
    var hatStrecke: Bool { spur.count >= 2 }

    var schluessel: String { datum.schluessel }
}

// Eine ganze Reise: das Buch.
struct Reise: Identifiable, Codable {
    var id = UUID()
    // DER TITEL IST, WAS AUF DER TITELSEITE STEHT — und sonst nichts.
    var titel: String = "Unser Buch"
    var untertitel: String = ""

    // WIE DAS PROJEKT IN DER ÜBERSICHT HEISST (ab 1.0.84).
    //
    // Ansage des Nutzers, 09/2026: „Da ich dieses Projekt noch bei einem
    // anderen Druckdienst mit anderen Maßen in Auftrag geben möchte, habe
    // ich jetzt eine Kopie des Fotobuches erstellen lassen. … Was ich aber
    // definitiv möchte, ist eine Trennung zwischen dem, was auf der
    // Titelseite steht, und dem, wie ich das Projekt in der
    // Übersichtsleiste der anderen Projekte benennen möchte."
    //
    // Bis 1.0.83 war das EIN Feld, und damit ließ sich der Fall gar nicht
    // ausdrücken: Zwei Bücher mit demselben Inhalt für zwei Druckdienste
    // heißen im Regal notgedrungen verschieden — auf der Titelseite aber
    // gleich. Das Duplizieren schrieb deshalb „ (Kopie)" in den gedruckten
    // TITEL: Wer die Kopie nicht von Hand umbenannte, hatte es im Buch
    // stehen.
    //
    // `nil` heißt „wie der Titel" — eine ABWEICHUNG und keine Kopie,
    // dieselbe Regel wie bei `Schriftabweichung`, `Block.wirkung` und
    // `Kartenwahl`: Wer den Titel später ändert, ändert damit den Namen im
    // Regal mit, solange er nichts anderes gesagt hat. Jedes vorhandene
    // Buch sieht nach dem Update unverändert aus.
    var regalname: String?
    var tage: [Reisetag] = []
    var fotos: [Foto] = []
    // KAPITELWEISE: Ein „Tag" dieses Buches ist ein KAPITEL — ein
    // Zeitabschnitt des Rasters (Grundeinstellung: Kalenderjahr). Sein
    // `datum` ist der Beginn des Abschnitts. Alles, was im Reisebuch einem
    // Tag zugeordnet wird (Fotos, eingelesener Text, Spur), geht hier über
    // `tagIndex(fuer:)` an das Kapitel, in das sein Datum fällt.
    var zeitraster = Zeitraster()
    // Wessen Buch es ist — für „Simon wird 10 Jahre alt" im Raster
    // „Lebensjahr".
    var person: String = ""
    // KAPITELWEISE (ab 1.0.30): der Geburtstag, unabhängig vom Zeitraster —
    // für die Geburtstagsseiten (Zeitung, Meldungen) MITTEN in einem
    // Kalenderjahr. Im Raster „Lebensjahr" ist er der Beginn des Rasters.
    var geburtsdatum: Date?
    // Die Texte mit Zeitstempel. Der Text eines Kapitels wird daraus
    // zusammengesetzt (`kapiteltext`).
    var eintraege: [Texteintrag] = []
    var typografie = Typografie()
    var gestaltung = Gestaltung()
    var format: Seitenformat = .a4quer
    var stil: String = Buchstil.magazin.id
    var titelfoto: UUID?
    var akzent: Farbwert = .akzent
    var kartenbild = Kartenbild()
    // Die Farben der Linien auf der Karte (ab 1.0.114) — `nil` heißt
    // „wie immer": Reisespur in der Akzentfarbe, Wanderungen grün,
    // Autofahrten schiefergrau. Siehe `Linienfarben`.
    var linienfarben: Linienfarben?
    // Reihenfolge, zurücktretende Reisespur und ausgeblendete Linien (ab
    // 1.0.124) — `nil` heißt Vorgabe. Siehe `Kartenebenen`.
    var kartenebenen: Kartenebenen?
    var titelseite: Bool = true
    // DER UMSCHLAG IST EIN BOGEN (ab 1.0.50) — und hat seine eigene
    // Gestaltung. Siehe `Model/Umschlag.swift`.
    var umschlag = Umschlag()

    // WIE VIELE INNENSEITEN BESTELLT SIND (ab 1.0.72).
    //
    // Gemeldet 09/2026 aus einem echten Auftrag: „Sie haben ein Produkt
    // mit 60 Innenseiten bestellt, uns allerdings zu viele Seiten für den
    // Innenteil zugeschickt."
    //
    // Die App weiß, wie viele Seiten der Innenteil HAT (`innenseiten`);
    // wie viele bestellt sind, weiß nur der Mensch. Erst beide Zahlen
    // nebeneinander machen den Fehler sichtbar — und zwar VOR dem
    // Hochladen statt in der Antwortmail zwei Tage später. `nil` heißt
    // „nichts bestellt", und dann wird auch nichts behauptet.
    var bestellteSeiten: Int?

    // Ob die Wetterzeilen dieses Buches schon einmal in Tabellen gewandelt
    // wurden (ab 1.0.120). Gewandelt wird beim Öffnen EINMAL — danach gilt,
    // was jemand gewählt hat: Eine ausdrücklich als Zeile übernommene oder
    // von einer Tabelle zurückgestellte Zeile darf nicht bei jedem Öffnen
    // wieder zur Tabelle werden.
    var wetterUmgewandelt: Bool = false

    // WAS UNTER DEM TITEL STEHT — gerechnet oder selbst gesetzt
    // (ab 1.0.97).
    //
    // Ansage des Nutzers, 09/2026: „Dadurch, dass ich ein Bild aus der
    // Reisevorbereitung mit eingefügt habe, steht jetzt auf dem Titel
    // 4. Juni. Das trifft aber nicht für die Reise zu, die fand erst
    // später statt. Ich möchte also auch hier die Möglichkeit haben, den
    // Untertitel manuell ändern zu können."
    //
    // Der Zeitraum kam bis 1.0.96 ausschließlich aus dem ersten und
    // letzten Tag — und das ist die RICHTIGE Vorgabe, denn sie stimmt von
    // selbst und zieht mit, wenn ein Tag dazukommt. Sie ist nur keine
    // Wahrheit: Ein Foto von der Reisevorbereitung legt einen Tag an, und
    // von da an behauptet die Titelseite ein Datum, an dem niemand
    // unterwegs war.
    //
    // **`nil` heißt „gerechnet" und ist keine Kopie** — dieselbe Regel wie
    // bei `regalname`, `Schriftabweichung` und `Block.wirkung`: Wer nichts
    // sagt, bekommt weiterhin den Zeitraum aus den Tagen, und ein
    // vorhandenes Buch sieht nach dem Update unverändert aus.
    var zeitraumtext: String?

    // „Nichts gesetzt" und „hier ausdrücklich keiner" sind ZWEI Aussagen
    // und brauchen deshalb zwei Felder (die Lehre aus `Block.ohneGrund`,
    // 1.0.12). Ohne diesen Schalter hieße ein leeres Feld „automatisch",
    // und wer gar keinen Zeitraum auf dem Titel will, käme nie dorthin.
    var zeitraumZeigen: Bool = true

    // ZWEI SEITEN, DIE DEN UMFANG AUFFÜLLEN (ab 1.0.98).
    //
    // Ansage des Nutzers, 09/2026: „Der Druckdienst … nimmt die Datei mit
    // 62 Innenseiten nicht an, wenn das nächste Raster bei ihm 64 Seiten
    // ist. Das heißt, er fügt nicht selbst Seiten hinzu, sondern möchte,
    // dass ich das mache. … Eine Seite davon direkt an den Anfang … und
    // noch einmal den Text der Titelseite widerspiegelt. Der Hintergrund
    // soll diesmal weiß sein. Die zweite einzufügende Seite soll die
    // letzte Seite sein und komplett weiß bleiben."
    //
    // Beide sind EINZELN schaltbar („Ob diese Seiten eingefügt werden
    // oder nicht, möchte ich in der App wählen können"), und beide zählen
    // als Innenseiten — das ist ihr ganzer Zweck.
    var schmutztitel: Bool = false
    var schlussseite: Bool = false

    // Was jemand SELBST auf diese beiden Seiten legt.
    //
    // Dieselbe Bauweise wie bei Titel- und Rückseite seit 1.0.64, und aus
    // demselben Grund: Die Seiten werden bei jedem Durchgang GERECHNET —
    // ein Block, den jemand hineinschriebe, wäre beim nächsten Mal weg.
    // Die eigenen Felder liegen deshalb daneben und werden in
    // `seitenfolge` angehängt; der gerechnete Teil bleibt dabei lebendig
    // (ein geänderter Titel zieht im Schmutztitel mit).
    var schmutztitelbloecke: [Block] = []
    var schlussbloecke: [Block] = []

    var geaendert: Date = Date()

    // AUF WELCHEM GERÄT DIESE FASSUNG ZULETZT GESICHERT WURDE (ab 1.0.102).
    //
    // Gemeldet 09/2026: „Ich weiß nicht, von welchem Gerät und von wann
    // diese unterschiedlichen Fassungen sind." Das WANN stand immer schon
    // hier (`geaendert`) — das Gerät stand nirgends.
    //
    // `nil` heißt „nicht vermerkt", und das ist keine Lücke, sondern eine
    // Auskunft: Jede Datei, die vor 1.0.102 geschrieben wurde, trägt es
    // nicht, und nachtragen lässt es sich nicht. Geschrieben wird es an
    // genau EINER Stelle — in `Ablage.sichern`, also dort, wo ein Buch auf
    // die Platte geht. Damit stimmt es immer: Wer gesichert hat, hat auch
    // geschrieben.
    var geaendertAuf: String?

    // KAPITELWEISE: Ein neues Buch beginnt im Stil „Lebensbuch", mit
    // Kopfzeile („KAPITEL 2019") und im Hochformat.
    init() {
        stil = Buchstil.lebensbuch.id
        stilAnwenden(.lebensbuch)
        gestaltung.kopfzeile = true
        format = .a4hoch
    }

    // Derselbe nachsichtige Leser wie beim Tag — und aus demselben Grund.
    init(from decoder: Decoder) throws {
        let b = try decoder.container(keyedBy: CodingKeys.self)
        id = b.wert(.id, UUID())
        titel = b.wert(.titel, "Unser Buch")
        untertitel = b.wert(.untertitel, "")
        regalname = b.wahlweise(.regalname)
        tage = b.wert(.tage, [])
        fotos = b.wert(.fotos, [])
        zeitraster = b.wert(.zeitraster, Zeitraster())
        person = b.wert(.person, "")
        geburtsdatum = b.wahlweise(.geburtsdatum)
        eintraege = b.wert(.eintraege, [Texteintrag]())
        typografie = b.wert(.typografie, Typografie())
        gestaltung = b.wert(.gestaltung, Gestaltung())
        format = b.wert(.format, Seitenformat.a4quer)
        stil = b.wert(.stil, Buchstil.magazin.id)
        titelfoto = b.wahlweise(.titelfoto)
        akzent = b.wert(.akzent, Farbwert.akzent)
        titelseite = b.wert(.titelseite, true)
        umschlag = b.wert(.umschlag, Umschlag())
        bestellteSeiten = b.wahlweise(.bestellteSeiten)
        wetterUmgewandelt = b.wert(.wetterUmgewandelt, false)
        zeitraumtext = b.wahlweise(.zeitraumtext)
        zeitraumZeigen = b.wert(.zeitraumZeigen, true)
        schmutztitel = b.wert(.schmutztitel, false)
        schlussseite = b.wert(.schlussseite, false)
        schmutztitelbloecke = b.wert(.schmutztitelbloecke, [Block]())
        schlussbloecke = b.wert(.schlussbloecke, [Block]())
        geaendert = b.wert(.geaendert, Date())
        geaendertAuf = b.wahlweise(.geaendertAuf)
        linienfarben = b.wahlweise(.linienfarben)
        kartenebenen = b.wahlweise(.kartenebenen)
        if let neu: Kartenbild = b.wahlweise(.kartenbild) {
            kartenbild = neu
        } else {
            kartenbild = Kartenbild(quelle: .apple,
                                    stil: Reise.alterStil(decoder) ?? .gedaempft,
                                    helle: .hell)
        }
    }

    // Bis 1.0.2 hieß die Angabe `kartenstil` und kannte nur Apples vier
    // Stile. Sie steht in jedem Buch von damals und wird beim Lesen in das
    // neue Feld gehoben; geschrieben wird sie nicht mehr.
    fileprivate static func alterStil(_ decoder: Decoder) -> Kartenstil? {
        guard let alt = try? decoder.container(keyedBy: AlteSchluessel.self) else { return nil }
        return (try? alt.decodeIfPresent(Kartenstil.self, forKey: .kartenstil)) ?? nil
    }

    // WIE DIESES BUCH IN DER APP HEISST — die eine Stelle, an der der
    // Regalname aufgelöst wird. Alles, was eine Datei benennt oder in
    // einer Liste der App steht, fragt hier; alles, was GESETZT wird
    // (Titelseite, Rücken, Kopfzeile), nimmt weiter `titel`. Zwei
    // Auflösungen nebeneinander liefen auseinander, und dann hieße
    // dasselbe Buch im Regal anders als in seiner Datei.
    var anzeigename: String {
        let eigen = (regalname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !eigen.isEmpty { return eigen }
        return titel.isEmpty ? "Kapitelweise" : titel
    }

    // Trägt dieses Buch einen eigenen Namen für die Übersicht? Gefragt
    // von der Oberfläche, um „wie der Titel" von „ausdrücklich anders" zu
    // unterscheiden — dieselbe Trennung wie bei `Block.ohneGrund`.
    var hatEigenenRegalnamen: Bool {
        !((regalname ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var buchstil: Buchstil {
        var gewaehlt = Buchstil.nach(stil)
        // Die Akzentfarbe gehört der REISE und nicht dem Stil: Wer sie
        // ändert, will sie behalten, auch wenn er danach noch einmal den
        // Stil wechselt — und wer den Stil wechselt, will dessen Farbe.
        // Deshalb trägt der Stil sie nur als Vorschlag, gesetzt wird sie
        // beim Anwenden.
        gewaehlt.akzent = akzent
        return gewaehlt
    }

    func foto(_ id: UUID) -> Foto? { fotos.first { $0.id == id } }

    // Den Stil anwenden heißt: alles auf einmal setzen, was zusammengehört.
    // Was danach von Hand geändert wird, bleibt geändert — der Stil ist ein
    // Anfang und keine Schranke.
    mutating func stilAnwenden(_ neu: Buchstil) {
        stil = neu.id
        typografie = neu.typografie
        akzent = neu.akzent
        gestaltung.papier = neu.papier
        gestaltung.randAussen = neu.randAussen
        gestaltung.randOben = neu.randOben
        gestaltung.randUnten = neu.randUnten
        gestaltung.fuge = neu.fuge
        gestaltung.eckenradius = neu.eckenradius
        // Der Stil setzt das BUCH und nicht jeden einzelnen Block. Bis
        // 1.0.8 schrieb der Layoutautomat Schatten und weißen Rand in jeden
        // Fotoblock — danach war die Einstellung nicht mehr zu ändern,
        // ohne jedes Foto anzufassen.
        gestaltung.fotoschatten = neu.schatten
        gestaltung.fotorand = neu.fotorand
        gestaltung.seitenzahlen = neu.seitenzahlen
    }

    // `uniquingKeysWith` und NICHT `uniqueKeysWithValues` (ab 1.0.100).
    //
    // Das Zweite lässt die ganze App abstürzen, sobald zwei Fotos dieselbe
    // Kennung tragen — und dieses Wörterbuch baut `Reise.automat`, also
    // jeder Neusatz einer Seite. `setzeFoto` hält die Liste zwar sauber,
    // `Fotoeinfuhr` hängt aber unmittelbar an, und eine eingelesene
    // Buchdatei bringt mit, was sie mitbringt. Ein Doppel ist damit nicht
    // ausgeschlossen, nur unwahrscheinlich — und der Preis dafür wäre der
    // Absturz statt eines Fotos zu viel. Gefunden beim Suchen nach der
    // Ursache des Absturzes von 1.0.99; **dass es DIESE war, ist damit
    // nicht gesagt.**
    var fotoIndex: [UUID: Foto] {
        Dictionary(fotos.map { ($0.id, $0) }, uniquingKeysWith: { _, neueres in neueres })
    }

    mutating func setzeFoto(_ foto: Foto) {
        if let stelle = fotos.firstIndex(where: { $0.id == foto.id }) {
            fotos[stelle] = foto
        } else {
            fotos.append(foto)
        }
    }

    func tag(_ datum: Tagesdatum) -> Reisetag? { tage.first { $0.datum == datum } }

    // KAPITELWEISE: Jedes Datum geht an das KAPITEL, in das es fällt —
    // die eine Stelle, über die Fotos, eingelesene Texte, Spuren und
    // „Kapitel anlegen" laufen. Ein neues Kapitel bekommt die Überschrift
    // aus dem Raster („2009", „1. Quartal 2024") und den Zeitraum als
    // Datumszeile; beides lässt sich danach ändern. Die Karte ist aus: Ein
    // Jahr mit Fotos von überall ergäbe keine Strecke, sondern ein Knäuel.
    mutating func tagIndex(fuer datum: Tagesdatum) -> Int {
        let beginn = kapitelbeginn(datum)
        if let stelle = tage.firstIndex(where: { $0.datum == beginn }) { return stelle }
        tage.append(neuesKapitel(beginn))
        tage.sort { $0.datum < $1.datum }
        return tage.firstIndex(where: { $0.datum == beginn }) ?? 0
    }

    /// Der Beginn des Kapitels, in das ein Datum fällt.
    // GEMERKT JE TAG (ab 1.0.61). Gemessen vom Nutzer 12/2026 unter Tempo:
    // „Hänger (längster): 16.3 s · 779× über 0,2 s, zusammen 2280.2 s".
    // Diese Frage („in welches Kapitel gehört dieser Tag?") rechnet mit dem
    // Kalender — Monatsdifferenz, dann zwei Prüfschleifen mit je mehreren
    // Datumsrechnungen — und sie wird je TEXTEINTRAG gestellt
    // (`eintragKapitel` → `kapiteleintraege`), und das bei jedem Zeichnen:
    // 19-mal in der Kapitelliste (Zähler je Zeile), zweimal im Kapitel-Menü,
    // im Automaten. Mit jedem geschriebenen Text wurde jede Bewegung
    // teurer. Die Antwort hängt nur am Raster und am Tag, also wird sie je
    // Tag einmal gerechnet; ändert sich das Raster, fängt der Vorrat neu an.
    func kapitelbeginn(_ datum: Tagesdatum) -> Tagesdatum {
        Kapitelvorrat.sperre.lock()
        if Kapitelvorrat.raster != zeitraster {
            Kapitelvorrat.raster = zeitraster
            Kapitelvorrat.beginn.removeAll()
        }
        if let da = Kapitelvorrat.beginn[datum] {
            Kapitelvorrat.sperre.unlock()
            return da
        }
        Kapitelvorrat.sperre.unlock()
        let k = zeitraster.kapitel(zeitraster.index(fuer: datum.mittag))
        let ergebnis = Tagesdatum(k.beginn)
        Kapitelvorrat.sperre.lock()
        if Kapitelvorrat.raster == zeitraster { Kapitelvorrat.beginn[datum] = ergebnis }
        Kapitelvorrat.sperre.unlock()
        return ergebnis
    }

    func kapitel(_ datum: Tagesdatum) -> Kapitel {
        zeitraster.kapitel(zeitraster.index(fuer: datum.mittag))
    }

    /// Der Geburtstag, der gilt: im Raster „Lebensjahr" dessen Beginn, sonst
    /// das eingetragene Geburtsdatum.
    var geburtstag: Date? {
        zeitraster.vorgabe == .lebensjahr ? zeitraster.beginn : geburtsdatum
    }

    /// Fällt ein Geburtstag in dieses Kapitel? Dann sein Datum und das Alter
    /// (ab 1.0.30). Am 29. Februar Geborene feiern in anderen Jahren am 28.
    func geburtstagIm(_ tag: Reisetag) -> (datum: Date, alter: Int)? {
        guard !tag.sonderteil, let geboren = geburtstag else { return nil }
        let kal = Zeitraster.kalender
        let k = zeitraster.index(fuer: tag.datum.mittag)
        let anfang = kal.startOfDay(for: zeitraster.kapitelbeginn(k))
        let ende = kal.startOfDay(for: zeitraster.kapitelbeginn(k + 1))
        let g = kal.dateComponents([.year, .month, .day], from: geboren)
        guard let gJahr = g.year, let gMonat = g.month, let gTag = g.day else { return nil }
        let von = kal.component(.year, from: anfang)
        let bis = kal.component(.year, from: ende)
        for jahr in von ... max(von, bis) {
            var teile = DateComponents(year: jahr, month: gMonat, day: gTag, hour: 12)
            if gMonat == 2 && gTag == 29, kal.range(of: .day, in: .month,
                for: kal.date(from: DateComponents(year: jahr, month: 2, day: 1)) ?? anfang)?.count == 28 {
                teile.day = 28
            }
            guard let tagDatum = kal.date(from: teile) else { continue }
            if tagDatum >= anfang, tagDatum < ende, jahr >= gJahr {
                return (tagDatum, jahr - gJahr)
            }
        }
        return nil
    }

    func neuesKapitel(_ beginn: Tagesdatum) -> Reisetag {
        var tag = Reisetag(datum: beginn)
        let k = kapitel(beginn)
        tag.ueberschrift = k.standardTitel
        // Keine Datumszeile mehr (ab 1.0.30, Ansage des Nutzers 11/2026 zu
        // „1. Januar – 31. Dezember 2009" unter „2009": „komplett sinnfrei
        // … ein Überbleibsel aus der Reisebuch-App"). Sie lässt sich je
        // Kapitel unter „Text und Fotos" eintragen.
        tag.datumstext = nil
        tag.karteZeigen = false
        // Im Lebensjahr: „Simon wird 10 Jahre alt", und als Datumszeile der
        // Geburtstag selbst.
        if zeitraster.vorgabe == .lebensjahr {
            tag.datumstext = Zeitraster.text(k.beginn, "d. MMMM yyyy")
            let alter = zeitraster.alter(k.index)
            tag.unterueberschrift = Self.alterszeile(person: person, alter: alter)
            tag.zeitungstitel = alter <= 0 ? "Der Tag deiner Geburt" : "Der Tag deines \(alter). Geburtstags"
        }
        return tag
    }

    /// Die Texteinträge eines Kapitels, nach der Zeit.
    func kapiteleintraege(_ beginn: Tagesdatum) -> [Texteintrag] {
        let fk = fotoKapitel
        return eintraege
            .filter { eintragKapitel($0, fotoKapitel: fk) == beginn }
            .sorted { $0.zeit < $1.zeit }
    }

    /// KAPITELWEISE (ab 1.0.37): In welchem Kapitel ein Foto steht — ein
    /// Foto darf von Hand in ein anderes Kapitel gezogen werden als sein
    /// Aufnahmedatum sagt (Ansage des Nutzers 11/2026: ein Januarfoto auf die
    /// Dezemberseite des Vorjahres).
    var fotoKapitel: [UUID: Tagesdatum] {
        var k: [UUID: Tagesdatum] = [:]
        for tag in tage where !tag.sonderteil { for f in tag.fotos where k[f] == nil { k[f] = tag.datum } }
        return k
    }

    /// Das Kapitel eines Eintrags: eine Erinnerung geht mit ihrem Foto, alle
    /// anderen nach ihrem Zeitpunkt.
    func eintragKapitel(_ e: Texteintrag, fotoKapitel fk: [UUID: Tagesdatum]) -> Tagesdatum {
        if let f = e.foto, let k = fk[f] { return k }
        return kapitelbeginn(e.tagesdatum)
    }

    static let vorwortdatum = Tagesdatum(jahr: 1900, monat: 1, tag: 1)

    var vorwortIndex: Int? { tage.firstIndex { $0.vorwort } }

    static let nachwortdatum = Tagesdatum(jahr: 2200, monat: 12, tag: 31)

    var nachwortIndex: Int? { tage.firstIndex { $0.nachwort } }

    /// Vor- oder Nachwort, je nach Frage.
    func sonderteilIndex(nachwort: Bool) -> Int? { nachwort ? nachwortIndex : vorwortIndex }

    /// Alle Sonderteile (Vorwort, Nachwort).
    var sonderteilIndizes: [Int] { tage.indices.filter { tage[$0].sonderteil } }

    static func alterszeile(person: String, alter: Int) -> String {
        let name = person.trimmingCharacters(in: .whitespacesAndNewlines)
        let wer = name.isEmpty ? "Du wirst" : "\(name) wird"
        switch alter {
        case ..<0: return ""
        case 0: return name.isEmpty ? "Willkommen auf der Welt" : "\(name) wird geboren"
        case 1: return "\(wer) 1 Jahr alt"
        default: return "\(wer) \(alter) Jahre alt"
        }
    }

    /// Der Text eines Kapitels, zusammengesetzt aus seinen Einträgen.
    func kapiteltext(_ beginn: Tagesdatum) -> String {
        kapiteleintraege(beginn).map(\.satz).joined(separator: "\n\n")
    }

    // Fotos, die zu keinem Tag gehören. Sie verschwinden nicht — sie stehen
    // in einer eigenen Ablage, und die App sagt, wie viele es sind. Ein
    // Foto, das beim Einlesen stillschweigend wegfällt, fällt erst auf,
    // wenn das Buch gedruckt ist.
    var heimatlose: [Foto] {
        let vergeben = Set(tage.flatMap(\.fotos))
        // Eine von Hand eingesetzte GRAFIK ist nicht heimatlos, sondern
        // steht genau da, wo jemand sie hingelegt hat (ab 1.0.61). Sie
        // gehört keinem Tag und soll auch keinem zugeordnet werden — in
        // der Ablage wäre sie eine Aufgabe, die es nicht gibt.
        return fotos.filter { !vergeben.contains($0.id) && !$0.grafik }
    }

    // WAS WIRKLICH UNTER DEM TITEL STEHT — an EINER Stelle aufgelöst.
    //
    // Gefragt von der Titelseite, vom Regal und von den Angaben im PDF.
    // Zwei Fassungen ergäben ein Buch, dessen Umschlag etwas anderes sagt
    // als seine Dateiangaben.
    var zeitraum: String {
        guard zeitraumZeigen else { return "" }
        if let eigen = zeitraumtext?.trimmingCharacters(in: .whitespacesAndNewlines),
           !eigen.isEmpty
        {
            return eigen
        }
        return gerechneterZeitraum
    }

    // Der Zeitraum aus den Tagen — der Vorschlag, der im Feld als
    // Platzhalter steht.
    //
    // **Gezählt werden nur die SICHTBAREN Tage** (ab 1.0.97): Ein
    // ausgeblendeter Tag kommt nicht ins Buch, und was nicht im Buch
    // steht, darf auch nicht auf seinem Titel stehen. Bis 1.0.96 zog ein
    // ausgeblendeter erster Tag den Zeitraum nach vorn, und zwar still —
    // die Seite, die ihn erklärte, war ja gerade weggenommen worden.
    var gerechneterZeitraum: String {
        let sichtbar = tage.filter { !$0.ausgeblendet && !$0.sonderteil }
        guard let erster = sichtbar.first?.datum, let letzter = sichtbar.last?.datum
        else { return "" }
        if erster == letzter { return erster.mittel }
        return "\(erster.kurz) bis \(letzter.mittel)"
    }

    // Wie viele Seiten die AUSGEGEBENE Datei hat. Gerechnet und nicht
    // gezählt (`seitenfolge` setzt dafür das Titelblatt), aber Zahl für
    // Zahl dieselbe Folge: der Buchblock samt Ausgleichsseite, dazu die
    // beiden Umschlagseiten, wenn der Umschlag ein eigener Bogen ist.
    //
    // Bis 1.0.59 stand hier eine eigene Rechnung, und die zählte AUCH
    // ausgeblendete Tage mit und die Ausgleichsseite nicht — im
    // Ausgabeblatt stand damit eine andere Zahl, als die Datei hinterher
    // Seiten hatte.
    var seitenzahl: Int { blockseiten + (hatRueckseite ? 2 : 0) }
}

// Der Vorrat zu `Reise.kapitelbeginn` (ab 1.0.61). Gesperrt, weil der
// Automat auch abseits des Hauptfadens rechnen kann.
enum Kapitelvorrat {
    static let sperre = NSLock()
    nonisolated(unsafe) static var raster: Zeitraster?
    nonisolated(unsafe) static var beginn: [Tagesdatum: Tagesdatum] = [:]
}
