import UIKit

/// Setzt einen Text (meist aus einem KI-Chat eingefügt) auf Seiten und
/// liefert ein PDF — echter Text, also auch im PDF markier- und
/// durchsuchbar.
///
/// Den Seitenumbruch übernimmt iOS selbst (`UISimpleTextPrintFormatter` in
/// einem `UIPrintPageRenderer`); gedruckt wird das fertige PDF über
/// `Druckwerk` im Maßstab 1 : 1, damit Ränder und Schriftgröße genau so
/// herauskommen, wie die Vorschau sie zeigt.
@MainActor
enum Textdruck {

    static func schrift(_ wahl: Schriftwahl, groesse: CGFloat, fett: Bool = false, kursiv: Bool = false) -> UIFont {
        let basis: UIFont
        switch wahl {
        case .system:
            basis = .systemFont(ofSize: groesse)
        case .newYork:
            basis = gestaltet(.serif, groesse)
        case .rund:
            basis = gestaltet(.rounded, groesse)
        case .schreibmaschine:
            basis = .monospacedSystemFont(ofSize: groesse, weight: .regular)
        case .georgia:
            basis = UIFont(name: "Georgia", size: groesse) ?? gestaltet(.serif, groesse)
        case .times:
            basis = UIFont(name: "TimesNewRomanPSMT", size: groesse) ?? gestaltet(.serif, groesse)
        case .helvetica:
            basis = UIFont(name: "Helvetica", size: groesse) ?? .systemFont(ofSize: groesse)
        case .avenir:
            basis = UIFont(name: "AvenirNext-Regular", size: groesse) ?? .systemFont(ofSize: groesse)
        case .palatino:
            basis = UIFont(name: "Palatino-Roman", size: groesse) ?? gestaltet(.serif, groesse)
        }
        var merkmale: UIFontDescriptor.SymbolicTraits = []
        if fett { merkmale.insert(.traitBold) }
        if kursiv { merkmale.insert(.traitItalic) }
        guard !merkmale.isEmpty,
              let d = basis.fontDescriptor.withSymbolicTraits(basis.fontDescriptor.symbolicTraits.union(merkmale))
        else { return basis }
        return UIFont(descriptor: d, size: groesse)
    }

    private static func gestaltet(_ design: UIFontDescriptor.SystemDesign, _ groesse: CGFloat) -> UIFont {
        let s = UIFont.systemFont(ofSize: groesse)
        guard let d = s.fontDescriptor.withDesign(design) else { return s }
        return UIFont(descriptor: d, size: groesse)
    }

    // MARK: Text setzen

