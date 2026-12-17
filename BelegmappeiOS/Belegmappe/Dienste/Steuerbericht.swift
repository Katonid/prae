import UIKit

/// Die Jahresübersicht für die Steuer als PDF (A4 quer): je Person eine
/// Tabelle der im Jahr bezahlten Rechnungen mit Erstattungen und
/// Eigenanteil, Summen, davon Pflege, und ein Hinweis. Die Zahlen kommen aus
/// `Steuerjahr` (reine Foundation, mit Tests).
enum Steuerbericht {
    private static let seite = CGRect(x: 0, y: 0, width: 842, height: 595)
    private static let rand: CGFloat = 36

    /// Spalten: Titel, Breite, rechtsbündig.
    private static let spalten: [(String, CGFloat, Bool)] = [
        ("Bezahlt", 70, false), ("Aussteller", 220, false), ("Leistung", 170, false),
        ("Betrag", 80, true), ("Kasse", 75, true), ("Beihilfe", 75, true), ("Eigenanteil", 80, true),
    ]

    static func pdf(jahr: Int, posten: [Steuerposten], titelZusatz: String) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: seite)
        return renderer.pdfData { k in
            var y: CGFloat = 0
            func neueSeite() {
                k.beginPage()
                y = rand
            }
            func platz(_ hoehe: CGFloat) {
                if y + hoehe > seite.height - rand - 30 { neueSeite(); kopfzeile(&y) }
            }
            neueSeite()
            schreibe("Krankheits- und Pflegekosten \(jahr)", at: CGPoint(x: rand, y: y),
                     font: .systemFont(ofSize: 20, weight: .bold))
            y += 28
            schreibe("Jahresübersicht für die Steuererklärung · \(titelZusatz) · erstellt am \(Kalendertag.heute.text)",
                     at: CGPoint(x: rand, y: y), font: .systemFont(ofSize: 10), farbe: .darkGray)
            y += 24

            for gruppe in Steuerjahr.jePerson(posten) {
                platz(60)
                schreibe(gruppe.person, at: CGPoint(x: rand, y: y), font: .systemFont(ofSize: 13, weight: .semibold))
                y += 20
                kopfzeile(&y)
                for p in gruppe.posten {
                    platz(16)
                    zeile(p, y: y)
                    y += 15
                }
                platz(20)
                summenzeile("Summe \(gruppe.person)", Steuerjahr.summe(gruppe.posten), y: y)
                y += 26
            }

            let alle = Steuerjahr.summe(posten)
            let pflege = Steuerjahr.summe(posten, versicherung: .pflege)
            platz(110)
            summenzeile("Gesamt \(jahr)", alle, y: y, fett: true)
            y += 20
            if pflege.anzahl > 0 {
                summenzeile("davon Pflege", pflege, y: y)
                y += 20
            }
            y += 10
            var hinweis = "Gezählt wird, was im Jahr bezahlt wurde, abzüglich der Erstattungen. "
            if alle.geschaetzt > 0 {
                hinweis += "* Noch nicht erstattet: nach dem Erstattungssatz geschätzt (\(alle.geschaetzt) Rechnungen). "
            }
            hinweis += "Keine Steuerberatung – die zumutbare Belastung zieht das Finanzamt ab; maßgeblich ist die Anleitung zur Steuererklärung."
            (hinweis as NSString).draw(in: CGRect(x: rand, y: y, width: seite.width - 2 * rand, height: 60),
                                       withAttributes: [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: UIColor.darkGray])
        }
    }

    private static func kopfzeile(_ y: inout CGFloat) {
        var x = rand
        for (titel, breite, rechts) in spalten {
            schreibe(titel, in: CGRect(x: x, y: y, width: breite - 6, height: 14), rechts: rechts,
                     font: .systemFont(ofSize: 9, weight: .semibold), farbe: .darkGray)
            x += breite
        }
        y += 15
        linie(y: y - 2)
    }

    private static func zeile(_ p: Steuerposten, y: CGFloat) {
        let pflege = p.versicherung == .pflege ? " (Pflege)" : ""
        let werte: [String] = [
            p.bezahlt.text, p.aussteller + pflege, p.leistung, Geld.text(p.betragCent, zeichen: false),
            Geld.text(p.kasseCent, zeichen: false) + (p.kasseErwartet ? "*" : ""),
            Geld.text(p.beihilfeCent, zeichen: false) + (p.beihilfeErwartet ? "*" : ""),
            Geld.text(p.eigenanteilCent, zeichen: false),
        ]
        var x = rand
        for (i, (_, breite, rechts)) in spalten.enumerated() {
            schreibe(werte[i], in: CGRect(x: x, y: y, width: breite - 6, height: 14), rechts: rechts,
                     font: .monospacedDigitSystemFont(ofSize: 9, weight: .regular))
            x += breite
        }
    }

    private static func summenzeile(_ titel: String, _ s: Steuersumme, y: CGFloat, fett: Bool = false) {
        linie(y: y - 2)
        let font = UIFont.monospacedDigitSystemFont(ofSize: fett ? 10.5 : 9.5, weight: fett ? .bold : .semibold)
        schreibe(titel + " (\(s.anzahl))", in: CGRect(x: rand, y: y, width: 400, height: 16), rechts: false, font: font)
        let werte = [s.betragCent, s.kasseCent, s.beihilfeCent, s.eigenanteilCent]
        var x = rand + spalten.prefix(3).reduce(CGFloat(0)) { $0 + $1.1 }
        for (i, w) in werte.enumerated() {
            let breite = spalten[3 + i].1
            schreibe(Geld.text(w), in: CGRect(x: x, y: y, width: breite - 6, height: 16), rechts: true, font: font)
            x += breite
        }
    }

    private static func linie(y: CGFloat) {
        let pfad = UIBezierPath()
        pfad.move(to: CGPoint(x: rand, y: y))
        pfad.addLine(to: CGPoint(x: seite.width - rand, y: y))
        UIColor.lightGray.setStroke()
        pfad.lineWidth = 0.5
        pfad.stroke()
    }

    private static func schreibe(_ text: String, at punkt: CGPoint, font: UIFont, farbe: UIColor = .black) {
        (text as NSString).draw(at: punkt, withAttributes: [.font: font, .foregroundColor: farbe])
    }

    private static func schreibe(_ text: String, in rahmen: CGRect, rechts: Bool, font: UIFont, farbe: UIColor = .black) {
        let absatz = NSMutableParagraphStyle()
        absatz.alignment = rechts ? .right : .left
        absatz.lineBreakMode = .byTruncatingTail
        (text as NSString).draw(in: rahmen, withAttributes: [.font: font, .foregroundColor: farbe, .paragraphStyle: absatz])
    }
}
