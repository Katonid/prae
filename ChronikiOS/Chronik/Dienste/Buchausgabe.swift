import CoreGraphics
import Foundation
import PDFKit
import UIKit
import os

// WO IM BUCH EINE SEITE LIEGT (ab 1.0.52).
//
// Bis 1.0.51 gab es dafür nur die laufende Nummer, und die zählte den
// Umschlag mit: Rückseite 0, Titelseite 1, die erste Seite des Buchblocks
// also 2. Nach `Bogenlage` ist eine gerade Nummer eine LINKE Seite — und
// damit lag die erste wirkliche Buchseite links. Gemeldet 09/2026: „die
// erste wirkliche Seite im Fotobuch ist ja eine rechte Seite, also eine
// ungerade Seite. … Denn links von der Seite 1 wäre ja praktisch die
// Innenseite des Umschlags, die nicht bearbeitet bzw. bedruckt wird."
//
// Er hat recht, und es ist keine Geschmacksfrage, sondern Buchbinderei:
// Der Umschlag ist ein EIGENES Stück Papier und zählt im Buchblock nicht
// mit. Die Zählung trennt sich deshalb in zwei Angaben — wo eine Seite
// liegt (`teil`) und welche Zahl auf ihr steht (`nummer`).
enum Buchteil: String {
    /// Links auf dem AUSSENbogen des Umschlags (U4).
    case rueckseite
    /// Rechts auf dem Außenbogen (U1).
    case titel
    /// Links auf dem INNENbogen des Umschlags (U2) — die Innenseite des
    /// vorderen Deckels (ab 1.0.74).
    ///
    /// Legt man den Außenbogen flach hin, liegt links U4 und rechts U1.
    /// Dreht man ihn um, liegt links U2 (die Rückseite von U1) und rechts
    /// U3. Im aufgeschlagenen Buch liegt U2 damit links und die erste
    /// Innenseite rechts daneben — genau dort, wo bis 1.0.73 „Kommt von
    /// der Druckerei" stand.
    case innenVorn
    /// Rechts auf dem Innenbogen (U3) — die Innenseite des hinteren
    /// Deckels, im aufgeschlagenen Buch rechts neben der letzten Seite.
    case innenHinten
    /// Der Buchblock: alles, was gebunden wird.
    case innen
}

// Eine Seite des fertigen Buches samt ihrem Zusammenhang. Die Titelseite
// gehört zu keinem Tag — deshalb ist `tag` freiwillig und nicht etwa ein
// erfundener leerer Tag, den dann jede Auswertung wieder aussortieren muss.
// EQUATABLE, und das ist keine Formsache (ab 1.0.59): Die Bühne hängt
// `.equatable()` an jede Seitenfläche, damit die Zweifingergeste nicht
// sechzigmal in der Sekunde jede sichtbare Seite neu aufbaut. Dafür muss
// sich eine Seite mit ihrer Vorgängerin vergleichen lassen — Block für
// Block, denn genau daraus wird sie gezeichnet.
struct Buchseite: Identifiable, Equatable {
    var id: UUID { seite.id }
    var seite: Seite
    var tag: Reisetag?
    var teil: Buchteil = .innen
    /// Die gedruckte Seitenzahl. Sie zählt AUSSCHLIESSLICH den Buchblock,
    /// ab 1; eine Umschlagseite trägt 0 und keine Zahl auf dem Papier.
    var nummer: Int
    /// Die Stelle in der Seitenfolge, ab 0 — die einzige Angabe, die
    /// eindeutig UND ordenbar ist. Die Nummer ist es seit 1.0.52 nicht
    /// mehr: Rückseite und Titelseite tragen beide die 0, weil sie keine
    /// Seiten des Buchblocks sind. Wer damit einen Schlüssel bildet (die
    /// Bühne tut das, um zu wissen, welcher Tag oben im Bild steht), nimmt
    /// den Rang und nie die Nummer.
    var rang: Int = 0
    /// Die leere Seite, die den Buchblock auf eine gerade Zahl bringt
    /// (ab 1.0.60). Sie steht in KEINEM Tag — sie wird gerechnet, wie die
    /// Titelseite, und darf deshalb nirgends bearbeitet werden.
    var ausgleich: Bool = false

    /// Auf welchem BOGEN diese Seite liegt. 0 ist der Außenbogen des
    /// Umschlags, 1 der erste Bogen des aufgeschlagenen Buches.
    ///
    /// GESPEICHERT und nicht gerechnet (ab 1.0.74). Bis 1.0.73 folgte die
    /// Zahl allein aus der Seitennummer — das trug, solange der Umschlag
    /// nur seinen eigenen Bogen hatte. Seit U2 und U3 Inhalt tragen
    /// dürfen, liegt eine Umschlagseite mit auf einem Bogen des Buches
    /// (U2 links neben Seite 1, U3 rechts neben der letzten), und ihre
    /// Nummer ist 0 — daraus ließe sich der Bogen nicht mehr ableiten.
    /// Vergeben wird er dort, wo auch die Nummer vergeben wird: in
    /// `seitenfolge`, der einen Stelle für beides.
    var bogen: Int = 0

    /// Stehen U2 und U3 im INNENTEIL statt auf dem Umschlag? (ab 1.0.112)
    ///
    /// Vergeben in `seitenfolge`, wie Nummer und Bogen — die Buchseite
    /// kennt die Reise nicht, und jede Frage, die daran hängt (Maß,
    /// Satzspiegel, Datei), soll an der Seite selbst ablesbar sein.
    var imBlock: Bool = false

    /// Liegt diese Seite auf dem UMSCHLAGBOGEN? U2 und U3 tun das, außer
    /// sie gehören zum Innenteil (Saal Digital, `Umschlag.innenseitenImBlock`)
    /// — dann gelten für sie Maß, Anschnitt und Satzspiegel des Buchblocks,
    /// und sie stehen in dessen Datei.
    var amUmschlag: Bool { teil != .innen && !imBlock }

    /// Gehört diese Seite in die UMSCHLAGDATEI? (ab 1.0.99)
    ///
    /// Bis 1.0.98 fragte die Ausgabe an dieser Stelle `tag == nil` — und
    /// das war richtig, solange die einzigen Seiten ohne Tag die des
    /// Umschlags waren. Schmutztitel und Schlussseite tragen ebenfalls
    /// keinen und gehören trotzdem in den Buchblock; mit der alten Frage
    /// fielen sie aus dem Innenteil heraus, und zwar STILL: Die volle
    /// Datei filtert anders, dort standen sie — nur in der getrennten
    /// Ausgabe, also im Regelfall bei einem Umschlagbogen, fehlten sie.
    ///
    /// Gefragt wird deshalb POSITIV nach dem Bogen. Die eine Ausnahme ist
    /// die Titelseite ohne Umschlagbogen: Sie liegt dann als gewöhnliche
    /// Seite im Block und ist trotzdem allein der Umschlag — erkannt an
    /// ihrer Kennung und nicht daran, dass ihr etwas fehlt.
    var zurUmschlagdatei: Bool {
        amUmschlag || seite.id == Layoutautomat.titelseitenKennung
    }

    /// Ob diese Seite im aufgeschlagenen Buch RECHTS liegt. Die eine
    /// Stelle, an der das entschieden wird — gefragt von der Paarung, vom
    /// Hintergrund über die Doppelseite und von der Druckprüfung.
    var liegtRechts: Bool {
        switch teil {
        case .rueckseite: return false
        case .titel: return true
        // U2 ist die Innenseite des VORDEREN Deckels und liegt damit
        // links, U3 die des hinteren und liegt rechts — dieselbe Lage wie
        // im aufgeschlagenen Buch, und genau die, die bis 1.0.73 leer war.
        case .innenVorn: return false
        case .innenHinten: return true
        case .innen: return Bogenlage.rechts(nummer)
        }
    }

    var bogennummer: Int { bogen }

    /// Der Hintergrund des KAPITELS dieser Seite (ab 1.0.48) — vergeben in
    /// `seitenfolge`, wie Nummer und Bogen, weil erst dort feststeht, wer
    /// neben wem liegt. Leer heißt: Es gilt der des Buches.
    var kapitelgrund: Seitenhintergrund?

    /// DIE EINE STELLE, an der entschieden wird, was hinter dieser Seite
    /// liegt: die Seite selbst, sonst ihr Kapitel, sonst das Buch. Bis
    /// 1.0.47 stand `seite.hintergrund ?? gestaltung.hintergrund` an vier
    /// Stellen (Bühne, PDF, Druckprüfung, Ausgabegüte) — mit dem Kapitel
    /// dazwischen wäre jede davon eine Gelegenheit gewesen, es zu vergessen.
    func grund(_ buch: Seitenhintergrund) -> Seitenhintergrund {
        seite.hintergrund ?? kapitelgrund ?? buch
    }

    /// An welcher Seite diese Seite gebunden wird (ab 1.0.76).
    ///
    /// Gebraucht vom Sicherheitsabstand: Eine Druckerei verlangt innen
    /// mehr als außen, weil im Falz ein Streifen verschwindet — und
    /// welche Seite innen liegt, hängt an der laufenden Seitenzahl.
    /// Entschieden wird das über `liegtRechts`, also über die eine Stelle,
    /// die es ohnehin weiß.
    ///
    /// Der AUSSENbogen des Umschlags hat keinen Bund: Er wird umgelegt und
    /// nicht gebunden. U2 und U3 haben einen — sie liegen im
    /// aufgeschlagenen Buch neben der ersten und der letzten Seite.
    /// Auf dem AUSSENbogen des Umschlags: an welcher Kante der Rücken
    /// liegt (ab 1.0.67, für das Gelenk). Titelseite links, Rückseite
    /// rechts; jede andere Seite `.ohne`.
    var rueckenlage: Bundlage {
        switch teil {
        case .titel: return .links
        case .rueckseite: return .rechts
        default: return .ohne
        }
    }

    var bundlage: Bundlage {
        switch teil {
        case .rueckseite, .titel: return .ohne
        default: return liegtRechts ? .links : .rechts
        }
    }

    /// Wie diese Seite heißt — unter ihrem Blatt auf der Bühne und in
    /// jedem Befund. An EINER Stelle, weil „Seite 0" unter der Rückseite
    /// genau der Satz wäre, den 1.0.52 abstellt.
    var kurzname: String {
        switch teil {
        case .rueckseite: return "Umschlag: Rückseite"
        case .titel: return "Umschlag: Titelseite"
        case .innenVorn: return "Umschlag innen vorn (U2)"
        case .innenHinten: return "Umschlag innen hinten (U3)"
        case .innen:
            if seite.id == Reise.schmutztitelKennung { return "Schmutztitel (Seite \(nummer))" }
            if seite.id == Reise.schlussseitenKennung { return "Schlussseite (Seite \(nummer))" }
            return tag == nil ? "Titelseite" : "Seite \(nummer)"
        }
    }
}

extension Reise {
    // Ob auf DIESER Seite ein Wasserzeichen liegt — gefragt von der
    // Ansicht und vom PDF. Eine zweite Fassung dieser Prüfung ergäbe eine
    // Vorschau, die etwas anderes zeigt als der Druck.
    func wasserzeichen(fuer buchseite: Buchseite) -> Wasserzeichen? {
        guard let zeichen = gestaltung.wasserzeichen, zeichen.gueltig else { return nil }
        // AUF SCHMUTZTITEL UND SCHLUSSSEITE LIEGT NIE EINES (ab 1.0.98).
        // Sie sind ausdrücklich weiß — das ist ihr ganzer Sinn; ein
        // Zeichen darauf wäre genau das, was der Nutzer dort nicht haben
        // wollte. Die Prüfung steht VOR der Umschlagregel: Beide tragen
        // keinen Tag, sind aber keine Umschlagseiten.
        if buchseite.seite.id == Reise.schmutztitelKennung { return nil }
        if buchseite.seite.id == Reise.schlussseitenKennung { return nil }
        // Kein Tag heißt Umschlag — Titelseite oder Rückseite.
        if buchseite.tag == nil, !zeichen.aufTitelblatt { return nil }
        return zeichen
    }

    // WAS AUF DIESER SEITE IN DEN SICHERHEITSABSTAND RAGT (ab 1.0.76).
    //
    // An EINER Stelle, weil es an dreien gebraucht wird: von der Seite
    // (orange Marke um den Block), von der Bühne (die Zeile unter dem
    // Blatt) und von der Druckprüfung (die Zahl fürs ganze Buch). Drei
    // Fassungen derselben Prüfung fänden irgendwann Verschiedenes, und
    // dann meldete die eine etwas, das die andere nicht zeigt.
    //
    // **Randabfallende Blöcke sind ausgenommen, und zwar ohne Ausnahme.**
    // Sie SOLLEN über die Kante laufen; sie zu melden hieße, das als
    // Fehler auszugeben, was richtig ist — und nach der dritten falschen
    // Marke sieht niemand mehr hin.
    // ÜBER DIE SCHNITTKANTE HINAUS — und nicht randabfallend (ab 1.0.81).
    //
    // Ansage des Nutzers, 09/2026: „Ich möchte ab jetzt, dass ein Element,
    // was in den Beschnittbereich oder den Sicherheitsbereich hineinragt,
    // mit einem noch besser zu sehenden Rand versehen wird."
    //
    // Den Sicherheitsabstand prüft die App seit 1.0.76; den ANSCHNITT nicht
    // — und das ist der teurere der beiden Fälle: Ein Block, der über die
    // Schnittkante ragt, wird im gedruckten Buch ANGESCHNITTEN. Bisher fiel
    // das erst am Papier auf.
    //
    // **Randabfallende Blöcke sind ausgenommen, und zwar ohne Ausnahme.**
    // Sie SOLLEN über die Kante laufen; sie zu melden hieße, das als Fehler
    // auszugeben, was richtig ist — und nach der dritten falschen Marke
    // sieht niemand mehr hin. Dieselbe Regel wie beim Sicherheitsabstand.
    func ueberDerSchnittkante(_ buchseite: Buchseite) -> [Block] {
        // Die FLÄCHE DIESER SEITE (ab 1.0.67) — auf dem Umschlag dessen
        // Hälfte, nicht das Format des Buches.
        let seite = CGRect(origin: .zero, size: flaeche(buchseite).groesse)
        return buchseite.seite.bloecke.filter { block in
            guard !block.randabfallend else { return false }
            return Reise.ragtHinaus(block.umriss(gestaltung), aus: seite)
        }
    }