    static func gesetzt(_ text: String, _ g: Textgestaltung, datum: Date = Date()) -> NSAttributedString {
        let groesse = CGFloat(g.groesse)
        let aus = NSMutableAttributedString()
        var abstandVor: CGFloat = 0

        func absatzstil(einzug: CGFloat = 0, folgeEinzug: CGFloat? = nil, ausrichtung: NSTextAlignment? = nil,
                        vor: CGFloat = 0, nach: CGFloat = 0) -> NSMutableParagraphStyle {
            let p = NSMutableParagraphStyle()
            p.lineHeightMultiple = CGFloat(g.zeilenabstand)
            p.firstLineHeadIndent = einzug
            p.headIndent = folgeEinzug ?? einzug
            p.paragraphSpacingBefore = vor + abstandVor
            p.paragraphSpacing = nach
            p.alignment = ausrichtung ?? (g.blocksatz ? .justified : .natural)
            p.hyphenationFactor = g.blocksatz ? 0.6 : 0.2
            if let f = folgeEinzug {
                p.tabStops = [NSTextTab(textAlignment: .left, location: f)]
                p.defaultTabInterval = f
            }
            abstandVor = 0
            return p
        }

        /// Eine Zeile mit Auszeichnungen anhängen.
        func zeile(_ inhalt: String, groesse gr: CGFloat, fett: Bool = false, kursiv: Bool = false,
                   farbe: UIColor = .black, stil: NSParagraphStyle, vorsatz: String = "") {
            let stuecke: [Textstueck] = g.markdown ? Textsatz.stuecke(inhalt) : [Textstueck(text: inhalt)]
            let start = aus.length
            if !vorsatz.isEmpty {
                aus.append(NSAttributedString(string: vorsatz, attributes: [
                    .font: schrift(g.schrift, groesse: gr, fett: fett), .foregroundColor: farbe]))
            }
            for s in stuecke {
                let f: UIFont = s.code
                    ? .monospacedSystemFont(ofSize: gr * 0.92, weight: .regular)
                    : schrift(g.schrift, groesse: gr, fett: fett || s.fett, kursiv: kursiv || s.kursiv)
                aus.append(NSAttributedString(string: s.text, attributes: [.font: f, .foregroundColor: farbe]))
            }
            aus.append(NSAttributedString(string: "\n", attributes: [.font: schrift(g.schrift, groesse: gr)]))
            aus.addAttribute(.paragraphStyle, value: stil, range: NSRange(location: start, length: aus.length - start))
        }

        // Titel und Datum
        let titel = g.ueberschrift.trimmingCharacters(in: .whitespacesAndNewlines)
        if !titel.isEmpty {
            zeile(titel, groesse: groesse * 1.7, fett: true, stil: absatzstil(ausrichtung: .natural, nach: groesse * (g.datum ? 0.2 : 0.9)))
        }
        if g.datum {
            zeile(datum.formatted(date: .long, time: .omitted), groesse: groesse * 0.9, farbe: .darkGray,
                  stil: absatzstil(ausrichtung: .natural, nach: groesse * 0.9))
        }

        if !g.markdown {
            for z in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
                zeile(z, groesse: groesse, stil: absatzstil())
            }
        } else {
            let einzugSchritt = groesse * 1.4
            for block in Textsatz.bloecke(text) {
                switch block {
                case .leer:
                    abstandVor = groesse * 0.7
                case let .ueberschrift(stufe, t):
                    let faktor: CGFloat = stufe == 1 ? 1.5 : (stufe == 2 ? 1.3 : (stufe == 3 ? 1.15 : 1.0))
                    zeile(t, groesse: groesse * faktor, fett: true,
                          stil: absatzstil(ausrichtung: .natural, vor: groesse * 0.5, nach: groesse * 0.3))
                case let .absatz(t):
                    zeile(t, groesse: groesse, stil: absatzstil())
                case let .punkt(marke, ebene, t):
                    let links = CGFloat(ebene) * einzugSchritt
                    let breiteMarke = marke == "•" ? groesse * 1.1 : groesse * 1.8
                    zeile(t, groesse: groesse,
                          stil: absatzstil(einzug: links, folgeEinzug: links + breiteMarke, ausrichtung: .natural,
                                           nach: groesse * 0.15),
                          vorsatz: (ebene > 0 && marke == "•" ? "◦" : marke) + "\t")
                case let .zitat(t):
                    zeile(t, groesse: groesse, kursiv: true, farbe: .darkGray,
                          stil: absatzstil(einzug: einzugSchritt))
                case let .code(t):
                    let p = absatzstil(einzug: groesse * 0.8, ausrichtung: .natural, vor: groesse * 0.2, nach: groesse * 0.4)
                    p.lineHeightMultiple = 1.05
                    aus.append(NSAttributedString(string: t + "\n", attributes: [
                        .font: UIFont.monospacedSystemFont(ofSize: groesse * 0.85, weight: .regular),
                        .foregroundColor: UIColor.black,
                        .paragraphStyle: p,
                    ]))
                case .trennlinie:
                    zeile("⁂", groesse: groesse, farbe: .gray,
                          stil: absatzstil(ausrichtung: .center, vor: groesse * 0.3, nach: groesse * 0.3))
                }
            }
        }
        return aus
    }

    // MARK: Seiten

    /// Das fertige PDF auf dem Bogen, mit Rand und Seitenzahlen.
    static func pdf(_ text: String, _ g: Textgestaltung, bogen: Bogen) -> Data {
        let papier = CGRect(x: 0, y: 0, width: Druckwerk.punkte(bogen.breite), height: Druckwerk.punkte(bogen.hoehe))
        let rand = Druckwerk.punkte(g.rand)
        let satz = Seitensatz(seitenzahlen: g.seitenzahlen, randUnten: rand,
                              schrift: schrift(g.schrift, groesse: max(8, CGFloat(g.groesse) * 0.75)))
        satz.footerHeight = 0
        satz.headerHeight = 0
        let formatierer = UISimpleTextPrintFormatter(attributedText: gesetzt(text, g))
        formatierer.perPageContentInsets = UIEdgeInsets(top: rand, left: rand, bottom: rand, right: rand)
        satz.addPrintFormatter(formatierer, startingAtPageAt: 0)
        // Ohne Drucker gibt es kein Papier — die Rechtecke von Hand setzen.
        satz.setValue(NSValue(cgRect: papier), forKey: "paperRect")
        satz.setValue(NSValue(cgRect: papier), forKey: "printableRect")

        return UIGraphicsPDFRenderer(bounds: papier).pdfData { k in
            let anzahl = max(satz.numberOfPages, 1)
            satz.prepare(forDrawingPages: NSRange(location: 0, length: anzahl))
            for i in 0..<anzahl {
                k.beginPage()
                satz.drawPage(at: i, in: papier)
            }
        }
    }
}

/// Zeichnet die Seitenzahl „2 / 5" mittig in den unteren Rand — nicht an
/// die Papierkante, dorthin kommen viele Drucker nicht.
private final class Seitensatz: UIPrintPageRenderer {
    let seitenzahlen: Bool
    let randUnten: CGFloat
    let schrift: UIFont

    init(seitenzahlen: Bool, randUnten: CGFloat, schrift: UIFont) {
        self.seitenzahlen = seitenzahlen
        self.randUnten = randUnten
        self.schrift = schrift
        super.init()
    }

    override func drawPage(at pageIndex: Int, in printableRect: CGRect) {
        super.drawPage(at: pageIndex, in: printableRect)
        guard seitenzahlen, numberOfPages > 1 else { return }
        let text = "\(pageIndex + 1) / \(numberOfPages)" as NSString
        let merkmale: [NSAttributedString.Key: Any] = [.font: schrift, .foregroundColor: UIColor.gray]
        let g = text.size(withAttributes: merkmale)
        let papier = paperRect
        text.draw(at: CGPoint(x: papier.midX - g.width / 2, y: papier.maxY - randUnten / 2 - g.height / 2),
                  withAttributes: merkmale)
    }
}
