import Foundation

// STATISTIK DES BUCHES (KAPITELWEISE, ab 1.0.71).
//
// Ansage des Nutzers 12/2026: „Ich möchte für das Buch eine Statistik
// angezeigt bekommen. Wie viele Fotos enthalten sind, wie viele Wörter und
// wie viele Buchstaben."
//
// GEZÄHLT WIRD, WAS GEDRUCKT WIRD: jede Seite der Seitenfolge (Umschlag,
// Vorwort, Kapitel), je Block der Text, den auch Seite und PDF zeichnen
// (`Seitensatz.inhaltstext`, ohne Formatmarken). Texte, die in keinem
// Kasten stehen, zählen nicht — und die grauen Hinweise leerer
// Geburtstagsseiten auch nicht (`Platzhalterreste.hatHinweis`).
//
// Fotos: jedes Foto EINMAL, auch wenn es als Kopie auf zwei Seiten steht.
// Grafiken (Vorwortbilder, Zeitungsseiten, Meldungsbilder, Hintergründe aus
// Dateien) stehen getrennt. Dazu, wie viele Fotos das Buch insgesamt kennt —
// der Unterschied liegt in Kapiteln ohne Platz auf einer Seite oder in der
// Fotoablage.
struct Buchstatistik {
    struct Abschnitt: Identifiable {
        var id: String
        var name: String
        var seiten = 0
        var fotos = 0
        var woerter = 0
        var buchstaben = 0
    }

    var seiten = 0
    var fotos = 0
    var fotoplaetze = 0
    var grafiken = 0
    var fotosBekannt = 0
    var textkaesten = 0
    var woerter = 0
    var buchstaben = 0
    var zeichen = 0
    var zeichenOhneLeer = 0
    var abschnitte: [Abschnitt] = []

    init() {}

    init(folge: [Buchseite], reise: Reise) {
        var fotoIDs = Set<UUID>()
        var grafikIDs = Set<UUID>()
        var reihenfolge: [String] = []
        var je: [String: Abschnitt] = [:]
        var fotosJe: [String: Set<UUID>] = [:]

        for buchseite in folge where !buchseite.ausgleich {
            let schluessel: String
            let name: String
            if let tag = buchseite.tag {
                schluessel = tag.id.uuidString
                if tag.vorwort {
                    name = tag.ueberschrift.isEmpty ? "Vorwort" : tag.ueberschrift
                } else {
                    name = tag.ueberschrift.isEmpty ? tag.datum.mittel : tag.ueberschrift
                }
            } else {
                schluessel = "umschlag"
                name = "Umschlag und Sonderseiten"
            }
            if je[schluessel] == nil {
                je[schluessel] = Abschnitt(id: schluessel, name: name)
                reihenfolge.append(schluessel)
            }
            seiten += 1
            je[schluessel]?.seiten += 1

            for block in buchseite.seite.bloecke {
                if let id = block.fotoID, block.inhalt.istText == false {
                    if let foto = reise.foto(id), foto.grafik {
                        grafikIDs.insert(id)
                    } else {
                        fotoIDs.insert(id)
                        fotoplaetze += 1
                        fotosJe[schluessel, default: []].insert(id)
                    }
                    continue
                }
                guard block.inhalt.istText else { continue }
                let roh = Seitensatz.inhaltstext(block, tag: buchseite.tag, reise: reise)
                let text = Auszeichnung.ohne(roh)
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      !Platzhalterreste.hatHinweis(text) else { continue }
                let w = Self.woerter(text)
                let b = text.reduce(0) { $0 + ($1.isLetter ? 1 : 0) }
                textkaesten += 1
                woerter += w
                buchstaben += b
                zeichen += text.count
                zeichenOhneLeer += text.reduce(0) { $0 + ($1.isWhitespace ? 0 : 1) }
                je[schluessel]?.woerter += w
                je[schluessel]?.buchstaben += b
            }
        }
        for (schluessel, ids) in fotosJe { je[schluessel]?.fotos = ids.count }
        fotos = fotoIDs.count
        grafiken = grafikIDs.count
        fotosBekannt = reise.fotos.filter { !$0.grafik }.count
        abschnitte = reihenfolge.compactMap { je[$0] }
    }

    // Ein Wort ist, was zwischen Leerraum steht und mindestens einen
    // Buchstaben oder eine Ziffer trägt — ein einzelner Gedankenstrich ist
    // keins, „2019" schon.
    static func woerter(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace })
            .filter { $0.contains(where: { $0.isLetter || $0.isNumber }) }
            .count
    }
}