    // EINE ECKE GENÜGT — und gemessen wird ein Zehntelpunkt (ab 1.0.83).
    //
    // Gefragt wird, ob der gezeichnete Umriss (`Block.umriss`: Fotorand
    // und Drehung eingerechnet) irgendwo aus der Fläche herausragt. Die
    // Nachsicht lag bis 1.0.82 bei einem halben Punkt — das klingt nach
    // nichts und ist an genau dieser Stelle zu viel: Gefangen wird beim
    // Schieben mit `6 / massstab` Toleranz (`Einrasten`), und damit parkt
    // ein Block regelmäßig GENAU auf einer Linie. Ein halber Punkt
    // Nachsicht dahinter heißt: Er darf ein Stück hineinragen, ohne dass
    // etwas gemeldet wird. Ein Zehntelpunkt ist das, was eine
    // Gleitkommarechnung braucht, und sonst nichts.
    static let randnachsicht: Double = 0.1

    static func ragtHinaus(_ umriss: CGRect, aus flaeche: CGRect) -> Bool {
        let luft = randnachsicht
        return umriss.minX < flaeche.minX - luft || umriss.minY < flaeche.minY - luft
            || umriss.maxX > flaeche.maxX + luft || umriss.maxY > flaeche.maxY + luft
    }

    /// Beides zusammen — für die Marke auf der Seite und für die Zeile
    /// unter dem Blatt. Ein Block, der über die Schnittkante ragt, liegt
    /// ohnehin auch im Sicherheitsabstand; gezählt wird er einmal.
    func amRandGefaehrdet(_ buchseite: Buchseite) -> [Block] {
        var gesehen = Set<UUID>()
        var liste: [Block] = []
        for block in ueberDerSchnittkante(buchseite) + imSicherheitsabstand(buchseite)
        where gesehen.insert(block.id).inserted {
            liste.append(block)
        }
        return liste
    }

    func imSicherheitsabstand(_ buchseite: Buchseite) -> [Block] {
        guard let zone = schutzzone(buchseite) else { return [] }
        return buchseite.seite.bloecke.filter { block in
            guard !block.randabfallend else { return false }
            return Reise.ragtHinaus(block.umriss(gestaltung), aus: zone)
        }
    }

    var automat: Layoutautomat {
        var werkzeug = Layoutautomat(format: format, gestaltung: gestaltung, typografie: typografie,
                                     stil: buchstil, fotoIndex: fotoIndex, umschlag: umschlag)
        // KAPITELWEISE (ab 1.0.8): die Texteinträge je Kapitel, damit der
        // Satz sie nach ihrem Datum zwischen die Fotos stellen kann.
        var texte: [Tagesdatum: [Texteintrag]] = [:]
        let fk = fotoKapitel
        for eintrag in eintraege {
            texte[eintragKapitel(eintrag, fotoKapitel: fk), default: []].append(eintrag)
        }
        for k in texte.keys { texte[k]?.sort { $0.zeit < $1.zeit } }
        werkzeug.kapiteltexte = texte
        // Goldstrich nur über Texten, die ihn wollen (ab 1.0.36).
        werkzeug.mitStrich = Set(eintraege.filter { $0.strichZeigen && $0.foto == nil }
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
        // Geburtstage je Kapitel (ab 1.0.30).
        if geburtstag != nil {
            for tag in tage { if let gb = geburtstagIm(tag) { werkzeug.geburtstage[tag.datum] = gb } }
        }
        return werkzeug
    }

    // DIE LETZTE SEITE EINES BUCHES IST EINE LINKE (ab 1.0.60).
    //
    // Ansage des Nutzers, 09/2026: „Natürlich muss die letzte Seite des
    // Buches eine linke Seite sein, also eine gerade Seitenzahl haben. Ist
    // das bei den erstellten Seiten nicht der Fall, dann musst du bitte
    // noch eine zusätzliche Seite anlegen."
    //
    // Das ist keine Vorliebe, sondern Buchbinderei: Ein Blatt hat zwei
    // Seiten, also hat ein gebundener Block immer eine GERADE Zahl davon.
    // Bis 1.0.59 hat die App den Fall nur GEMELDET („die letzte Seite hat
    // keine Rückseite") — gemeldet wird ein Zustand, den man ändern kann;
    // diesen kann man nicht ändern, das Papier ist ja da. Die Frage ist
    // allein, ob die letzte Seite im PDF steht oder ob der Druckdienst sie
    // stillschweigend anhängt, und das Zweite ist eine Seite, die niemand
    // gesehen hat.
    static func brauchtAusgleich(_ blockseiten: Int) -> Bool {
        blockseiten > 0 && blockseiten % 2 == 1
    }

    // Die Kennung der Ausgleichsseite ist FEST und wird nicht gewürfelt.
    // Sie wird bei jedem Durchgang neu gebaut, und eine neue Kennung je
    // Durchgang risse der Bühne die Identität ihrer Zeile weg: `ForEach`
    // und `scrollTo` hängen daran, und `.equatable()` verglich ab 1.0.59
    // jedes Mal etwas anderes. Dieselbe Überlegung wie beim gemerkten
    // Titelblatt.
    static let ausgleichsseitenKennung =
        UUID(uuidString: "5EEE0000-0000-4000-A000-000000000001")!

    // Dieselbe Überlegung für die beiden Auffüllseiten (ab 1.0.98): Sie
    // werden gerechnet, tragen aber eigene Felder — und an der Kennung
    // hängen `ForEach`, `scrollTo`, das Papierkorn, die Lage des
    // Wasserzeichens und die Frage, zu welcher Fläche ein Block gehört.
    static let schmutztitelKennung =
        UUID(uuidString: "5EEE0000-0000-4000-A000-000000000002")!
    static let schlussseitenKennung =
        UUID(uuidString: "5EEE0000-0000-4000-A000-000000000003")!

    /// Die beiden Auffüllseiten OHNE Satz.
    ///
    /// Sie sind die eine Stelle, an der Kennung, Hintergrund und
    /// „keine Seitenzahl" stehen — `Layoutautomat.schmutztitel` legt nur
    /// noch seine Blöcke hinein. Zwei Fassungen ergäben eine Seite, die
    /// in der Prüfung anders aussieht als im Druck; und gebraucht wird
    /// die Hülle wirklich: Wer nur wissen will, WO eine Seite liegt und
    /// welchen Grund sie trägt, soll dafür keine CoreText-Messung
    /// bezahlen.
    ///
    /// WEISS, ausdrücklich (Ansage des Nutzers, 09/2026: „Der Hintergrund
    /// soll diesmal weiß sein."). Ein Buch mit farbigem Papier oder einem
    /// Hintergrundbild bekommt hier trotzdem ein weißes Blatt — genau das
    /// ist ein Schmutztitel.
    static let leererSchmutztitel = Seite(id: Reise.schmutztitelKennung,
                                          hintergrund: .weiss,
                                          ohneSeitenzahl: true)
    static let leereSchlussseite = Seite(id: Reise.schlussseitenKennung,
                                         hintergrund: .weiss,
                                         ohneSeitenzahl: true)

    // Wie viele Seiten der BUCHBLOCK hat — das, was gebunden wird, samt
    // der Ausgleichsseite und samt der Titelseite, wenn die kein eigener
    // Umschlagbogen ist. Gerechnet und nicht gezählt: `seitenfolge` setzt
    // dafür das Titelblatt, und das kostet zwei CoreText-Messungen; diese
    // Zahl wird aber in jedem Ansichtskörper gebraucht, der die
    // Rückenbreite zeigt.
    var blockseiten: Int {
        var anzahl = tage.filter { !$0.ausgeblendet }.reduce(0) { $0 + $1.seiten.count }
        // Ohne Umschlagbogen ist die Titelseite die gewöhnliche Seite 1 —
        // sie wird mitgebunden und zählt für den Rücken mit. Bis 1.0.59
        // fehlte sie in dieser Zahl, und der Rücken war um ein halbes
        // Blatt zu dünn gerechnet.
        if titelseite, !hatRueckseite { anzahl += 1 }
        // ZWEI SEITEN WANDERN AUF DEN UMSCHLAG (ab 1.0.74) — und damit aus
        // dem Buchblock heraus. Das ist nicht bloß Kosmetik: An dieser
        // Zahl hängt die RÜCKENBREITE, und ein Rücken, der zwei Seiten zu
        // dick gerechnet ist, passt nicht auf das gebundene Buch.
        //
        // **Außer sie gehören zum Innenteil** (ab 1.0.112): Bei Saal Digital
        // stehen U2 und U3 in der Datei des Innenteils und zählen in seiner
        // Seitenzahl mit — und an genau dieser Zahl hängt seine
        // Rückentabelle.
        if umschlagTraegtInhalt, !umschlag.innenseitenImBlock { anzahl = max(0, anzahl - 2) }
        // SCHMUTZTITEL UND SCHLUSSSEITE ZÄHLEN MIT (ab 1.0.98) — genau
        // dafür gibt es sie. Sie stehen VOR dem Ausgleich in der
        // Rechnung: Der bringt den Block auf eine gerade Zahl und muss
        // deshalb zuletzt rechnen.
        if schmutztitel { anzahl += 1 }
        if schlussseite { anzahl += 1 }
        if Reise.brauchtAusgleich(anzahl) { anzahl += 1 }
        return anzahl
    }

    // Wie viele Seiten der INNENTEIL hat — ohne Umschlag. Das ist die
    // Zahl, aus der die Rückenbreite folgt.
    var innenseiten: Int { blockseiten }

    // Die RÜCKSEITE des Buches, sobald der Umschlag als Bogen gilt. Sie
    // trägt die Nummer 0 und liegt damit nach `Bogenlage` links — die
    // Doppelseitenansicht paart den Umschlagbogen dadurch von selbst
    // richtig, ohne eine zweite Regel daneben.
    var hatRueckseite: Bool { titelseite && umschlag.alsBogen }

    // WELCHES MASS FÜR DIESE SEITE GILT (ab 1.0.91).
    //
    // Auf dem Umschlagbogen ist es ein anderes als im Buchblock — der
    // Bezug eines Hardcovers ist größer als der Block, und die Druckerei
    // nennt beides getrennt. Aufgelöst wird es an EINER Stelle
    // (`Umschlagmass`), gefragt von der Bühne, vom PDF und von der
    // Druckprüfung; drei Fassungen ergäben drei Geometrien.
    //
    // Es gilt für JEDE Seite des Umschlagbogens, also auch für U2 und U3:
    // Zwei Hälften und der Rücken müssen zusammen den Bogen ergeben, den
    // die Datei beschreibt. Trägt der Umschlag innen INHALT, sind das
    // Seiten, die der Layoutautomat für den Buchblock gesetzt hat — die
    // Druckprüfung sagt das, statt es zu verschweigen.
    func flaeche(_ buchseite: Buchseite) -> Seitenformat {
        buchseite.amUmschlag
            ? Umschlagmass.seitenformat(format, umschlag: umschlag)
            : format
    }

    /// Der Anschnitt DIESER Seite, in Punkten.
    func anschnittPt(_ buchseite: Buchseite) -> Double {
        buchseite.amUmschlag
            ? Umschlagmass.anschnittPt(gestaltung, umschlag: umschlag)
            : gestaltung.anschnittPt
    }

    /// Die Schutzzone DIESER Seite, `nil` ohne Sicherheitsabstand (ab
    /// 1.0.67 die einzige Stelle, die das entscheidet — Bühne, Marke und
    /// Druckprüfung fragen hier). Auf dem Umschlag die des Umschlags: eigene
    /// Fläche, eigener Abstand, am Rücken das Gelenk.
    func schutzzone(_ buchseite: Buchseite) -> CGRect? {
        if buchseite.teil == .titel || buchseite.teil == .rueckseite {
            return Umschlagmass.schutzzone(format, gestaltung: gestaltung, umschlag: umschlag,
                                           ruecken: buchseite.rueckenlage)
        }
        guard gestaltung.hatSicherheitsabstand else { return nil }
        return gestaltung.schutzzone(flaeche(buchseite), bund: buchseite.bundlage)
    }

    /// Der Satzspiegel DIESER Seite. Auf dem Umschlag der des Umschlags —
    /// er nimmt dessen eigenen Rand und nie den Bundsteg, denn ein
    /// Umschlag wird umgelegt und nicht gebunden.
    func satzspiegel(_ buchseite: Buchseite) -> CGRect {
        buchseite.amUmschlag
            ? Umschlagmass.satzspiegel(format, gestaltung: gestaltung, umschlag: umschlag,
                                       ruecken: buchseite.rueckenlage)
            : gestaltung.satzspiegel(format)
    }

    // DIE SEITENFOLGE — und die Nummerierung dahinter — steht an GENAU
    // EINER Stelle.
    //
    // Sie wird von zwei Enden gebraucht: von der Ausgabe (hier) und von
    // der Bühne (`Reisewerk.seitenfolge`, die sich die gesetzten
    // Umschlagseiten merkt, weil ihr Satz zwei CoreText-Messungen kostet
    // und der Körper einer Ansicht oft läuft). Bis 1.0.51 stand die
    // Zählung deshalb ZWEIMAL da — und genau so etwas läuft auseinander.
    // Hereingereicht werden deshalb die fertigen Umschlagseiten; wer sie
    // setzt, entscheidet der Aufrufer.
    // EIGENE FELDER AUF EINER GERECHNETEN SEITE (ab 1.0.64).
    //
    // Titelseite und Rückseite werden bei jedem Durchgang neu gesetzt; ein
    // Block, den jemand hineinschriebe, wäre beim nächsten Mal weg. Was
    // der Nutzer dort anlegt, liegt deshalb am UMSCHLAG
    // (`Umschlag.titelbloecke`, `.rueckbloecke`) und wird hier angehängt —
    // an EINER Stelle, gefragt vom Bildschirm und vom PDF. Zwei Fassungen
    // ergäben eine Vorschau, die anders aussieht als die Datei, und der
    // Unterschied fiele erst beim Drucker auf.
    //
    // Angehängt, also OBEN: Ein eigenes Feld auf einem randabfallenden
    // Titelfoto wäre darunter unsichtbar.
    private func mitEigenen(_ seite: Seite, _ bloecke: [Block]) -> Seite {
        guard !bloecke.isEmpty else { return seite }
        var mit = seite
        mit.bloecke += bloecke
        return mit
    }

    // ALLE INHALTSSEITEN in einer Liste, samt ihrem Tag — die Grundlage
    // für die Frage, welche davon auf U2 und U3 wandern (ab 1.0.74).
    private var inhaltsseiten: [(seite: Seite, tag: Reisetag)] {
        var liste: [(Seite, Reisetag)] = []
        for tag in tage where !tag.ausgeblendet {
            for seite in tag.seiten { liste.append((seite, tag)) }
        }
        return liste.map { (seite: $0.0, tag: $0.1) }
    }

    // TRÄGT DER UMSCHLAG INNEN INHALT? (ab 1.0.74)
    //
    // Nur wenn es einen Umschlagbogen gibt, die Innenseiten mitgeliefert
    // werden UND der Nutzer es eingestellt hat — und nur, wenn genug
    // Seiten da sind. Bei zwei Inhaltsseiten wären nach dem Abzweigen
    // null übrig: ein Buch ohne Buchblock, das sich nicht binden lässt.
    var umschlagTraegtInhalt: Bool {
        hatRueckseite && umschlag.innenseitenBogen && umschlag.innenseitenInhalt
            && inhaltsseiten.count >= 4
    }

    // `schmutzblatt` wird wie das Titelblatt HEREINGEREICHT und nicht
    // hier gerechnet: Sein Satz kostet CoreText-Messungen, und
    // `Reisewerk` merkt es sich zusammen mit den beiden Umschlagseiten —
    // der Körper einer Ansicht läuft oft (die Lehre aus 1.0.15).
    //
    // **Es hat KEINEN Vorgabewert, und das ist Absicht** (ab 1.0.99). Mit
    // `= nil` wird aus „vergessen" ein Buch, dem eine Seite fehlt und das
    // ab dort um eine Stelle verrutscht — ohne Fehler, ohne Meldung. Genau
    // das war die Druckprüfung von 1.0.98. Wer den Satz nicht braucht,
    // reicht `Reise.leererSchmutztitel` herein; wer ihn braucht, den
    // gesetzten.
    func seitenfolge(titelblatt: Seite?, rueckblatt: Seite?,
                     schmutzblatt: Seite?) -> [Buchseite]
    {
        var folge: [Buchseite] = []
        if hatRueckseite, let rueckblatt {
            folge.append(Buchseite(seite: mitEigenen(rueckblatt, umschlag.rueckbloecke),
                                   tag: nil, teil: .rueckseite, nummer: 0))
        }
        var nummer = 1
        if titelseite, let titelblatt {
            // GILT DER UMSCHLAG ALS BOGEN, gehört die Titelseite ihm und
            // nicht dem Buchblock: Sie wird auf denselben Bogen gedruckt
            // wie Rückseite und Rücken, und die Zählung des Buches fängt
            // dahinter bei 1 an. Ohne Bogen ist sie die gewöhnliche erste
            // Seite — und liegt als ungerade Nummer ebenfalls rechts.
            let amBogen = hatRueckseite
            folge.append(Buchseite(seite: mitEigenen(titelblatt, umschlag.titelbloecke),
                                   tag: nil,
                                   teil: amBogen ? .titel : .innen,
                                   nummer: amBogen ? 0 : nummer))
            if !amBogen { nummer += 1 }
        }
        // DIE ERSTE UND DIE LETZTE INHALTSSEITE DÜRFEN AUF DEN UMSCHLAG
        // (ab 1.0.74).
        //
        // Ansage des Nutzers, 09/2026: „Die von mir beauftragte Druckerei
        // schafft es offenbar auch, die Innenseiten des Umschlages bereits
        // zu bedrucken. Das heißt, ich könnte zwei Seiten insgesamt am
        // Dokument sparen … Dadurch würden sich aber alle Seiten innerhalb
        // des Dokumentes verschieben. Eine linke Seite würde zur rechten
        // bzw. umgekehrt."
        //
        // **Er hat recht, und es folgt aus der Buchbinderei.** Bis 1.0.73
        // lag die erste Inhaltsseite rechts (Seite 1 ist ein Recto), links
        // davon die leere Innenseite des Deckels. Wandert diese erste
        // Seite auf U2, rückt alles Folgende um eine Stelle vor: Was
        // rechts lag, liegt links, und was gegenüberlag, liegt es nicht
        // mehr. Nichts davon muss eigens gebaut werden — es fällt aus
        // dieser Schleife heraus, weil `nummer` erst bei der dritten
        // Inhaltsseite bei 1 anfängt.
        let alle = inhaltsseiten
        let aufUmschlag = umschlagTraegtInhalt
        let block = aufUmschlag ? Array(alle.dropFirst().dropLast()) : alle
        if aufUmschlag, let erste = alle.first {
            var u2 = Buchseite(seite: erste.seite, tag: erste.tag,
                               teil: .innenVorn, nummer: 0)
            u2.imBlock = umschlag.innenseitenImBlock
            folge.append(u2)
        }
        // DER SCHMUTZTITEL STEHT VOR ALLEM ANDEREN (ab 1.0.98) — also
        // hinter der Titelseite und vor dem ersten Tag. Er zählt als
        // Innenseite: Genau dafür gibt es ihn.
        //
        // Seine eigenen Felder werden hier angehängt, wie beim Umschlag
        // seit 1.0.64. Einen TAG hat er nicht — er gehört dem Buch und
        // nicht einem Tag; `kurzname` nennt ihn deshalb bei seinem Namen,
        // statt ihn für die Titelseite zu halten.
        if schmutztitel, let blatt = schmutzblatt {
            folge.append(Buchseite(seite: mitEigenen(blatt, schmutztitelbloecke),
                                   tag: nil, teil: .innen, nummer: nummer))
            nummer += 1
        }
        var letzterTag: Reisetag?
        for eintrag in block {
            folge.append(Buchseite(seite: eintrag.seite, tag: eintrag.tag,
                                   teil: .innen, nummer: nummer))
            nummer += 1
            letzterTag = eintrag.tag
        }
        // Die Ausgleichsseite: leer, ohne Seitenzahl, mit dem Hintergrund
        // des Buches — und sie gehört dem LETZTEN Tag. Ohne Tag hielte
        // `wasserzeichen(fuer:)` sie für eine Umschlagseite und
        // `kurzname` nennte sie „Titelseite"; mit ihm ist sie schlicht
        // die letzte Seite dieses Tages, und die Bühne springt beim
        // Blättern an die richtige Stelle.
        // DIE SCHLUSSSEITE IST DIE LETZTE — vor dem Ausgleich, denn der
        // bringt den Block auf eine gerade Zahl und muss deshalb zuletzt
        // rechnen.
        if schlussseite {
            // NICHT über `automat` (ab 1.0.59): Der baut bei jedem Aufruf
            // ein Verzeichnis ALLER Fotos und ordnet ALLE Einträge — und
            // `seitenfolge` läuft bei jedem Zeichnen der Bühne, mehrmals.
            // Die Schlussseite ist ohnehin immer dieselbe leere Seite.
            let blatt = Reise.leereSchlussseite
            folge.append(Buchseite(seite: mitEigenen(blatt, schlussbloecke),
                                   tag: nil, teil: .innen, nummer: nummer))
            nummer += 1
        }
        if Reise.brauchtAusgleich(nummer - 1), let letzterTag {
            let leer = Seite(id: Reise.ausgleichsseitenKennung, bloecke: [],
                             ohneSeitenzahl: true)
            folge.append(Buchseite(seite: leer, tag: letzterTag, teil: .innen,
                                   nummer: nummer, ausgleich: true))
            nummer += 1
        }
        // U3 kommt ganz zuletzt — im aufgeschlagenen Buch rechts neben der
        // letzten Seite des Blocks.
        if aufUmschlag, let letzte = alle.last {
            var u3 = Buchseite(seite: letzte.seite, tag: letzte.tag,
                               teil: .innenHinten, nummer: 0)
            u3.imBlock = umschlag.innenseitenImBlock
            folge.append(u3)
        }
        // DER BOGEN WIRD HIER VERGEBEN, wo auch die Nummer vergeben wird.
        // Für den Buchblock folgt er aus der Nummer; die beiden
        // Umschlaginnenseiten erben ihn von ihrer Nachbarin — U2 vom
        // ersten Bogen des Buches, U3 vom letzten. Ohne das läge U2 auf
        // Bogen 0 und damit neben der TITELSEITE, und die
        // Doppelseitenansicht zeigte eine Paarung, die es im Buch nicht
        // gibt.
        let letzterBogen = folge.filter { $0.teil == .innen }
            .map { Bogenlage.bogen($0.nummer) }.max() ?? 1
        for (stelle, seite) in folge.enumerated() {
            folge[stelle].rang = stelle
            switch seite.teil {
            case .rueckseite, .titel: folge[stelle].bogen = 0
            case .innenVorn: folge[stelle].bogen = 1
            case .innenHinten: folge[stelle].bogen = letzterBogen
            case .innen: folge[stelle].bogen = Bogenlage.bogen(seite.nummer)
            }
        }
        kapitelgruendeVergeben(&folge)
        return folge
    }

    // KAPITELHINTERGRÜNDE (ab 1.0.48).
    //
    // Der Außenbogen folgt dem Umschlag und bekommt keinen. Alle anderen
    // Seiten eines Kapitels tragen dessen Hintergrund.
    //
    // **Der Bogen am Kapitelwechsel.** Beginnt ein Kapitel auf einer
    // RECHTEN Seite, liegt links daneben noch die letzte Seite des
    // vorigen. Gingen dann beide Bilder „über die Doppelseite", zeigte
    // jede Seite die Hälfte eines ANDEREN Bildes — im aufgeschlagenen Buch
    // ein harter Schnitt mitten im Bild. Auf einem solchen Bogen füllt
    // deshalb jede Seite IHR Bild für sich. Das gilt nur, wenn ein
    // Kapitelhintergrund den Unterschied macht; einen von Hand gesetzten
    // Seitenhintergrund rührt das nicht an (den meldet die Druckprüfung).
    private func kapitelgruendeVergeben(_ folge: inout [Buchseite]) {
        let buch = gestaltung.hintergrund
        var jeBogen: [Int: [Int]] = [:]
        for stelle in folge.indices {
            guard folge[stelle].teil != .rueckseite, folge[stelle].teil != .titel else { continue }
            folge[stelle].kapitelgrund = folge[stelle].tag?.hintergrund
            if folge[stelle].bogen > 0 { jeBogen[folge[stelle].bogen, default: []].append(stelle) }
        }
        for stellen in jeBogen.values where stellen.count == 2 {
            let a = stellen[0], b = stellen[1]
            guard folge[a].kapitelgrund != nil || folge[b].kapitelgrund != nil,
                  folge[a].grund(buch) != folge[b].grund(buch) else { continue }
            for s in [a, b] where folge[s].seite.hintergrund == nil {
                var eigen = folge[s].grund(buch)
                eigen.ueberDoppelseite = false
                folge[s].kapitelgrund = eigen
            }
        }
    }

    var seitenfolge: [Buchseite] {
        seitenfolge(
            titelblatt: titelseite
                ? automat.titelseite(titel: titel, untertitel: untertitel,
                                     zeitraum: zeitraum, titelfoto: titelfoto)
                : nil,
            rueckblatt: hatRueckseite
                ? automat.rueckseite(text: umschlag.rueckseitentext,
                                     foto: umschlag.rueckseitenfoto)
                : nil,
            schmutzblatt: schmutztitel ? gesetzterSchmutztitel : nil
        )
    }

    /// Der gerechnete Schmutztitel — an EINER Stelle, gefragt vom
    /// bequemen Zugang hier und von `Reisewerk`, das ihn sich merkt.
    var gesetzterSchmutztitel: Seite {
        automat.schmutztitel(titel: titel, untertitel: untertitel, zeitraum: zeitraum)
    }
}

// Schreibt das Buch als PDF — druckfertig.
//
// Nicht über `UIGraphicsPDFRenderer`, sondern über einen `CGContext`
// unmittelbar. Der Unterschied ist genau eine Sache, und die entscheidet
// beim Druckdienst: Nur so lassen sich **TrimBox und BleedBox** setzen.
// Daran erkennt die Druckerei, wo das Endformat aufhört und wo der
// Anschnitt beginnt; ohne sie nimmt sie die Seite für das Endformat und
// schneidet drei Millimeter Bild weg.
enum Buchausgabe {
    enum Fehler: LocalizedError {
        case keineSeiten
        case schreibfehler(String)

        var errorDescription: String? {
            switch self {
            case .keineSeiten: return "Diese Reise hat noch keine Seiten."
            case let .schreibfehler(grund): return "Das PDF ließ sich nicht schreiben: \(grund)"
            }
        }
    }

    // DIE SPUR BIS ZUM EINZELNEN BILD (ab 1.0.78, Befund des Nutzers
    // 12/2026 mit 1.0.77: „PDF schreiben (Innenteil): Seite 132 von 392 —
    // 7 Foto(s)" bei „noch 4489 MB frei"). Der Speicher war also nicht
    // knapp, als die Seite begann; was auf ihr abstürzt, sagt erst eine
    // Spur je Block. `spurSeite` setzt die Seitenschleife, `spur` hängt
    // den Schritt darunter und den tiefsten freien Speicher des Laufs.
    nonisolated(unsafe) static var spurSeite: String?
    nonisolated(unsafe) static var tiefsterSpeicher = Int.max
    // Gesetzt von `Ausgabewache`, solange die App im Hintergrund ist.
    nonisolated(unsafe) static var imHintergrundSeit: Date?

    static func spur(_ schritt: String) {
        guard let kopf = spurSeite else { return }
        let frei = Int(os_proc_available_memory())
        if frei > 0 { tiefsterSpeicher = min(tiefsterSpeicher, frei) }
        let tief = tiefsterSpeicher == Int.max ? "" : " \u{00B7} tiefster Stand \(tiefsterSpeicher / 1_048_576) MB"
        var lage = ""
        if let seit = imHintergrundSeit {
            lage = " \u{00B7} App im Hintergrund seit \(Int(Date().timeIntervalSince(seit))) s"
        }
        Absturzspur.beginnt(kopf + tief + lage + "\n" + schritt)
    }

    // WIE VOLL DIE PLATTE IST (ab 1.0.79, dritter Befund des Nutzers
    // 12/2026 mit 1.0.77: „Seite 160 von 392" bei „noch 4430 MB frei" —
    // und: „dass die App auch vor dem letzten Umbau nicht in den
    // Hintergrund gegangen ist, weil ich sie wach gehalten hatte").
    // Drei Abbrüche zwischen Seite 132 und 177, der Arbeitsspeicher jedes
    // Mal unverändert, die App im Vordergrund. Was in dieser Zeit
    // gleichmäßig wächst, ist die DATEI: rund 400 Seiten mit 1616 Fotos
    // in Druckgüte sind mehrere Gigabyte, geschrieben ins temporäre
    // Verzeichnis eines iPads, auf dem das Buch selbst schon über 7 GB
    // belegt. Ob die Platte voll läuft, war **aus den Befunden
    // geschlossen** — und ist gleich danach widerlegt (217 GB frei).
    // Beides bleibt in der Spur: Die DATEIGRÖSSE je Seite zeigt, ob die
    // Abbrüche an einer festen Größe hängen (etwa 4 GB). Bei weniger als
    // 400 MB Platz bricht die Ausgabe mit einer Meldung ab, statt die
    // App sterben zu lassen.
    // DIE SEITEN WERDEN AUF DEM HAUPTFADEN GEZEICHNET (ab 1.0.80, Befund
    // des Nutzers 12/2026 mit 1.0.79: „Seite 124 von 392 … Datei bisher
    // 249 MB … tiefster Stand 4444 MB / Block 8 von 8: text(…)"). Vier
    // Abbrüche auf vier verschiedenen Seiten (124, 132, 160, 177), jedes
    // Mal mit reichlich Arbeitsspeicher und Platte; der letzte mitten in
    // einem TEXTblock, nicht in einem Bild. Das sieht nach einem
    // Wettlauf aus: Bis 1.0.79 lief die Schleife abseits des Hauptfadens,
    // und derselbe Textsatz (`Seitensatz.zeichneText`, Silbentrennung,
    // Schriften, CoreText) lief zur selben Zeit für die Seiten auf dem
    // Bildschirm hinter dem Ausgabeblatt. Ein Absturz, der nur dann
    // eintritt, wenn beide im selben Augenblick dieselbe Stelle berühren,
    // trifft eine zufällige Seite — genau das Bild der Befunde.
    // **Aus den Befunden geschlossen, nicht gemessen.** Jetzt zeichnet
    // jede Seite (jeder Bogen) als EIN Auftrag auf dem Hauptfaden; dort
    // zeichnet auch der Bildschirm, beide kommen sich nicht mehr ins
    // Gehege. Dazwischen kommt der Hauptfaden frei, der Fortschritt läuft
    // weiter. Nebenbei hat der Hauptfaden einen größeren Stapel als die
    // Fäden der Nebenläufigkeit — auch ein tiefer Aufruf in CoreText
    // findet dort Platz. Stürzt es trotzdem ab, nennt die Spur jetzt den
    // Schritt IM Textsatz (setzen, Rahmen, zeichnen, unterstreichen).
    static func aufDemHauptfaden(_ arbeit: () -> Void) async {
        await MainActor.run { arbeit() }
    }

    static let mindestplatz: Int64 = 400 * 1_048_576

    static func plattenstand(_ ziel: URL, seite: Int, zusammenhang: CGContext) throws -> String {
        let geschrieben = (try? FileManager.default.attributesOfItem(atPath: ziel.path)[.size]
            as? NSNumber)?.int64Value ?? 0
        let werte = try? FileManager.default.temporaryDirectory.resourceValues(forKeys: [
            .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
        ])
        let wichtig = werte?.volumeAvailableCapacityForImportantUsage
        let frei = werte?.volumeAvailableCapacity.map { Int64($0) }
        var text = " \u{00B7} Datei bisher \(groesse(geschrieben))" + adressraum
        if let wichtig { text += " \u{00B7} Platte frei \(groesse(wichtig))" }
        if let frei { text += " (sofort \(groesse(frei)))" }
        let verfuegbar = max(wichtig ?? 0, frei ?? 0)
        if (wichtig != nil || frei != nil), verfuegbar < mindestplatz {
            zusammenhang.closePDF()
            try? FileManager.default.removeItem(at: ziel)
            spurSeite = nil
            Absturzspur.endet()
            throw Fehler.schreibfehler(
                "Auf dem Gerät ist kein Platz mehr frei (\(groesse(verfuegbar)) bei Seite \(seite); "
                + "bis dahin waren es \(groesse(geschrieben))). Bitte in den Einstellungen unter "
                + "„Allgemein \u{2192} iPad-Speicher\u{201C} Platz schaffen oder eine kleinere "
                + "Güte wählen.")
        }
        return text
    }

    // DER ADRESSRAUM (ab 1.0.82). Befund mit 1.0.81: „NSMallocException:
    // Failed to grow buffer to 262144" beim Schließen einer Seite, bei
    // 4,4 GB freiem Arbeitsspeicher. Was dann ausgeht, ist nicht der
    // Speicher, sondern der ADRESSRAUM der App (abgebildete Dateien,
    // Bildpuffer, die nicht als Fußabdruck zählen). `virtual_size` zeigt,
    // wie er sich Seite für Seite füllt; der Fußabdruck daneben ist, was
    // iOS als Speicher der App rechnet.
    static var adressraum: String {
        var info = task_vm_info_data_t()
        var anzahl = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let ergebnis = withUnsafeMutablePointer(to: &info) { zeiger in
            zeiger.withMemoryRebound(to: integer_t.self, capacity: Int(anzahl)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &anzahl)
            }
        }
        guard ergebnis == KERN_SUCCESS else { return "" }
        return " \u{00B7} Adressraum \(groesse(Int64(info.virtual_size)))"
            + " \u{00B7} Fu\u{00DF}abdruck \(groesse(Int64(info.phys_footprint)))"
    }

    static func groesse(_ bytes: Int64) -> String {
        let mb = Double(bytes) / 1_048_576
        if mb >= 1024 {
            return String(format: "%.2f GB", mb / 1024).replacingOccurrences(of: ".", with: ",")
        }
        return String(format: "%.0f MB", mb)
    }

    static func zahl(_ wert: Double) -> String {
        wert.isFinite ? String(format: "%.0f", wert) : "\(wert)"
    }

    struct Auftrag {
        var bildkante: Int = Bildguete.vorgabe.kante
        // WIE FEIN UND WOMIT (ab 1.0.70). `bildkante` ist die Obergrenze,
        // `zieldpi` das Maß: Gerechnet wird die Kante je Bild aus dem
        // Rahmen, in den es gezeichnet wird. `jpegGuete` schreibt es als
        // JPEG in die Datei statt als unkomprimierte Fläche — das ist der
        // Unterschied zwischen vier Gigabyte und ein paar hundert Megabyte.
        var zieldpi: Double = Bildguete.vorgabe.zieldpi
        var jpegGuete: Double = Bildguete.vorgabe.jpegGuete
        // Für Druckereien, die PDF/X-1a oder X-3 verlangen: Beide erlauben
        // keine Transparenz. Dann fallen Schatten weg, und der Verlauf
        // unter einer Überschrift wird zu einem geschlossenen Feld.
        var ohneTransparenz: Bool = false
        var nurUmschlag: Bool = false
        var ohneUmschlag: Bool = false
        // Nur für die Broschüre: Manche Drucker wenden über die kurze
        // Kante, dann steht die Rückseite auf dem Kopf. Welche Einstellung
        // gilt, weiß nur der Mensch davor.
        var rueckseitenDrehen: Bool = false
        // NUR FÜR DIE SEITENLEISTE (ab 1.0.87): Fotos kommen aus den
        // Vorschaudateien (1600 px, schnell) statt aus dem Original. Für
        // ein Miniaturbild von 150 pt Breite wäre jedes Original ein
        // ganzes HEIC-Entpacken umsonst.
        var vorschau: Bool = false
    }

    /// Holt ein Bild für `zeichneSeite` — aus dem Original für PDF und
    /// Druck, aus der Vorschaudatei für die Miniaturen der Seitenleiste.
    static func ausgabebild(_ datei: String, reise: Reise, kante: Int,
                            auftrag: Auftrag) -> UIImage?
    {
        if auftrag.vorschau {
            return Bildarchiv.shared.vorschau(datei, reise: reise.id, kante: min(kante, 1600))
        }
        return Bildarchiv.shared.fuerAusgabe(datei, reise: reise.id, kante: kante)
    }

    static func pdf(_ reise: Reise, auftrag: Auftrag = Auftrag(),
                    fortschritt: @escaping @MainActor (Double) -> Void) async throws -> URL
    {
        // Der Umschlag ist ein BOGEN und keine Seite (ab 1.0.50): eine
        // einzige PDF-Seite, zwei Buchseiten breit, mit dem Rücken
        // dazwischen. So will es jeder Buchdienst, und so sieht es der
        // Mensch, der das fertige Buch in die Hand nimmt.
        if auftrag.nurUmschlag, reise.hatRueckseite {
            return try await umschlagPdf(reise, auftrag: auftrag, fortschritt: fortschritt)
        }

        var gefiltert = reise.seitenfolge
        // WAS IN DIE UMSCHLAGDATEI GEHÖRT, ist „alles ohne Tag" und nicht
        // `amUmschlag`: Ohne Bogen gibt es keine Umschlagseiten, und dann
        // ist die Titelseite allein der Umschlag — mit `amUmschlag` käme
        // dort eine LEERE Liste heraus. Beide Zweige fragen dasselbe, nur
        // andersherum; sonst stünde die Titelseite in beiden Dateien oder
        // in keiner.
        // SEIT 1.0.74 REICHT `tag == nil` NICHT MEHR, und seit 1.0.98 ist
        // es falsch herum: U2 und U3 tragen einen Tag und gehören auf den
        // Umschlag, Schmutztitel und Schlussseite tragen keinen und
        // gehören in den Block. Gefragt wird deshalb `zurUmschlagdatei`,
        // und die beiden Zweige sind seither wirklich dieselbe Frage —
        // einmal so und einmal andersherum.
        if auftrag.nurUmschlag {
            gefiltert = gefiltert.filter(\.zurUmschlagdatei)
        } else if auftrag.ohneUmschlag {
            gefiltert = gefiltert.filter { !$0.zurUmschlagdatei }
        } else {
            // Die Rückseite gehört auf den Umschlagbogen, nicht in den
            // Buchblock. Im vollständigen PDF stünde sie sonst als erste
            // Seite vor dem Titel — eine Reihenfolge, die es im gebundenen
            // Buch nirgends gibt. Die Titelseite bleibt dagegen drin: Wer
            // eine Datei für alles ausgibt, will sie vorn haben.
            // U2 und U3 bleiben drin, wenn sie zum Innenteil gehören
            // (ab 1.0.112) — dann sind sie dessen erste und letzte Seite.
            gefiltert = gefiltert.filter { $0.teil == .titel || !$0.amUmschlag }
        }
        guard !gefiltert.isEmpty else { throw Fehler.keineSeiten }
        // Ab hier unveränderlich: Eine `var`, die aus einem nebenläufigen
        // Abschluss gelesen wird, ist unter Swift 6 ein Fehler — und der
        // Grund dafür ist echt, nicht formal: Beim Fortschritt dürfte sich
        // die Liste zwischen zwei Meldungen nicht ändern.
        let seiten = gefiltert
        let anzahl = Double(seiten.count)
        let art = auftrag.nurUmschlag ? "Umschlag" : (auftrag.ohneUmschlag ? "Innenteil" : "ganzes Buch")
        tiefsterSpeicher = Int.max

        let endformat = reise.format.groesse
        let anschnitt = reise.gestaltung.anschnittPt
        let bogen = reise.gestaltung.bogen(reise.format)

        // Die Kartenbilder werden VOR dem Zeichnen geholt. Der Schnappschuss
        // ist asynchron; mitten im PDF-Lauf darauf zu warten hieße, den
        // Zeichenkontext offen zu halten, während das Netz antwortet.
        // Dieselbe Schleife benutzt die Broschüre — zwei Fassungen liefen
        // auseinander, und dann hätte sie andere Karten als das Buch.
        let karten = await kartenbilder(seiten, reise: reise) { anteil in
            fortschritt(anteil * 0.45)
        }
        let zeichen = wasserzeichenbilder(reise, auftrag: auftrag)

        let ziel = FileManager.default.temporaryDirectory
            .appendingPathComponent(dateiname(reise, auftrag: auftrag))
        try? FileManager.default.removeItem(at: ziel)

        var medienbox = CGRect(origin: .zero, size: bogen)
        let angaben: [String: Any] = [
            kCGPDFContextTitle as String: reise.anzeigename,
            kCGPDFContextCreator as String: "Urlaubstagebuch",
            kCGPDFContextSubject as String: reise.zeitraum,
        ]
        guard let abnehmer = CGDataConsumer(url: ziel as CFURL),
              let zusammenhang = CGContext(consumer: abnehmer, mediaBox: &medienbox,
                                           angaben as CFDictionary)
        else {
            throw Fehler.schreibfehler("Die Datei ließ sich nicht anlegen.")
        }

        // Die drei Boxen. Die TrimBox ist das Endformat, die BleedBox der
        // bedruckte Bogen. Beide werden als rohe `CGRect`-Bytes übergeben —
        // so verlangt es CoreGraphics, ein `NSValue` nimmt es nicht an.
        //
        // WO DAS ENDFORMAT IM BOGEN LIEGT, WECHSELT SEIT 1.0.85 VON SEITE
        // ZU SEITE. Liegt am Bund kein Anschnitt, ist der Bogen nur um eine
        // Zugabe breiter als das Endformat — und die liegt bei einer
        // rechten Seite rechts, bei einer linken links. Die Boxen gehören
        // deshalb IN die Schleife; eine feste TrimBox verschöbe die Hälfte
        // aller Seiten um drei Millimeter, und zwar still: Die Datei sieht
        // tadellos aus, und erst das geschnittene Buch zeigt es.
        var bleedbox = medienbox

        for (stelle, buchseite) in seiten.enumerated() {
            // Platte und Spur VOR der Seite: `plattenstand` kann die Datei
            // schließen und werfen, das darf nicht mitten in einer Seite
            // geschehen.
            spurSeite = "PDF schreiben (\(art)): Seite \(stelle + 1) von \(seiten.count)"
                + " \u{2014} \(buchseite.seite.bloecke.filter(\.istFoto).count) Foto(s)"
                + (try plattenstand(ziel, seite: stelle + 1, zusammenhang: zusammenhang))
            spur("Seite beginnt")
            // EIN FADEN FÜR DEN GANZEN KONTEXT (ab 1.0.81). 1.0.80 zeichnete
            // auf dem Hauptfaden, begann und schloss die Seite aber auf einem
            // Faden der Nebenläufigkeit — und dort stürzte es beim Schließen
            // der Seite ab (Bericht von iOS: Faden 3, CoreGraphics →
            // CoreFoundation → Objective-C-Ausnahme). Jetzt läuft alles, was
            // den PDF-Kontext berührt, auf dem Hauptfaden: Seite beginnen,
            // zeichnen, Seite schließen, Datei schließen.
            // SPEICHER JE SEITE FREIGEBEN (ab 1.0.77): eigener Pool je Seite.
            await aufDemHauptfaden {
                let randLinks = reise.gestaltung.anschnittLinksPt(buchseite.bundlage)
                var trimbox = CGRect(x: randLinks, y: anschnitt,
                                     width: endformat.width, height: endformat.height)
                // Das Wörterbuch ausdrücklich als CF-Objekt und bis nach
                // `endPDFPage` festgehalten (ab 1.0.81): CoreGraphics liest
                // die Boxen beim Schließen der Seite noch einmal.
                let seiteninfo = [
                    kCGPDFContextMediaBox as String: Data(bytes: &medienbox,
                                                          count: MemoryLayout<CGRect>.size),
                    kCGPDFContextTrimBox as String: Data(bytes: &trimbox,
                                                         count: MemoryLayout<CGRect>.size),
                    kCGPDFContextBleedBox as String: Data(bytes: &bleedbox,
                                                          count: MemoryLayout<CGRect>.size),
                ] as CFDictionary
                withExtendedLifetime(seiteninfo) {
                    zusammenhang.beginPDFPage(seiteninfo)
                    zusammenhang.saveGState()
                    // CoreGraphics zeichnet ein PDF von unten links, UIKit von
                    // oben links. Einmal umdrehen, und danach gilt überall
                    // dieselbe Rechnung wie auf dem Bildschirm. Dann in die
                    // Ecke des ENDFORMATS (waagerecht seit 1.0.85 nur an der
                    // Kante, die den Anschnitt trägt).
                    zusammenhang.translateBy(x: 0, y: bogen.height)
                    zusammenhang.scaleBy(x: 1, y: -1)
                    zusammenhang.translateBy(x: randLinks, y: anschnitt)
                    autoreleasepool {
                        zeichneSeite(buchseite, reise: reise, karten: karten, auftrag: auftrag,
                                     zeichen: zeichen, in: zusammenhang)
                    }
                    zusammenhang.restoreGState()
                    spur("Seite schlie\u{00DF}en")
                    zusammenhang.endPDFPage()
                }
            }

            let anteil = 0.45 + Double(stelle + 1) / anzahl * 0.55
            await MainActor.run { fortschritt(anteil) }
        }
        spur("Datei abschlie\u{00DF}en")
        await aufDemHauptfaden { zusammenhang.closePDF() }
        spurSeite = nil
        Absturzspur.endet()
        await MainActor.run { fortschritt(1) }
        return ziel
    }

    // MARK: - Broschüre für den eigenen Drucker

    // ZWEI SEITEN AUF EINEN BOGEN, IN HEFTFOLGE (ab 1.0.27).
    //
    // Ansage des Nutzers, 09/2026: „Wenn dann noch die Möglichkeit besteht,
    // automatisch einen Buchdruck auswählen zu können, so dass die Seiten
    // des Dokumentes automatisch umsortiert werden, so dass ich eine
    // doppelseitige Broschüre drucken kann."
    //
    // Der Bogen ist doppelt so breit wie eine Seite: Zwei A5-Seiten
    // nebeneinander ergeben A4 quer. Gefaltet und in der Mitte geheftet
    // liegt daraus ein Heft in der Hand.
    //
    // **Die Reihenfolge ist keine Geschmacksfrage, sondern Buchbinderei.**
    // Bei `n` Seiten (auf ein Vielfaches von vier aufgefüllt) trägt der
    // Bogen `i` vorn `[n−1−2i | 2i]` und hinten `[2i+1 | n−2−2i]`. Bei vier
    // Seiten heißt das vorn `4|1` und hinten `2|3` — einmal gefaltet steht
    // die 1 vorn, dann 2, 3, 4. Wer das nachrechnen will, faltet ein Blatt.
    //
    // **Kein Anschnitt.** Ein Heimdrucker druckt nicht bis an die Kante,
    // und ein Anschnitt, den niemand wegschneidet, wäre ein Rand aus
    // abgeschnittenem Bild. Gezeichnet wird das Endformat; was darüber
    // hinausragt, wird beschnitten — sonst liefe ein randabfallendes Foto
    // in die Nachbarseite.
    //
    // **Leere Seiten sind echte leere Seiten.** Ein Heft hat immer ein
    // Vielfaches von vier; die fehlenden bleiben weiß, statt dass die
    // Reihenfolge verrutscht.
    static func broschuere(_ reise: Reise, auftrag: Auftrag = Auftrag(),
                           fortschritt: @escaping @MainActor (Double) -> Void)
        async throws -> URL
    {
        // DIE RÜCKSEITE GEHÖRT ANS ENDE, nicht an den Anfang. In der
        // Seitenfolge steht sie vorn, weil sie dort die LINKE Hälfte des
        // Umschlagbogens ist — ein gefaltetes Heft hat aber keinen Bogen
        // und keinen Rücken: Dort ist die Titelseite die erste Seite und
        // die Rückseite die letzte. Bis 1.0.51 lief sie als Heftseite 1
        // mit, also noch vor dem Titel; das war schon damals falsch und
        // fiel erst beim Umbau der Zählung auf.
        var alle = reise.seitenfolge.filter { $0.teil != .rueckseite }
        if let rueckseite = reise.seitenfolge.first(where: { $0.teil == .rueckseite }) {
            alle.append(rueckseite)
        }
        guard !alle.isEmpty else { throw Fehler.keineSeiten }

        // Auf ein Vielfaches von vier auffüllen. `nil` heißt: leere Seite.
        var folge: [Buchseite?] = alle.map { $0 }
        while folge.count % 4 != 0 { folge.append(nil) }
        let n = folge.count

        var bogenfolge: [(links: Buchseite?, rechts: Buchseite?, rueckseite: Bool)] = []
        for i in 0 ..< (n / 4) {
            bogenfolge.append((folge[n - 1 - 2 * i], folge[2 * i], false))
            bogenfolge.append((folge[2 * i + 1], folge[n - 2 - 2 * i], true))
        }

        let end = reise.format.groesse
        let bogen = CGSize(width: end.width * 2, height: end.height)
        let anzahl = Double(bogenfolge.count)

        let karten = await kartenbilder(alle, reise: reise) { anteil in
            fortschritt(anteil * 0.45)
        }
        let zeichen = wasserzeichenbilder(reise, auftrag: auftrag)

        let ziel = FileManager.default.temporaryDirectory
            .appendingPathComponent(dateiname(reise, auftrag: auftrag, broschuere: true))
        try? FileManager.default.removeItem(at: ziel)

        var medienbox = CGRect(origin: .zero, size: bogen)
        let angaben: [String: Any] = [
            kCGPDFContextTitle as String: reise.anzeigename + " \u{2014} Brosch\u{00FC}re",
            kCGPDFContextCreator as String: "Urlaubstagebuch",
            kCGPDFContextSubject as String: reise.zeitraum,
        ]
        guard let abnehmer = CGDataConsumer(url: ziel as CFURL),
              let zusammenhang = CGContext(consumer: abnehmer, mediaBox: &medienbox,
                                           angaben as CFDictionary)
        else {
            throw Fehler.schreibfehler("Die Datei ließ sich nicht anlegen.")
        }
        let seiteninfo: [String: Any] = [
            kCGPDFContextMediaBox as String: Data(bytes: &medienbox,
                                                  count: MemoryLayout<CGRect>.size),
        ]

        for (stelle, bogenseite) in bogenfolge.enumerated() {
            spurSeite = "PDF schreiben (Brosch\u{00FC}re): Bogenseite \(stelle + 1) von \(bogenfolge.count)"
                + (try plattenstand(ziel, seite: stelle + 1, zusammenhang: zusammenhang))
            spur("Bogen beginnt")
            let haelften = [bogenseite.links, bogenseite.rechts]
            // EIN FADEN FÜR DEN GANZEN KONTEXT (ab 1.0.81), siehe `pdf`.
            await aufDemHauptfaden {
                let info = seiteninfo as CFDictionary
                withExtendedLifetime(info) {
                    zusammenhang.beginPDFPage(info)
                    zusammenhang.saveGState()
                    zusammenhang.translateBy(x: 0, y: bogen.height)
                    zusammenhang.scaleBy(x: 1, y: -1)

                    // WENDEN ÜBER DIE KURZE KANTE dreht die Rückseite um 180
                    // Grad. Welche der beiden Einstellungen ein Drucker
                    // benutzt, weiß nur der Mensch davor — deshalb ein
                    // Schalter und keine Annahme.
                    if bogenseite.rueckseite, auftrag.rueckseitenDrehen {
                        zusammenhang.translateBy(x: bogen.width, y: bogen.height)
                        zusammenhang.rotate(by: .pi)
                    }
                    for (spalte, seite) in haelften.enumerated() {
                        guard let seite else { continue }
                        zusammenhang.saveGState()
                        zusammenhang.translateBy(x: Double(spalte) * end.width, y: 0)
                        zusammenhang.clip(to: CGRect(origin: .zero, size: end))
                        autoreleasepool {
                            zeichneSeite(seite, reise: reise, karten: karten, auftrag: auftrag,
                                         zeichen: zeichen, in: zusammenhang)
                        }
                        zusammenhang.restoreGState()
                    }
                    zusammenhang.restoreGState()
                    spur("Bogen schlie\u{00DF}en")
                    zusammenhang.endPDFPage()
                }
            }
            let anteil = 0.45 + Double(stelle + 1) / anzahl * 0.55
            await MainActor.run { fortschritt(anteil) }
        }
        await aufDemHauptfaden { zusammenhang.closePDF() }
        spurSeite = nil
        Absturzspur.endet()
        await MainActor.run { fortschritt(1) }
        return ziel
    }

    // Die Kartenbilder werden VOR dem Zeichnen geholt — für beide Ausgaben
    // dieselbe Schleife. Zwei Fassungen desselben Vorlaufs liefen
    // auseinander, und dann hätte die Broschüre andere Karten als das Buch.
    private static func kartenbilder(_ seiten: [Buchseite], reise: Reise,
                                     fortschritt: @escaping @MainActor (Double) -> Void)
        async -> [UUID: UIImage]
    {
        var karten: [UUID: UIImage] = [:]
        let anzahl = Double(max(seiten.count, 1))
        for (stelle, buchseite) in seiten.enumerated() {
            guard let tag = buchseite.tag else { continue }
            for block in buchseite.seite.bloecke where block.inhalt == .karte {
                let groesse = CGSize(width: max(block.rahmen.breite * 3, 60),
                                     height: max(block.rahmen.hoehe * 3, 60))
                // Dieselbe Auflösung wie auf dem Bildschirm — Block vor
                // Tag vor Buch. Zwei Fassungen ergäben ein PDF, das anders
                // aussieht als die Vorschau.
                let gilt = Kartenwahl.geltend(block: block, tag: tag, reise: reise)
                let bild = await Kartenwerk.shared.bild(
                    punkte: tag.spur.map(\.koordinate),
                    groesse: groesse,
                    kartenbild: gilt.bild,
                    linienfarbe: reise.spurfarbe,
                    linien: reise.kartenlinien(tag.spur),
                    ausschnitt: gilt.ausschnitt
                )
                if let bild { karten[block.id] = bild }
            }
            await MainActor.run { fortschritt(Double(stelle) / anzahl) }
        }
        return karten
    }

    static func dateiname(_ reise: Reise, auftrag: Auftrag,
                          broschuere: Bool = false,
                          doppelseiten: Bool = false) -> String {
        // Der Name in der ÜBERSICHT und nicht der gedruckte Titel (ab
        // 1.0.84): Eine Datei ist dazu da, im Ordner und im Fenster des
        // Betrachters wiedergefunden zu werden — und genau dafür trägt
        // dasselbe Buch für zwei Druckdienste zwei Namen.
        let roh = reise.anzeigename
        let erlaubt = roh.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        let grund = erlaubt.isEmpty ? "Reisetagebuch" : erlaubt
        if broschuere { return grund + "-Broschuere.pdf" }
        if doppelseiten { return grund + "-Doppelseiten.pdf" }
        if auftrag.nurUmschlag { return grund + "-Umschlag.pdf" }
        if auftrag.ohneUmschlag { return grund + "-Innenteil.pdf" }
        return grund + ".pdf"
    }

    // MARK: - Der Umschlagbogen

    // EINE PDF-Seite: links die Rückseite, in der Mitte der Rücken, rechts
    // die Titelseite (ab 1.0.50).
    //
    // Ansage des Nutzers, 09/2026: „In meiner Erinnerung ist es bei Saal
    // Digital beispielsweise so, dass die Titelseite bzw. der Umschlag des
    // Buches so dargestellt wird, dass die rechte Hälfte einer Doppelseite
    // die tatsächliche Titelseite ist und die linke Seite die Rückseite des
    // Buches."
    //
    // **Keine TrimBox in der Mitte.** Sie sagt einer Druckerei, wo
    // geschnitten wird; auf einem Bogen mit zwei Seiten und einem Rücken
    // gäbe es dafür keine einzige richtige Stelle — geschnitten wird außen,
    // gefalzt wird am Rücken. Die TrimBox umfasst deshalb den GANZEN Bogen,
    // und wo die Falze liegen, sagt die Rückenbreite. Dieselbe Überlegung
    // wie bei der Broschüre seit 1.0.27.
    static func umschlagPdf(_ reise: Reise, auftrag: Auftrag,
                            fortschritt: @escaping @MainActor (Double) -> Void) async throws -> URL
    {
        let format = reise.format
        // Die HÄLFTE des Bogens und seine Beschnittzugabe — beide seit
        // 1.0.91 eigene Werte des Umschlags, aufgelöst in `Umschlagmass`.
        let seitenmass = Umschlagmass.seitenformat(format, umschlag: reise.umschlag).groesse
        let anschnitt = Umschlagmass.anschnittPt(reise.gestaltung, umschlag: reise.umschlag)
        let innen = reise.innenseiten
        let endformat = Umschlagmass.endformat(format, umschlag: reise.umschlag,
                                               innenseiten: innen)
        let bogen = Umschlagmass.bogen(format, gestaltung: reise.gestaltung,
                                       umschlag: reise.umschlag, innenseiten: innen)
        let ruecken = Umschlagmass.ruecken(format, umschlag: reise.umschlag,
                                           innenseiten: innen)

        // ALLE Seiten des Umschlags, seit 1.0.74 also bis zu vier: U4, U1
        // und wahlweise U2 und U3. Die Kartenbilder werden für alle
        // zusammen geholt — eine Umschlaginnenseite trägt den Satz eines
        // Tages und damit womöglich dessen Karte.
        let seiten = reise.seitenfolge.filter(\.amUmschlag)
        guard let rueckseite = seiten.first(where: { $0.teil == .rueckseite }),
              let titelseite = seiten.first(where: { $0.teil == .titel })
        else { throw Fehler.keineSeiten }

        let karten = await kartenbilder(seiten, reise: reise) { anteil in
            fortschritt(anteil * 0.45)
        }
        let zeichen = wasserzeichenbilder(reise, auftrag: auftrag)

        let ziel = FileManager.default.temporaryDirectory
            .appendingPathComponent(dateiname(reise, auftrag: auftrag))
        try? FileManager.default.removeItem(at: ziel)

        var medienbox = CGRect(origin: .zero, size: bogen)
        let angaben: [String: Any] = [
            kCGPDFContextTitle as String: reise.anzeigename + " — Umschlag",
            kCGPDFContextCreator as String: "Urlaubstagebuch",
            kCGPDFContextSubject as String: reise.zeitraum,
        ]
        guard let abnehmer = CGDataConsumer(url: ziel as CFURL),
              let zusammenhang = CGContext(consumer: abnehmer, mediaBox: &medienbox,
                                           angaben as CFDictionary)
        else {
            throw Fehler.schreibfehler("Die Datei ließ sich nicht anlegen.")
        }

        var trimbox = CGRect(x: anschnitt, y: anschnitt,
                             width: endformat.width, height: endformat.height)
        var bleedbox = medienbox
        let seiteninfo: [String: Any] = [
            kCGPDFContextMediaBox as String: Data(bytes: &medienbox,
                                                  count: MemoryLayout<CGRect>.size),
            kCGPDFContextTrimBox as String: Data(bytes: &trimbox,
                                                 count: MemoryLayout<CGRect>.size),
            kCGPDFContextBleedBox as String: Data(bytes: &bleedbox,
                                                  count: MemoryLayout<CGRect>.size),
        ]

        zusammenhang.beginPDFPage(seiteninfo as CFDictionary)
        zusammenhang.saveGState()
        zusammenhang.translateBy(x: 0, y: bogen.height)
        zusammenhang.scaleBy(x: 1, y: -1)
        zusammenhang.translateBy(x: anschnitt, y: anschnitt)

        // Der Grund liegt über dem GANZEN Bogen, samt Rücken und
        // Anschnitt. Eine Fläche, die am Endformat aufhört, hätte nach dem
        // Beschneiden den weißen Faden, wegen dem es den Anschnitt gibt.
        var grund = reise.umschlag.hintergrund ?? reise.gestaltung.hintergrund
        // Ein Hintergrundfoto über den Umschlag ist etwas anderes als eines
        // über eine Doppelseite: Hier ist es EIN Blatt, also wird es auch
        // als eines gezeichnet.
        grund.ueberDoppelseite = false
        let bogenrechteck = CGRect(x: -anschnitt, y: -anschnitt,
                                   width: endformat.width + 2 * anschnitt,
                                   height: endformat.height + 2 * anschnitt)
        var grundbild: UIImage?
        if grund.art == .foto, let id = grund.fotoID, let foto = reise.foto(id) {
            grundbild = Bildarchiv.shared.fuerAusgabe(
                foto.datei, reise: reise.id,
                kante: Ausgabeguete.ausgabekante(foto: foto, rahmen: bogenrechteck.size,
                                                 ausschnitt: grund.ausschnitt,
                                                 hoechstens: auftrag.bildkante,
                                                 dpi: auftrag.zieldpi))
        }
        Seitensatz.zeichneHintergrund(
            grund, rechteck: bogenrechteck,
            bild: grundbild, saat: reise.id.saat, bildflaeche: nil,
            jpegGuete: auftrag.jpegGuete, in: zusammenhang)

        // Jede Hälfte in ihrem eigenen Koordinatensystem, beschnitten auf
        // ihre Fläche plus den AUSSEN liegenden Anschnitt. Ohne den
        // Beschnitt liefe ein randabfallendes Titelfoto über den Rücken —
        // also genau über die Beschriftung, die dort stehen soll.
        zeichneBogenhaelfte(rueckseite, reise: reise, karten: karten, auftrag: auftrag,
                            ursprung: .zero, aussenLinks: true,
                            seitenmass: seitenmass, anschnitt: anschnitt,
                            ohneGrund: true, zeichen: zeichen, in: zusammenhang)
        zeichneBogenhaelfte(titelseite, reise: reise, karten: karten, auftrag: auftrag,
                            ursprung: CGPoint(x: seitenmass.width + ruecken.width, y: 0),
                            aussenLinks: false,
                            seitenmass: seitenmass, anschnitt: anschnitt,
                            ohneGrund: true, zeichen: zeichen, in: zusammenhang)

        if ruecken.width > 1 {
            zeichneRuecken(reise, rechteck: ruecken, in: zusammenhang)
        }

        zusammenhang.restoreGState()
        zusammenhang.endPDFPage()

        // DIE INNENSEITEN DES UMSCHLAGS, U2 UND U3 (ab 1.0.72).
        //
        // Ein ZWEITER Bogen in derselben Datei, in denselben Maßen und mit
        // denselben Boxen — so hat es die Druckerei verlangt („für die
        // Aussenseiten (U4+U1) und die Innenseiten (U2+U3) jeweils eine
        // Doppelseite"). Er kommt NACH dem Außenbogen: Umgeschlagen liegt
        // außen zuerst, und eine Datei, deren Reihenfolge man erklären
        // muss, ist eine Fehlerquelle.
        //
        // Gezeichnet wird eine FLÄCHE und sonst nichts — kein Rücken, keine
        // Blöcke. Der Rückentext gehört auf die Außenseite; ihn hier noch
        // einmal zu setzen hieße, ihn im fertigen Buch zweimal zu haben,
        // einmal davon unsichtbar zwischen Deckel und erster Seite.
        //
        // **Nicht, wenn U2 und U3 zum Innenteil gehören** (ab 1.0.112): Dann
        // stehen sie dort, und Saal Digital erwartet eine Umschlagdatei mit
        // genau EINER Seite.
        if reise.umschlag.innenseitenBogen || reise.umschlagTraegtInhalt,
           !reise.umschlag.innenseitenImBlock
        {
            zusammenhang.beginPDFPage(seiteninfo as CFDictionary)
            zusammenhang.saveGState()
            zusammenhang.translateBy(x: 0, y: bogen.height)
            zusammenhang.scaleBy(x: 1, y: -1)
            zusammenhang.translateBy(x: anschnitt, y: anschnitt)

            // TRÄGT DER UMSCHLAG INNEN INHALT, wird er gesetzt wie jede
            // andere Bogenhälfte (ab 1.0.74): links U2, rechts U3, jede
            // beschnitten auf ihre Fläche plus den AUSSEN liegenden
            // Anschnitt. Am Bund gibt es keinen — dort wird gefalzt.
            //
            // Zwischen den beiden liegt der Rücken, und der bleibt hier
            // LEER: Bedruckt wird er auf der Außenseite. Ein Text, der
            // innen noch einmal stünde, verschwände zwischen Deckel und
            // erster Seite.
            let innenSeiten = seiten.filter {
                $0.teil == .innenVorn || $0.teil == .innenHinten
            }
            var innen = Seitenhintergrund.weiss
            innen.farbe = reise.umschlag.innenseitenFarbe ?? .papier
            Seitensatz.zeichneHintergrund(
                innen, rechteck: bogenrechteck,
                bild: nil, saat: reise.id.saat, bildflaeche: nil,
                jpegGuete: auftrag.jpegGuete, in: zusammenhang)
            // **`ohneGrund: false`, anders als beim Außenbogen.** Dort
            // liegt EIN Grund über den ganzen Bogen samt Rücken; hier
            // trägt jede Hälfte eine Tagebuchseite, und die soll aussehen
            // wie eine Tagebuchseite — also mit dem Hintergrund des
            // Buches oder ihrem eigenen. Die Farbe für U2+U3 gilt damit
            // nur noch für den Fall, dass die Innenseiten LEER bleiben;
            // sie bleibt als Grund darunter stehen und trägt den Rücken.
            if let u2 = innenSeiten.first(where: { $0.teil == .innenVorn }) {
                zeichneBogenhaelfte(u2, reise: reise, karten: karten, auftrag: auftrag,
                                    ursprung: .zero, aussenLinks: true,
                                    seitenmass: seitenmass, anschnitt: anschnitt,
                                    ohneGrund: false, zeichen: zeichen, in: zusammenhang)
            }
            if let u3 = innenSeiten.first(where: { $0.teil == .innenHinten }) {
                zeichneBogenhaelfte(u3, reise: reise, karten: karten, auftrag: auftrag,
                                    ursprung: CGPoint(x: seitenmass.width + ruecken.width, y: 0),
                                    aussenLinks: false,
                                    seitenmass: seitenmass, anschnitt: anschnitt,
                                    ohneGrund: false, zeichen: zeichen, in: zusammenhang)
            }

            zusammenhang.restoreGState()
            zusammenhang.endPDFPage()
        }

        zusammenhang.closePDF()
        await MainActor.run { fortschritt(1) }
        return ziel
    }

    // EINE HÄLFTE EINES BREITEN BOGENS — benutzt vom Umschlag (ab 1.0.50)
    // und von der Doppelseitenausgabe (ab 1.0.69).
    //
    // Beschnitten wird auf die eigene Fläche plus den AUSSEN liegenden
    // Anschnitt. Innen gibt es keinen: Dort stoßen die beiden Hälften
    // aneinander, und ein randabfallendes Bild liefe sonst über die
    // Nachbarseite — beim Umschlag über den Rücken, also genau über die
    // Beschriftung, die dort stehen soll.
    //
    // `ohneGrund` unterscheidet die beiden Fälle, und der Unterschied ist
    // keine Einstellung, sondern die Sache selbst: Der UMSCHLAG hat EINEN
    // Grund über den ganzen Bogen (samt Rücken), die Hälften dürfen also
    // keinen eigenen zeichnen. Eine DOPPELSEITE besteht dagegen aus zwei
    // Buchseiten, und jede trägt ihren eigenen Hintergrund; läuft eines
    // über beide, rechnet `Bogenlage.bildflaeche` in jeder Hälfte ihre
    // Portion aus — zusammengesetzt ergibt das dasselbe Bild.
    private static func zeichneBogenhaelfte(_ buchseite: Buchseite, reise: Reise,
                                            karten: [UUID: UIImage], auftrag: Auftrag,
                                            ursprung: CGPoint, aussenLinks: Bool,
                                            seitenmass: CGSize, anschnitt: Double,
                                            ohneGrund: Bool,
                                            zeichen: [String: UIImage],
                                            in zusammenhang: CGContext)
    {
        zusammenhang.saveGState()
        zusammenhang.translateBy(x: ursprung.x, y: ursprung.y)
        let x = aussenLinks ? -anschnitt : 0
        let breite = seitenmass.width + anschnitt
        zusammenhang.clip(to: CGRect(x: x, y: -anschnitt, width: breite,
                                     height: seitenmass.height + 2 * anschnitt))
        zeichneSeite(buchseite, reise: reise, karten: karten, auftrag: auftrag,
                     ohneGrund: ohneGrund, zeichen: zeichen, in: zusammenhang)
        zusammenhang.restoreGState()
    }

    // DIE BESCHRIFTUNG DES RÜCKENS läuft von OBEN nach UNTEN.
    //
    // Das ist die deutsche und europäische Gepflogenheit: Ein Buch, das
    // flach auf dem Tisch liegt, soll sich mit dem Titel nach oben lesen
    // lassen. Gedreht wird deshalb um +90 Grad — im schon umgedrehten
    // Zeichensystem läuft die Schrift damit nach unten.
    private static func zeichneRuecken(_ reise: Reise, rechteck: CGRect,
                                       in zusammenhang: CGContext)
    {
        let text = reise.umschlag.rueckenbeschriftung(titel: reise.titel)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        // Schriftbild und Lage rechnet seit 1.0.63 `Rueckensatz` — dieselbe
        // Stelle, die auch die Ansicht fragt. Bis 1.0.62 stand das hier und
        // in `Ruecken` (der Bildschirmfassung) getrennt, und die beiden
        // hatten nichts miteinander zu tun: Das PDF setzte mit der
        // Typografie des Buches, der Bildschirm mit einer festen
        // Bildschirmschrift auf grauem Grund.
        let laenge = Double(rechteck.height)
        let breite = Double(rechteck.width)
        let bild = Rueckensatz.schriftbild(typografie: reise.typografie,
                                           umschlag: reise.umschlag, breite: breite)
        let texthoehe = Textmass.hoehe(text, bild: bild, breite: laenge)
        let textlaenge = Textmass.breite(text, bild: bild, hoechstens: laenge)
        let platz = Rueckensatz.rechteck(laenge: laenge, breite: breite,
                                         textlaenge: textlaenge, texthoehe: texthoehe,
                                         lage: reise.umschlag.rueckenlage)

        zusammenhang.saveGState()
        zusammenhang.translateBy(x: rechteck.midX, y: rechteck.midY)
        zusammenhang.rotate(by: reise.umschlag.rueckenrichtung.bogen)
        zusammenhang.translateBy(x: -laenge / 2, y: -breite / 2)
        Seitensatz.zeichneText(text, bild: bild, rechteck: platz,
                               in: zusammenhang, seitenhoehe: breite)
        zusammenhang.restoreGState()
    }

    // DAS WASSERZEICHEN WIRD EINMAL GELADEN, NICHT JE SEITE (ab 1.0.70).
    //
    // Es liegt auf JEDER Seite, und bis 1.0.69 holte `zeichneSeite` es je
    // Seite frisch von der Platte — mit der vollen Höchstkante der Güte.
    // Bei 62 Seiten waren das 62 Bilder zu je mehreren Megabyte in EINER
    // Datei, für ein Zeichen, das auf dem Papier eine Handbreit misst.
    // Gemeldet 09/2026: vier Gigabyte, die kein Druckdienst annimmt.
    //
    // Geladen wird jetzt einmal je Datei, in der Größe, die das Zeichen
    // auf dem Papier WIRKLICH einnimmt. Dass dasselbe `UIImage` mehrfach
    // gezeichnet wird, sollte CoreGraphics zu einem einzigen Bild in der
    // Datei zusammenfassen — das ist die Erwartung und NICHT gemessen; die
    // kleinere Kante wirkt unabhängig davon.
    static func wasserzeichenbilder(_ reise: Reise, auftrag: Auftrag) -> [String: UIImage] {
        guard !auftrag.ohneTransparenz,
              let zeichen = reise.gestaltung.wasserzeichen, zeichen.gueltig
        else { return [:] }
        let satz = reise.gestaltung.satzspiegel(reise.format)
        var vorrat: [String: UIImage] = [:]
        for zeichenbild in zeichen.gueltigeBilder where vorrat[zeichenbild.datei] == nil {
            let groesse = Wasserzeichenlage.groesse(zeichen, bild: zeichenbild, satz: satz)
            let lang = Double(max(groesse.width, groesse.height))
            let noetig = Int((lang / 72 * auftrag.zieldpi).rounded(.up))
            let kante = max(64, min(auftrag.bildkante, noetig))
            if let bild = Bildarchiv.shared.fuerAusgabe(zeichenbild.datei, reise: reise.id,
                                                        kante: kante)
            {
                vorrat[zeichenbild.datei] = bild
            }
        }
        return vorrat
    }

    // MARK: - Doppelseiten

    // ZWEI BUCHSEITEN AUF EINE PDF-SEITE, LINKS DIE GERADE (ab 1.0.69).
    //
    // Ansage des Nutzers, 09/2026: „Offenbar will Saal Digital ein Upload
    // eines PDF mit fertig gestalteten Doppelseiten. … dass nun immer zwei
    // Seiten, angefangen mit einer geraden Seite, zusammen auf ein
    // PDF-Seite gebracht werden, die dann die doppelte Breite hat. Also
    // wenn eine Seite hochkant 21 mal 28 cm wäre, müsste die Doppelseite
    // 42 x 28 cm sein.“
    //
    // **Die Paarung wird NICHT nachgebaut.** Links die gerade Nummer,
    // rechts die ungerade — das ist dieselbe Buchbinderei, die seit
    // 1.0.47 in `Bogenlage` steht und nach der die Doppelseitenansicht
    // auf dem Bildschirm paart. Gefragt werden deshalb genau die beiden
    // Angaben, die je eine Stelle haben: `Buchseite.bogennummer` und
    // `Buchseite.liegtRechts`. Eine zweite Zählung daneben ergäbe eine
    // Datei, die anders paart als die Vorschau — und das sähe man erst im
    // gebundenen Buch.
    //
    // **Der erste und der letzte Bogen sind HALB, und das ist richtig so.**
    // Seite 1 ist ein Recto und hat links von sich die Innenseite des
    // Umschlags; die kommt von der Druckerei und steht in keinem PDF. Am
    // anderen Ende dasselbe. Die beiden halben Bogen werden trotzdem
    // ausgegeben, sonst fehlten Seite 1 und die letzte — ihre leere Hälfte
    // bleibt weiß, und die Befundzeile sagt es.
    //
    // **Nur der Buchblock** (`!amUmschlag` — seit 1.0.112 samt U2 und U3,
    // wenn sie zum Innenteil gehören; dann gibt es keinen halben Bogen
    // mehr). Der Umschlag ist ein eigenes
    // Stück Papier mit eigener Breite und eigenem Rücken; er hat in dieser
    // Datei nichts zu suchen und wird mit „Nur der Umschlagbogen“ einzeln
    // ausgegeben. Gibt es keinen Umschlagbogen, ist die Titelseite die
    // gewöhnliche Seite 1 und damit von selbst dabei.
    static func doppelseitenPdf(_ reise: Reise, auftrag: Auftrag = Auftrag(),
                                fortschritt: @escaping @MainActor (Double) -> Void)
        async throws -> URL
    {
        // Alles, was nicht auf dem Umschlagbogen liegt — also auch U2 und U3,
        // wenn sie zum Innenteil gehören (ab 1.0.112). Dann ist der erste
        // Bogen U2 | Seite 1 und der letzte die letzte Seite | U3, und kein
        // Bogen bleibt halb.
        let seiten = reise.seitenfolge.filter { !$0.amUmschlag }
        guard !seiten.isEmpty else { throw Fehler.keineSeiten }

        var bogenfolge: [(links: Buchseite?, rechts: Buchseite?)] = []
        let nachBogen = Dictionary(grouping: seiten, by: \.bogennummer)
        for nummer in nachBogen.keys.sorted() {
            let gruppe = nachBogen[nummer] ?? []
            bogenfolge.append((gruppe.first { !$0.liegtRechts },
                               gruppe.first { $0.liegtRechts }))
        }
        let folge = bogenfolge
        let anzahl = Double(folge.count)

        let seitenmass = reise.format.groesse
        let anschnitt = reise.gestaltung.anschnittPt
        // Das Endformat des Bogens ist zweimal das der Seite — 21 x 28
        // ergibt 42 x 28. Der Anschnitt liegt ringsum AUSSEN; am Bund
        // stoßen die beiden Hälften aneinander, dort gibt es nichts zu
        // beschneiden. Dieselbe Rechnung wie beim Umschlagbogen.
        let endformat = CGSize(width: seitenmass.width * 2, height: seitenmass.height)
        let bogen = CGSize(width: endformat.width + 2 * anschnitt,
                           height: endformat.height + 2 * anschnitt)

        let karten = await kartenbilder(seiten, reise: reise) { anteil in
            fortschritt(anteil * 0.45)
        }
        let zeichen = wasserzeichenbilder(reise, auftrag: auftrag)

        let ziel = FileManager.default.temporaryDirectory
            .appendingPathComponent(dateiname(reise, auftrag: auftrag, doppelseiten: true))
        try? FileManager.default.removeItem(at: ziel)

        var medienbox = CGRect(origin: .zero, size: bogen)
        let angaben: [String: Any] = [
            kCGPDFContextTitle as String: reise.anzeigename + " — Doppelseiten",
            kCGPDFContextCreator as String: "Urlaubstagebuch",
            kCGPDFContextSubject as String: reise.zeitraum,
        ]
        guard let abnehmer = CGDataConsumer(url: ziel as CFURL),
              let zusammenhang = CGContext(consumer: abnehmer, mediaBox: &medienbox,
                                           angaben as CFDictionary)
        else {
            throw Fehler.schreibfehler("Die Datei ließ sich nicht anlegen.")
        }

        // TrimBox über den GANZEN Bogen, nicht je Hälfte: Geschnitten wird
        // außen, in der Mitte wird gefalzt bzw. gebunden. Eine Schnittmarke
        // am Bund wäre eine Anweisung, das Buch in der Mitte zu zerteilen.
        var trimbox = CGRect(x: anschnitt, y: anschnitt,
                             width: endformat.width, height: endformat.height)
        var bleedbox = medienbox
        let seiteninfo: [String: Any] = [
            kCGPDFContextMediaBox as String: Data(bytes: &medienbox,
                                                  count: MemoryLayout<CGRect>.size),
            kCGPDFContextTrimBox as String: Data(bytes: &trimbox,
                                                 count: MemoryLayout<CGRect>.size),
            kCGPDFContextBleedBox as String: Data(bytes: &bleedbox,
                                                  count: MemoryLayout<CGRect>.size),
        ]

        for (stelle, paar) in folge.enumerated() {
            spurSeite = "PDF schreiben (Doppelseiten): Bogen \(stelle + 1) von \(folge.count)"
                + (try plattenstand(ziel, seite: stelle + 1, zusammenhang: zusammenhang))
            spur("Bogen beginnt")
            // EIN FADEN FÜR DEN GANZEN KONTEXT (ab 1.0.81), siehe `pdf`.
            await aufDemHauptfaden {
                let info = seiteninfo as CFDictionary
                withExtendedLifetime(info) {
                    zusammenhang.beginPDFPage(info)
                    zusammenhang.saveGState()
                    zusammenhang.translateBy(x: 0, y: bogen.height)
                    zusammenhang.scaleBy(x: 1, y: -1)
                    zusammenhang.translateBy(x: anschnitt, y: anschnitt)
                    if let links = paar.links { autoreleasepool {
                        zeichneBogenhaelfte(links, reise: reise, karten: karten, auftrag: auftrag,
                                            ursprung: .zero, aussenLinks: true,
                                            seitenmass: seitenmass, anschnitt: anschnitt,
                                            ohneGrund: false, zeichen: zeichen,
                                            in: zusammenhang)
                    } }
                    if let rechts = paar.rechts { autoreleasepool {
                        zeichneBogenhaelfte(rechts, reise: reise, karten: karten, auftrag: auftrag,
                                            ursprung: CGPoint(x: seitenmass.width, y: 0),
                                            aussenLinks: false,
                                            seitenmass: seitenmass, anschnitt: anschnitt,
                                            ohneGrund: false, zeichen: zeichen,
                                            in: zusammenhang)
                    } }
                    zusammenhang.restoreGState()
                    spur("Bogen schlie\u{00DF}en")
                    zusammenhang.endPDFPage()
                }
            }
            let anteil = 0.45 + Double(stelle + 1) / anzahl * 0.55
            await MainActor.run { fortschritt(anteil) }
        }
        await aufDemHauptfaden { zusammenhang.closePDF() }
        spurSeite = nil
        Absturzspur.endet()
        await MainActor.run { fortschritt(1) }
        return ziel
    }

    // Was aus der Paarung geworden ist — in Worten, vor dem Ausgeben.
    //
    // Ein halber erster und ein halber letzter Bogen sehen wie ein Fehler
    // aus, wenn niemand sagt, dass sie das Buch sind. Gezählt wird hier
    // und nicht geraten: dieselbe Paarung, die auch die Datei schreibt.
    static func doppelseitenbefund(_ reise: Reise) -> (bogen: Int, halbe: Int) {
        // Dieselbe Auswahl wie `doppelseitenPdf` — seit 1.0.112 also samt
        // U2 und U3, wenn sie zum Innenteil gehören.
        let seiten = reise.seitenfolge.filter { !$0.amUmschlag }
        let nachBogen = Dictionary(grouping: seiten, by: \.bogennummer)
        var halbe = 0
        for gruppe in nachBogen.values where gruppe.count < 2 { halbe += 1 }
        return (nachBogen.count, halbe)
    }

    // MARK: - Eine Seite

    // DER GRUND EINER UMSCHLAGHÄLFTE WIRD NICHT GEZEICHNET (`ohneGrund`,
    // ab 1.0.67).
    //
    // Gemeldet 09/2026: „Der Export hat leider beim Umschlag PDF nicht das
    // Bild mitgenommen.“ Am Quelltext abzuzählen und keine Vermutung:
    // `umschlagPdf` legt seit 1.0.50 den Grund über den GANZEN Bogen —
    // und rief danach für jede Hälfte diese Funktion, die ihn
    // bedingungslos noch einmal zeichnete, diesmal in die halbe Fläche.
    // Zwei Wirkungen, beide falsch: Ein einfarbiger Seitengrund übermalt
    // das Bogenbild vollständig (dann steht nur noch im Rücken ein
    // Streifen davon), und ein Fotogrund wird ZWEIMAL eingepasst — mit
    // einem Zoom und einem Versatz, die für den Bogen gerechnet wurden
    // und auf einer halben Fläche etwas ganz anderes treffen.
    //
    // Der Bildschirm macht es seit 1.0.63 richtig (`SeitenflaecheView.ohneGrund`);
    // dieselbe Fassung hat das PDF stehen lassen. Damit gilt die Lehre von
    // damals noch einmal, eine Ebene tiefer: **Zwei Fassungen desselben
    // Grundes zeigen früher oder später Verschiedenes** — und hier fiel es
    // erst an der ausgegebenen Datei auf.
    //
    // NACHTRAG 1.0.68: Das alles stimmt und war NICHT der gemeldete
    // Fehler. Der Nutzer hat 1.0.67 ausprobiert, und der Bogen kam
    // wieder weiß heraus — weil das Bild nie gezeichnet wurde, nicht
    // weil es übermalt worden wäre: `umschlagPdf` hatte als einziger
    // Ausgabeweg kein `UIGraphicsPushContext`, und ohne den tut
    // `UIImage.draw(in:)` schlicht nichts (siehe `Seitensatz.mitUIKit`).
    // **Eine Ursache, die man am Quelltext abzählen kann, ist damit
    // noch nicht DIE Ursache** — hier lagen zwei übereinander, und die
    // sichtbare war die harmlosere.
    static func zeichneSeite(_ buchseite: Buchseite, reise: Reise, karten: [UUID: UIImage],
                             auftrag: Auftrag, ohneGrund: Bool = false,
                             zeichen: [String: UIImage] = [:],
                             in zusammenhang: CGContext)
    {
        // DAS MASS KOMMT VON DER SEITE, NICHT VOM BUCH (ab 1.0.91): Eine
        // Umschlaghälfte darf ein eigenes Format und einen eigenen
        // Anschnitt haben.
        let endformat = reise.flaeche(buchseite).groesse
        let anschnitt = reise.anschnittPt(buchseite)
        let ecken = reise.gestaltung.eckenradiusPt
        // Der Maßstab für Schatten: Auf einem 30er-Buch darf ein Schatten
        // größer sein als auf einer Postkarte, sonst verschwindet er.
        let massstab = endformat.width / 600

        // Der Hintergrund läuft IMMER bis in den Anschnitt — eine Fläche,
        // die am Endformat aufhört, hätte nach dem Beschneiden genau den
        // weißen Faden, wegen dem es den Anschnitt gibt.
        //
        // RINGSUM, auch wenn am Bund keiner liegt (ab 1.0.85): Was dort
        // über das Endformat hinausläuft, beschneidet die MediaBox von
        // selbst. Ein Streifen zu viel ist harmlos, ein fehlender wäre
        // genau der weiße Faden — und welche Kante offen ist, wechselt von
        // Seite zu Seite.
        let bogenrechteck = CGRect(x: -anschnitt, y: -anschnitt,
                                   width: endformat.width + 2 * anschnitt,
                                   height: endformat.height + 2 * anschnitt)
        // GEPRÜFT WIRD VOR DEM LADEN, nicht danach: Ein Hintergrundfoto
        // wird in voller Ausgabegüte von der Platte geholt, und für eine
        // Umschlaghälfte wäre das ein ganzes Bild umsonst.
        // JEDES BILD IN SEINEM EIGENEN AUTORELEASEPOOL (ab 1.0.77), siehe
        // `Buchausgabe.pdf`: sonst bleibt das entpackte Bild liegen, bis
        // die ganze Datei geschrieben ist.
        if !ohneGrund { autoreleasepool {
            var grund = buchseite.grund(reise.gestaltung.hintergrund)
            if let eigenes = buchseite.seite.papier {
                grund.farbe = eigenes
                grund.art = .einfarbig
            }
            // Geht das Bild über die Doppelseite, ist sein Rahmen die
            // Fläche BEIDER Seiten — dieselbe Zahl, mit der auch gezeichnet
            // wird. Sie wird deshalb vor der Kante gerechnet.
            var bildflaeche: CGRect?
            if grund.art == .foto, grund.ueberDoppelseite {
                bildflaeche = Bogenlage.bildflaeche(rechts: buchseite.liegtRechts,
                                                    format: endformat, anschnitt: anschnitt)
            }
            var grundbild: UIImage?
            if grund.art == .foto, let id = grund.fotoID, let foto = reise.foto(id) {
                let kante = Ausgabeguete.ausgabekante(
                    foto: foto, rahmen: (bildflaeche ?? bogenrechteck).size,
                    ausschnitt: grund.ausschnitt,
                    hoechstens: auftrag.bildkante, dpi: auftrag.zieldpi)
                spur("Hintergrundbild \(foto.datei) (\(zahl(foto.breite)) \u{00D7} \(zahl(foto.hoehe)) px) "
                    + "auf Kante \(kante) laden")
                grundbild = ausgabebild(foto.datei, reise: reise, kante: kante, auftrag: auftrag)
                spur("Hintergrundbild \(foto.datei) zeichnen ("
                    + (grundbild.map { "\(zahl(Double($0.size.width))) \u{00D7} \(zahl(Double($0.size.height)))" } ?? "nicht lesbar") + ")")
            }
            // Gezeichnet wird die Hälfte davon, die auf DIESE Seite fällt.
            // Gerechnet hat das dieselbe Funktion, die auch die Ansicht
            // fragt — zwei Fassungen ergäben eine Vorschau, in der das Bild
            // anders steht als im Druck.
            Seitensatz.zeichneHintergrund(grund, rechteck: bogenrechteck, bild: grundbild,
                                          saat: buchseite.seite.id.saat,
                                          bildflaeche: bildflaeche,
                                          jpegGuete: auftrag.jpegGuete, in: zusammenhang)
        } }

        // Das Wasserzeichen liegt über dem Hintergrund und unter allem
        // anderen. Ohne Transparenz fällt es WEG und wird nicht etwa
        // deckend gezeichnet: Ein undurchsichtiges Ahornblatt mitten auf
        // der Seite wäre keine abgeschwächte Fassung, sondern ein Fehler
        // im Buch. Dieselbe Entscheidung wie beim Schatten daneben — nur
        // dass der Verlauf dort zu einem geschlossenen Feld wird, weil er
        // etwas lesbar machen muss und dieses Zeichen nichts.
        // Erst die LAGE, dann das Bild: Seit 1.0.56 sagt `ort`, welches
        // der bis zu zehn Bilder auf dieser Seite liegt — vorher lässt
        // sich gar nicht wissen, welche Datei zu holen ist.
        if !auftrag.ohneTransparenz, let wasserzeichen = reise.wasserzeichen(fuer: buchseite) {
            let satz = reise.satzspiegel(buchseite)
            let ort = Wasserzeichenlage.ort(wasserzeichen, satz: satz, seite: buchseite.seite)
            // Aus dem Vorrat — einmal je Datei geladen und nicht je Seite
            // (siehe `wasserzeichenbilder`). Steht dort nichts, wird es
            // geholt: Wer einen fünften Ausgabeweg baut und den Vorrat
            // vergisst, bekommt eine große Datei und kein fehlendes Bild.
            if let zeichenbild = ort.bild {
                var bild = zeichen[zeichenbild.datei]
                if bild == nil {
                    bild = ausgabebild(zeichenbild.datei, reise: reise,
                                       kante: auftrag.bildkante, auftrag: auftrag)
                }
                if let bild {
                    // KEIN JPEG für das Wasserzeichen: Es lebt von seinem
                    // durchsichtigen Grund, und den kann JPEG nicht. Klein
                    // und einmal geladen ist es ohnehin.
                    Seitensatz.zeichneWasserzeichen(bild, ort: ort,
                                                    deckung: wasserzeichen.deckung,
                                                    in: zusammenhang)
                }
            }
        }

        let sortiert = buchseite.seite.sortiert
        for (nummer, block) in sortiert.enumerated() { autoreleasepool {
            spur("Block \(nummer + 1) von \(sortiert.count): " + String(String(describing: block.inhalt).prefix(60)))
            let rechteck = block.rahmen.rect
            zusammenhang.saveGState()
            if block.drehung != 0 {
                zusammenhang.translateBy(x: rechteck.midX, y: rechteck.midY)
                zusammenhang.rotate(by: block.drehung * .pi / 180)
                zusammenhang.translateBy(x: -rechteck.midX, y: -rechteck.midY)
            }

            let wirkung = reise.wirkung(block)
            let randPt = Druckmass.pt(wirkung.fotorand)
            let traeger = Seitensatz.fotorandRechteck(rechteck, rand: randPt)
            // Ein durchsichtiges Bild ohne weißen Rand (ab 1.0.73) wirft
            // seinen Schatten aus dem BILD, nicht aus einer weißen Fläche
            // darunter — die stünde sonst als Rechteck im Durchsichtigen.
            // Dasselbe tut der Bildschirm (`schattenwurf` folgt dem Alpha).
            let bildschatten = block.istFoto && randPt <= 0 && !auftrag.ohneTransparenz
                && wirkung.schatten != .keiner
                && (block.fotoID.flatMap { reise.foto($0)?.durchsichtig } ?? false)
            if block.istFoto, !auftrag.ohneTransparenz, !bildschatten {
                Seitensatz.zeichneSchatten(traeger, art: wirkung.schatten, massstab: massstab,
                                           eckenradius: ecken, in: zusammenhang)
            }
            if randPt > 0 {
                Seitensatz.zeichneFlaeche(traeger, farbe: .white, eckenradius: ecken,
                                          in: zusammenhang)
            }
            // Der Grund kommt aus der WIRKUNG: Er darf seit 1.0.12 auch
            // vom Buch vorgegeben sein. Dieselbe Quelle wie auf dem
            // Bildschirm — zwei Fassungen ergäben ein PDF, das anders
            // aussieht als die Vorschau.
            if let grund = wirkung.grund {
                Seitensatz.zeichneFlaeche(rechteck, farbe: grund.uiFarbe,
                                          eckenradius: ecken, in: zusammenhang)
            }

            switch block.inhalt {
            // Die Wettertabelle (ab 1.0.116) — derselbe Zeichner wie auf
            // dem Bildschirm (`Wetterkasten`). Ohne Tabelle bleibt es die
            // Zeile darunter.
            case .wetter where buchseite.tag?.geltendeWettertabelle != nil:
                if let tabelle = buchseite.tag?.geltendeWettertabelle {
                    Seitensatz.zeichneWettertabelle(
                        tabelle, bild: Seitensatz.schriftbild(block, reise: reise, tag: buchseite.tag),
                        rechteck: block.textrechteck(rechteck, rand: wirkung.textrand),
                        in: zusammenhang, seitenhoehe: endformat.height)
                }

            case .titel, .unterueberschrift, .datum, .wetter, .text, .bildunterschrift,
                 .kartenunterschrift:
                let bild = Seitensatz.schriftbild(block, reise: reise, tag: buchseite.tag)
                let text = Seitensatz.inhaltstext(block, tag: buchseite.tag, reise: reise)
                Seitensatz.zeichneText(text, bild: bild,
                                       rechteck: block.textrechteck(rechteck,
                                                                     rand: wirkung.textrand),
                                       in: zusammenhang, seitenhoehe: endformat.height,
                                       spur: { Buchausgabe.spur($0) })

            case .linie:
                let farbe = (block.rand ?? reise.akzent).uiFarbe.withAlphaComponent(0.55)
                Seitensatz.zeichneLinie(rechteck, farbe: farbe, in: zusammenhang)

            case .flaeche:
                break

            case .verlauf:
                Seitensatz.zeichneVerlauf(rechteck, opak: auftrag.ohneTransparenz,
                                          in: zusammenhang)

            case let .foto(id):
                // Die Kante kommt aus dem RAHMEN, in den dieses Bild
                // gezeichnet wird, und nicht aus einer festen Zahl für alle
                // (ab 1.0.70). Ein Briefmarkenfoto bekam bis dahin dieselben
                // 3600 Bildpunkte wie ein randabfallendes.
                let kante = reise.foto(id).map {
                    Ausgabeguete.ausgabekante(foto: $0, rahmen: rechteck.size,
                                              ausschnitt: block.ausschnitt,
                                              hoechstens: auftrag.bildkante,
                                              dpi: auftrag.zieldpi)
                } ?? 0
                if let foto = reise.foto(id) {
                    spur("Block \(nummer + 1) von \(sortiert.count): Foto \(foto.datei) ("
                        + "\(zahl(foto.breite)) \u{00D7} \(zahl(foto.hoehe)) px) auf Kante \(kante) laden")
                }
                if let foto = reise.foto(id),
                   let bild = ausgabebild(foto.datei, reise: reise, kante: kante, auftrag: auftrag)
                {
                    spur("Block \(nummer + 1) von \(sortiert.count): Foto \(foto.datei) zeichnen ("
                        + "\(zahl(Double(bild.size.width))) \u{00D7} \(zahl(Double(bild.size.height))), "
                        + (bildschatten ? "Schatten am Umriss" : "ohne Umrissschatten") + ")")
                    if bildschatten {
                        let werte = wirkung.schatten.werte
                        zusammenhang.saveGState()
                        zusammenhang.setShadow(
                            offset: CGSize(width: 0, height: werte.versatz * massstab),
                            blur: werte.unschaerfe * massstab,
                            color: UIColor.black.withAlphaComponent(werte.deckung).cgColor)
                        zusammenhang.beginTransparencyLayer(auxiliaryInfo: nil)
                    }
                    Seitensatz.zeichneBild(bild, ausschnitt: block.ausschnitt,
                                           rechteck: rechteck, in: zusammenhang,
                                           eckenradius: ecken,
                                           jpegGuete: auftrag.jpegGuete)
                    if bildschatten {
                        zusammenhang.endTransparencyLayer()
                        zusammenhang.restoreGState()
                    }
                }

            case .karte:
                if let bild = karten[block.id] {
                    if !auftrag.ohneTransparenz {
                        Seitensatz.zeichneSchatten(rechteck, art: wirkung.schatten,
                                                   massstab: massstab, eckenradius: ecken,
                                                   in: zusammenhang)
                    }
                    Seitensatz.zeichneBild(bild, ausschnitt: .voll, rechteck: rechteck,
                                           in: zusammenhang, eckenradius: ecken,
                                           jpegGuete: auftrag.jpegGuete)
                } else {
                    // Keine Karte ist etwas anderes als eine leere Fläche.
                    // Wer das PDF ohne Netz erzeugt, soll im Buch sehen,
                    // wo sie hingehört hätte, statt zu rätseln.
                    Seitensatz.zeichneFlaeche(rechteck, farbe: UIColor(white: 0.93, alpha: 1),
                                              eckenradius: ecken, in: zusammenhang)
                    var hinweis = reise.typografie.bildunterschrift
                    hinweis.ausrichtung = .mitte
                    Seitensatz.zeichneText(
                        "Kartenbild fehlt", bild: hinweis,
                        rechteck: CGRect(x: rechteck.minX, y: rechteck.midY - 8,
                                         width: rechteck.width, height: 20),
                        in: zusammenhang, seitenhoehe: endformat.height)
                }
            }

            if let rand = wirkung.randfarbe, wirkung.randbreite > 0, block.inhalt != .linie {
                Seitensatz.zeichneRahmen(rechteck, farbe: rand.uiFarbe,
                                         breite: wirkung.randbreite, eckenradius: ecken,
                                         in: zusammenhang)
            }
            zusammenhang.restoreGState()
        } }

        zeichneFusszeile(buchseite, reise: reise, in: zusammenhang)
    }

    // Seitenzahl und Kopfzeile gehören zum BUCH und nicht zum Tag — deshalb
    // sind sie keine Blöcke im Satz, wo jemand sie versehentlich verschöbe,
    // sondern werden beim Zeichnen jeder Seite ergänzt.
    //
    // Wo sie stehen, rechnet seit 1.0.50 `Seitenbeiwerk` — dieselbe
    // Funktion, die auch der Bildschirm fragt. Bis 1.0.49 stand die
    // Rechnung nur hier, und damit gab es die Seitenzahlen ausschließlich
    // im PDF; auf dem Bildschirm blieb der Schalter ohne jede Wirkung.
    static func zeichneFusszeile(_ buchseite: Buchseite, reise: Reise,
                                 in zusammenhang: CGContext)
    {
        let endformat = reise.format.groesse
        for zeile in Seitenbeiwerk.zeilen(buchseite, reise: reise) {
            Seitensatz.zeichneText(zeile.text, bild: zeile.bild, rechteck: zeile.rechteck,
                                   in: zusammenhang, seitenhoehe: endformat.height)
        }
    }
}
