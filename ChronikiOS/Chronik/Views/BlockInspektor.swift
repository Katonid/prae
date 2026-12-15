import MapKit
import SwiftUI

// Was an DIESER Stelle gilt.
//
// Alles hier ist eine Abweichung von der globalen Einstellung, und jede
// lässt sich einzeln zurücknehmen („Wieder wie global“). Das ist der
// Unterschied zwischen einer örtlichen Einstellung und einer Kopie: Was
// hier nicht gesetzt ist, folgt weiterhin der globalen Schrift — sonst
// wäre eine spätere Änderung am Buchganzen an allen schon einmal
// angefassten Stellen wirkungslos.
struct BlockInspektor: View {
    @ObservedObject var werk: Reisewerk
    // Damit der Inspektor auf die Einstellung des BUCHES zeigen kann. Wer
    // hier steht, hat die Frage gerade („wie soll das aussehen?") — und
    // genau hier muss der Weg zur buchweiten Antwort stehen, nicht nur
    // zwei Menüs weiter.
    @Binding var blatt: ReiseView.Blatt?
    @State private var hintergrundOffen = false
    @State private var kapitelgrundOffen = false
    @State private var zeichenOffen = false
    @State private var ausschnittOffen = false
    // EIN BLATT UND KEIN VERWEIS (ab 1.0.29). Der Inspektor ist eine
    // `.inspector`-Spalte und bringt KEINEN eigenen Navigationsstapel mit;
    // ein `NavigationLink` darin ist ein Knopf, der nichts tut — dieselbe
    // Falle wie bei den Fahrplanzielen der Abfahrtstafel.
    @State private var schriftwahlOffen = false
    // DIE ABSÄTZE WERDEN EINMAL GERECHNET, NICHT BEI JEDEM NEUZEICHNEN.
    //
    // Der Inspektor ist eine `.inspector`-SPALTE: Er steht offen, während
    // gearbeitet wird, und sein Körper läuft bei jeder Meldung des
    // `Reisewerk`s noch einmal — beim Schieben eines Blocks also bei jedem
    // Bildpunkt (seit 1.0.8 wandert der Rahmen sofort ins Modell). Was
    // hier im Körper steht, läuft damit sechzigmal in der Sekunde.
    // Dieselbe Falle wie bei der Netzkarte der Abfahrtstafel, und in
    // diesem Papier steht sie seit 1.0.0: „Eine berechnete Eigenschaft
    // sieht billig aus."
    @State private var absaetze: [String] = []
    @State private var absatzwahl: Absatzwahl?

    // Der Text des gewählten Blocks — oder leer. Grundlage der
    // Absatzliste und damit der Schlüssel, an dem sie neu gerechnet wird.
    private var absatztext: String {
        guard let block, case let .text(inhalt) = block.inhalt else { return "" }
        return inhalt
    }

    // `blockWert` und nicht `block(_:)`: Seit 1.0.64 kann ein Block auch
    // auf dem Umschlag liegen, und dort gibt es keinen Tag. Ein Inspektor,
    // der bei einem angetippten Block leer bliebe, sähe aus wie ein
    // kaputter Knopf.
    private var block: Block? {
        guard let id = werk.gewaehlterBlock else { return nil }
        return werk.blockWert(id)
    }

    var body: some View {
        Group {
            // Die Probe meldet sich hier an — im Körper, denn genau der
            // läuft bei jedem Neuzeichnen. In `onAppear` stünde eine Zahl,
            // die nichts misst.
            let _ = werk.messer.melde("Inspektor")
            if let block {
                Form {
                    artAbschnitt(block)
                    if block.inhalt.istText { ueberlaufAbschnitt(block) }
                    if block.inhalt.istText { schriftAbschnitt(block) }
                    if block.istSchmucktext { glanzAbschnitt(block) }
                    absatzAbschnitt(block)
                    teilenAbschnitt(block)
                    if let id = block.fotoID { fotoAbschnitt(block, fotoID: id) }
                    if block.inhalt == .karte { karteAbschnitt(block) }
                    lageAbschnitt(block)
                    wirkungAbschnitt(block)
                    rahmenAbschnitt(block)
                    werkzeugAbschnitt(block)
                }
                .scrollContentBackground(.hidden)
            } else {
                leer
            }
        }
        // EIN INSPEKTOR MUSS LESBAR SEIN (ab 1.0.65).
        //
        // Befund des Nutzers, 09/2026: „Bei der Menüleiste, die sich
        // herausschiebt, wenn ich den Pinsel drücke, ist die Transparenz
        // zu groß eingestellt. Dort kann ich kaum etwas erkennen."
        //
        // Eine `.inspector`-Spalte liegt auf iPadOS über dem Inhalt und
        // bekommt von SwiftUI ein durchscheinendes Material — auf einer
        // weißen Buchseite ist das angenehm, über einem bunten Foto oder
        // einem randabfallenden Bild steht die Schrift im Bild. Und genau
        // dort steht sie hier immer: Der Inspektor ist offen, WÄHREND man
        // an einem Foto arbeitet.
        //
        // Zwei Zeilen zusammen, und keine reicht allein: Die `Form` gibt
        // ihren eigenen Hintergrund frei, und darunter liegt eine
        // undurchsichtige Fläche in der gewohnten Farbe für gruppierte
        // Listen. Sie geht bis in die Sicherheitsabstände, sonst bliebe
        // oben und unten ein durchscheinender Streifen stehen.
        .background(Color(uiColor: .systemGroupedBackground), ignoresSafeAreaEdges: .all)
        .navigationTitle("Block")
        .task(id: absatztext) {
            absaetze = werk.messer.misst("Absätze") {
                Textaufbereitung.absaetze(absatztext)
            }
        }
        .sheet(item: $absatzwahl) { wahl in
            AbsatzwahlView(absaetze: wahl.absaetze) { stelle in
                werk.textTeilen(wahl.blockID, nachAbsatz: stelle)
            }
        }
        .sheet(isPresented: $schriftwahlOffen) {
            // Der Block wird hier NEU nachgeschlagen und nicht
            // hineingereicht: Ein mitgegebener Block wäre der Stand von
            // dem Augenblick, in dem das Blatt aufging.
            if let block, block.inhalt.istText {
                NavigationStack {
                    SchriftwahlView(
                        auswahl: binden(block, \.familie,
                                        block.abweichung.angewendet(
                                            auf: werk.reise.typografie[block.inhalt.rolle]).familie),
                        titel: "Schrift hier")
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Fertig") { schriftwahlOffen = false }
                            }
                        }
                }
            }
        }
        .sheet(isPresented: $ausschnittOffen) {
            // Der TAG DES BLOCKS, nicht der gerade gewählte: Seit 1.0.28
            // steht das ganze Buch untereinander, und `werk.tag` folgt
            // dem, was oben im Bild steht — das muss nicht der Tag sein,
            // zu dem die angetippte Karte gehört.
            if let karte = kartenstelle {
                KartenausschnittView(
                    werk: werk, tagID: karte.tag.id,
                    blockID: karte.block.kartenausschnitt == nil ? nil : karte.block.id
                )
            }
        }
        .sheet(isPresented: $zeichenOffen) {
            if let tag = werk.tag, !tag.seiten.isEmpty {
                WasserzeichenSeiteView(
                    werk: werk, tagID: tag.id,
                    stelle: min(max(werk.seitenzeiger, 0), tag.seiten.count - 1)
                )
            }
        }
        .sheet(isPresented: $kapitelgrundOffen) {
            if let tag = werk.tag {
                HintergrundView(werk: werk, kapitel: tag.id)
            }
        }
        .sheet(isPresented: $hintergrundOffen) {
            if let tag = werk.tag, !tag.seiten.isEmpty {
                HintergrundView(
                    werk: werk,
                    seite: (tag.id, min(max(werk.seitenzeiger, 0), tag.seiten.count - 1))
                )
            }
        }
    }

    private func hintergrundname(_ tag: Reisetag, _ stelle: Int) -> String {
        guard let eigener = seite(tag, stelle)?.hintergrund else {
            return tag.hintergrund == nil ? "wie im Buch" : "wie im Kapitel"
        }
        return eigener.art.name
    }

    private func zeichenname(_ tag: Reisetag, _ stelle: Int) -> String {
        guard let eigen = seite(tag, stelle)?.wasserzeichen, eigen.gesetzt else {
            return "automatisch"
        }
        // Aufgezählt wird, was wirklich gesetzt ist — „angepasst" allein
        // ließe einen raten, was auf dieser Seite anders ist.
        var teile: [String] = []
        if eigen.bild != nil { teile.append("eigenes Bild") }
        if eigen.winkel != nil { teile.append("eigener Winkel") }
        if abs(eigen.versatzX) + abs(eigen.versatzY) > 0.01 { teile.append("verschoben") }
        return teile.isEmpty ? "automatisch" : teile.joined(separator: ", ")
    }

    // Ist kein Block gewählt, gehört dieser Platz der SEITE. Ein eigener
    // Bildschirm für die Papierfarbe wäre ein Weg, den niemand findet —
    // gesucht wird sie dort, wo man gerade steht.
    @ViewBuilder
    private var leer: some View {
        // DIE SEITE IST DIE GEWÄHLTE, NICHT DER SEITENZEIGER (ab 1.0.61).
        //
        // Bis 1.0.60 stand hier `werk.seitenzeiger` — ein Zähler, den
        // Einfügen, Löschen und Verschieben setzen und der mit dem, was
        // gerade im Bild steht, nichts zu tun hat. Was dieser Abschnitt
        // anbot, wirkte damit auf irgendeine Seite des gewählten Tages;
        // gemeldet 09/2026 als „schwer zu erkennen … auf welcher Seite
        // die Änderungen greifen werden". Jetzt ist es dieselbe Seite,
        // die auf der Bühne umrandet ist und die auch das Plus-Menü
        // nennt — eine Wahl, EINE Stelle.
        if let gewaehlt = werk.einsetzbareSeite,
           let ort = werk.seitenstelle(gewaehlt),
           werk.reise.tage.indices.contains(ort.tag)
        {
            let tag = werk.reise.tage[ort.tag]
            let stelle = ort.seite
            Form {
                Section {
                    Text("Tippe auf ein Foto, einen Text oder die Karte. Was du dann hier änderst, gilt nur an jener Stelle.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Kein Block gewählt")
                }

                Section(werk.seitenname(gewaehlt).map { "Auf " + $0 } ?? "Auf die Seite legen") {
                    Button("Textblock", systemImage: "text.alignleft") {
                        werk.blockHinzufuegen(.text("Neuer Text"), tag: tag.id, seite: stelle)
                    }
                    if stelle < tag.seiten.count {
                        Button("Schmucktext (über allem)", systemImage: "sparkles") {
                            werk.schmucktextHinzufuegen(aufSeite: tag.seiten[stelle].id)
                        }
                    }
                    Button("Karte", systemImage: "map") {
                        werk.blockHinzufuegen(.karte, tag: tag.id, seite: stelle)
                    }
                    Button("Trennlinie", systemImage: "minus") {
                        werk.blockHinzufuegen(.linie, tag: tag.id, seite: stelle)
                    }
                    Button("Farbfläche", systemImage: "square.fill") {
                        werk.blockHinzufuegen(.flaeche, tag: tag.id, seite: stelle)
                    }
                }

                Section {
                    Button {
                        hintergrundOffen = true
                    } label: {
                        LabeledContent("Hintergrund", value: hintergrundname(tag, stelle))
                    }
                    Button {
                        kapitelgrundOffen = true
                    } label: {
                        LabeledContent("Hintergrund des Kapitels",
                                       value: tag.hintergrund.map { $0.art.name } ?? "wie im Buch")
                    }
                    // Nur, wenn es überhaupt ein Wasserzeichen gibt: Eine
                    // Zeile, hinter der ein Satz steht statt einer
                    // Einstellung, ist ein Knopf, der nichts tut.
                    if werk.reise.gestaltung.wasserzeichen?.gueltig == true {
                        Button {
                            zeichenOffen = true
                        } label: {
                            LabeledContent("Wasserzeichen",
                                           value: zeichenname(tag, stelle))
                        }
                    }
                    Button(role: .destructive) {
                        werk.seiteLoeschen(tag.id, seite: stelle)
                    } label: {
                        Label("Diese Seite entfernen", systemImage: "trash")
                    }
                    .disabled(tag.seiten.count <= 1)
                } header: {
                    Text("Seite \(stelle + 1) von \(tag.seiten.count)")
                } footer: {
                    Text("Eine einzelne Seite darf anders sein als das Buch — ein farbiger Grund zu Beginn eines Abschnitts trägt weiter als eine zweite Schriftart.")
                }
            }
            .scrollContentBackground(.hidden)
        } else {
            ContentUnavailableView {
                Label("Keine Seite", systemImage: "doc")
            } description: {
                Text("Wähle links einen Tag.")
            }
        }
    }

    // Wie weit die Karte reicht — in Kilometern, weil eine Gradzahl
    // niemandem etwas sagt. Ein Grad Breite sind rund 111 km; das ist eine
    // Umrechnung und keine Messung am Gelände, und für „wie weit sehe ich
    // hier" genügt sie.
    private func ausschnittstext(_ tag: Reisetag, ausschnitt: Kartenausschnitt?) -> String {
        let spanne = geltendeSpanne(tag, ausschnitt: ausschnitt)
        let km = spanne * 111.0
        let mass = km < 1
            ? String(format: "%.0f m", km * 1000)
            : (km < 20
                ? String(format: "%.1f km", km).replacingOccurrences(of: ".", with: ",")
                : String(format: "%.0f km", km))
        return ausschnitt == nil ? "\(mass) (automatisch)" : mass
    }

    // Der GELTENDE Ausschnitt, nicht der gesetzte: Ohne eigenen rahmt die
    // Karte die Spur selbst, und genau diese Zahl muss der Knopf „weiter"
    // verdoppeln — sonst spränge er beim ersten Tipp auf einen Wert, der
    // mit dem Bild auf der Seite nichts zu tun hat.
    private func geltendeSpanne(_ tag: Reisetag, ausschnitt: Kartenausschnitt?) -> Double {
        if let eigener = ausschnitt { return eigener.spanne }
        return Kartenwerk.region(Ausreisser.gerahmt(tag.spur), ausschnitt: nil)
            .span.latitudeDelta
    }

    // Gezoomt wird DORT, wo der geltende Ausschnitt herkommt: Trägt diese
    // eine Karte einen eigenen, bleibt der Tag unberührt — sonst zöge ein
    // Tipp auf „näher" alle Karten des Tages mit.
    private func ausschnittZoomen(_ block: Block, _ tag: Reisetag, stelle: Int,
                                  gilt: Kartenwahl.Geltend, faktor: Double)
    {
        let mitte = gilt.ausschnitt?.mitte
            ?? Koordinate(Kartenwerk.region(Ausreisser.gerahmt(tag.spur), ausschnitt: nil).center)
        let neu = min(max(geltendeSpanne(tag, ausschnitt: gilt.ausschnitt) * faktor, 0.0006), 90)
        let feld = Kartenausschnitt(mitte: mitte, spanne: neu)
        if gilt.ausschnittHerkunft == .block {
            werk.karteAendern(block.id) { $0.kartenausschnitt = feld }
        } else {
            werk.merken()
            werk.reise.tage[stelle].kartenausschnitt = feld
        }
    }

    private func seite(_ tag: Reisetag, _ stelle: Int) -> Seite? {
        tag.seiten.indices.contains(stelle) ? tag.seiten[stelle] : nil
    }

    private func papierSetzen(_ tag: Reisetag, _ stelle: Int, _ farbe: Farbwert?) {
        guard let t = werk.tagIndex(tag.id),
              werk.reise.tage[t].seiten.indices.contains(stelle) else { return }
        werk.reise.tage[t].seiten[stelle].papier = farbe
    }

    // MARK: - Abschnitte

    @ViewBuilder
    private func artAbschnitt(_ block: Block) -> some View {
        Section {
            LabeledContent("Art", value: block.inhalt.name)
            if case let .text(wert) = block.inhalt {
                // Mit Formatleiste (KAPITELWEISE, ab 1.0.20).
                Formatfeld(text: Binding(
                    get: { wert },
                    set: { neu in werk.aendere(block.id, merken: false) { $0.inhalt = .text(neu) } }
                ), bild: Seitensatz.schriftbild(block, reise: werk.reise), schriften: werk.reise.buchschriften)
                .frame(minHeight: 120)
            }
            if block.vonHand {
                Label("Von Hand geändert — das Neuanordnen lässt diesen Block in Ruhe.",
                      systemImage: "hand.draw")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        seitenAbschnitt(block)
    }

    // Der Fußtext dieses Abschnitts — ausgelagert, weil er sich nach der
    // Blockart richtet und ein `?:` mitten in einer `+`-Kette den
    // Typprüfer sprengt (die Lehre aus 1.0.38).
    private func seitensatz(_ block: Block) -> String {
        var satz = "Die Lage auf dem Blatt bleibt dabei, wie sie ist \u{2014} der Block steht "
        satz += "auf der neuen Seite an derselben Stelle. Verschoben wird innerhalb DIESES "
        satz += "Tages; zu welchem Tag ein Foto geh\u{00F6}rt, wird in der Fotoliste des Tages "
        satz += "entschieden. Danach gilt der Block als von Hand gesetzt und wird beim "
        satz += "Neuanordnen in Ruhe gelassen."
        guard !werk.kopierbar(block) else {
            satz += "\n\nEine Kopie auf derselben Seite liegt versetzt \u{2014} deckungsgleich "
            satz += "s\u{00E4}he sie aus, als w\u{00E4}re nichts geschehen."
            return satz
        }
        satz += "\n\nKopieren geht hier nicht: Ein Tagebuchtext geh\u{00F6}rt dem Tag und steht "
        satz += "einmal im Buch \u{2014} eine zweite Fassung w\u{00E4}re im Druck derselbe Absatz "
        satz += "zweimal. Zum Aufteilen gibt es \u{201E}Rest auf die n\u{00E4}chste Seite\u{201C}."
        return satz
    }

    // AUF EINE ANDERE SEITE (ab 1.0.29, Ansage des Nutzers 09/2026: „ich
    // möchte ein Bild problemlos von einer Seite auf eine andere schieben
    // können beziehungsweise auch andere Elemente wie zum Beispiel
    // Textfelder.").
    //
    // **Der Weg hierher war zu weit** (Befund des Nutzers 09/2026: „Sie ist
    // zu versteckt."). Dieser Abschnitt liegt im Inspektor ganz unten,
    // hinter Schrift, Wirkung, Lage und Ausschnitt — und der Inspektor
    // selbst hinter dem Schieberegler in der Werkzeugleiste. Seit 1.0.39
    // stehen dieselben Handgriffe im Blockmenü unten in der Leiste, direkt
    // neben dem Tagesmenü. Hier bleiben sie, weil der Inspektor der Ort
    // ist, an dem man einen gewählten Block ohnehin einrichtet; gerufen
    // werden von beiden dieselben Funktionen im Werk.
    @ViewBuilder
    private func seitenAbschnitt(_ block: Block) -> some View {
        if let lage = werk.seitenlage(block.id) {
            Section {
                LabeledContent("Steht auf",
                               value: "Seite \(lage.jetzt + 1) von \(lage.anzahl)")
                HStack {
                    Button {
                        werk.blockVerschieben(block.id, aufSeite: lage.jetzt - 1)
                    } label: {
                        Label("Zurück", systemImage: "arrow.up.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(lage.jetzt == 0)

                    Button {
                        if lage.jetzt + 1 < lage.anzahl {
                            werk.blockVerschieben(block.id, aufSeite: lage.jetzt + 1)
                        } else {
                            werk.blockAufNeueSeite(block.id)
                        }
                    } label: {
                        Label(lage.jetzt + 1 < lage.anzahl ? "Vor" : "Neue Seite",
                              systemImage: "arrow.down.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                // Über die Kapitelgrenze (ab 1.0.37).
                if let name = werk.nachbarkapitelName(block.id, richtung: -1) {
                    Button {
                        werk.blockInsNachbarkapitel(block.id, richtung: -1)
                    } label: {
                        Label("Ins vorige Kapitel (\(name), letzte Seite)", systemImage: "arrow.left.to.line")
                    }
                }
                if let name = werk.nachbarkapitelName(block.id, richtung: 1) {
                    Button {
                        werk.blockInsNachbarkapitel(block.id, richtung: 1)
                    } label: {
                        Label("Ins nächste Kapitel (\(name), erste Seite)", systemImage: "arrow.right.to.line")
                    }
                }
                if lage.anzahl > 2 {
                    Menu("Auf eine bestimmte Seite …") {
                        ForEach(0..<lage.anzahl, id: \.self) { nummer in
                            Button("Seite \(nummer + 1)") {
                                werk.blockVerschieben(block.id, aufSeite: nummer)
                            }
                            .disabled(nummer == lage.jetzt)
                        }
                    }
                }
                // KOPIEREN steht direkt darunter (ab 1.0.39): Wer einen
                // Block auf eine andere Seite bringen will, ist genau die
                // Person, die als Nächstes fragt „und geht das auch als
                // Kopie?". Dieselbe Überlegung wie beim Fotostil in 1.0.10.
                if werk.kopierbar(block) {
                    Button {
                        werk.blockKopieren(block.id)
                    } label: {
                        Label("Auf dieser Seite kopieren", systemImage: "plus.square.on.square")
                    }
                    if lage.anzahl > 1 {
                        Menu("Kopie auf Seite …") {
                            ForEach(0..<lage.anzahl, id: \.self) { nummer in
                                Button("Seite \(nummer + 1)") {
                                    werk.blockKopieren(block.id, aufSeite: nummer)
                                }
                            }
                        }
                    }
                }
            } header: {
                Text("Auf welcher Seite")
            } footer: {
                Text(seitensatz(block))
            }
        }
    }

    // MARK: - Schmucktext (ab 1.0.58)

    private func zierBinden<W>(_ block: Block, _ pfad: WritableKeyPath<Zierwerk, W>) -> Binding<W> {
        Binding(
            get: { (block.abweichung.zier ?? Zierwerk())[keyPath: pfad] },
            set: { neu in
                werk.aendere(block.id, merken: false) { b in
                    var z = b.abweichung.zier ?? Zierwerk()
                    z[keyPath: pfad] = neu
                    b.abweichung.zier = z
                }
            }
        )
    }

    // Ein Effekt an/aus: aus heißt `nil`, an setzt eine sinnvolle Farbe.
    private func zierSchalter(_ block: Block, _ pfad: WritableKeyPath<Zierwerk, Farbwert?>,
                              vorgabe: Farbwert) -> Binding<Bool> {
        Binding(
            get: { block.abweichung.zier?[keyPath: pfad] != nil },
            set: { an in
                werk.aendere(block.id) { b in
                    var z = b.abweichung.zier ?? Zierwerk()
                    z[keyPath: pfad] = an ? vorgabe : nil
                    b.abweichung.zier = z
                }
            }
        )
    }

    private func zierFarbe(_ block: Block, _ pfad: WritableKeyPath<Zierwerk, Farbwert?>) -> Binding<Color> {
        Binding(
            get: { block.abweichung.zier?[keyPath: pfad]?.farbe ?? .black },
            set: { neu in
                werk.aendere(block.id, merken: false) { b in
                    var z = b.abweichung.zier ?? Zierwerk()
                    let alt = z[keyPath: pfad]?.deckung ?? 1
                    z[keyPath: pfad] = Farbwert(neu, deckung: alt)
                    b.abweichung.zier = z
                }
            }
        )
    }

    private func zierRegler(_ titel: String, _ block: Block, _ pfad: WritableKeyPath<Zierwerk, Double>,
                            _ bereich: ClosedRange<Double>, prozent: Bool = true) -> some View {
        let wert = (block.abweichung.zier ?? Zierwerk())[keyPath: pfad]
        return VStack(alignment: .leading) {
            LabeledContent(titel, value: String(format: "%.0f %%", wert * 100))
            Slider(value: zierBinden(block, pfad), in: bereich)
        }
    }

    @ViewBuilder
    private func glanzAbschnitt(_ block: Block) -> some View {
        let zier = block.abweichung.zier ?? Zierwerk()
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Zierwerk.stile) { stil in
                        Button(stil.name) {
                            werk.aendere(block.id) { b in
                                b.abweichung.zier = stil.zier
                                b.abweichung.farbe = stil.farbe
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            zierRegler("Deckkraft", block, \.deckkraft, 0.1...1)
        } header: {
            Text("Schmucktext: fertige Stile")
        } footer: {
            Text("Ein Schmucktext liegt immer über Fotos, Hintergrund und anderen Texten. Schriftart, Größe und Farbe stehen oben unter \u{201E}Schrift an dieser Stelle\u{201C}; die Größe geht bis 400 pt. Alle Effekte wachsen mit der Schrift.")
        }

        Section("Farbverlauf") {
            Toggle("Verlauf nach unten", isOn: zierSchalter(block, \.verlauf,
                                                           vorgabe: Farbwert(rot: 0.72, gruen: 0.5, blau: 0.12)))
            if zier.verlauf != nil {
                ColorPicker("Zweite Farbe (unten)", selection: zierFarbe(block, \.verlauf))
            }
        }
        Section("Kontur") {
            Toggle("Umriss", isOn: zierSchalter(block, \.kontur, vorgabe: Farbwert(rot: 0, gruen: 0, blau: 0)))
            if zier.kontur != nil {
                ColorPicker("Farbe des Umrisses", selection: zierFarbe(block, \.kontur))
                zierRegler("Stärke", block, \.konturbreite, 0.005...0.08)
            }
        }
        Section("Schatten") {
            Toggle("Schlagschatten", isOn: zierSchalter(block, \.schatten,
                                                        vorgabe: Farbwert(rot: 0, gruen: 0, blau: 0, deckung: 0.6)))
            if zier.schatten != nil {
                ColorPicker("Farbe des Schattens", selection: zierFarbe(block, \.schatten))
                zierRegler("Nach rechts", block, \.schattenX, -0.2...0.2)
                zierRegler("Nach unten", block, \.schattenY, -0.2...0.2)
                zierRegler("Weichheit", block, \.schattenWeich, 0...0.4)
            }
        }
        Section("Leuchten") {
            Toggle("Leuchten ringsum", isOn: zierSchalter(block, \.leuchten,
                                                          vorgabe: Farbwert(rot: 1, gruen: 0.85, blau: 0.4)))
            if zier.leuchten != nil {
                ColorPicker("Farbe des Lichts", selection: zierFarbe(block, \.leuchten))
                zierRegler("Weite", block, \.leuchtweite, 0.05...0.6)
            }
        }
        Section {
            Button("Wieder ein gewöhnlicher Textblock", role: .destructive) {
                werk.aendere(block.id) { $0.abweichung.zier = nil }
            }
        }
    }

    @ViewBuilder
    private func schriftAbschnitt(_ block: Block) -> some View {
        let grund = werk.reise.typografie[block.inhalt.rolle]
        let gilt = block.abweichung.angewendet(auf: grund)

        Section("Schrift an dieser Stelle") {
            Button {
                schriftwahlOffen = true
            } label: {
                LabeledContent("Schriftart", value: gilt.familie.vollerName)
            }
            Stepper(value: binden(block, \.groesse, gilt.groesse),
                    in: 4...(block.istSchmucktext ? 400 : 80), step: block.istSchmucktext ? 2 : 0.5) {
                LabeledContent("Größe", value: String(format: "%.1f pt", gilt.groesse))
            }
            // BEI EINER UNTERSCHRIFT SCHREIBT DIESER PICKER WOANDERS HIN
            // (ab 1.0.88): an das Foto bzw. an den Tag und nicht in die
            // Abweichung des Blocks. Der Block wird beim Neuanordnen neu
            // gebaut — eine Einstellung dort wäre still weg, und es gäbe
            // zwei Wege zu derselben Sache, die auseinanderlaufen.
            Picker("Ausrichtung", selection: ausrichtung(block, gilt: gilt.ausrichtung)) {
                ForEach(Ausrichtung.allCases) { art in
                    Label(art.name, systemImage: art.symbol).tag(art)
                }
            }
            .pickerStyle(.menu)
            Toggle("Fett", isOn: binden(block, \.fett, gilt.fett))
            Toggle("Kursiv", isOn: binden(block, \.kursiv, gilt.kursiv))
            Toggle("Großbuchstaben", isOn: binden(block, \.versalien, gilt.versalien))
            Toggle("Silben trennen", isOn: binden(block, \.trennung, gilt.trennung))
            VStack(alignment: .leading) {
                LabeledContent("Zeilenabstand", value: String(format: "%.2f", gilt.zeilenabstand))
                Slider(value: binden(block, \.zeilenabstand, gilt.zeilenabstand), in: 0.5...2.6, step: 0.01)
            }
            // Der Abstand NACH einem Absatz — hier, weil die Frage an
            // diesem einen Kasten gestellt wird (09/2026: „warum bei dem
            // Text nach jedem Absatz so viel Platz gelassen wird").
            // Buchweit steht er unter Gestalten → Schrift; was fehlte, war die
            // Ausnahme an der einzelnen Stelle.
            VStack(alignment: .leading) {
                LabeledContent("Absatzabstand",
                               value: String(format: "%.0f pt", gilt.absatzabstand))
                Slider(value: binden(block, \.absatzabstand, gilt.absatzabstand), in: 0...30)
            }
            ColorPicker("Farbe", selection: Binding(
                get: { gilt.farbe.farbe },
                set: { neu in
                    werk.aendere(block.id, merken: false) { $0.abweichung.farbe = Farbwert(neu) }
                }
            ))
            if !block.abweichung.istLeer {
                Button("Wieder wie global", role: .destructive) {
                    // Die Effekte eines Schmucktextes bleiben (ab 1.0.58) —
                    // sonst wäre er danach ein gewöhnlicher Textblock.
                    werk.aendere(block.id) { b in
                        let zier = b.abweichung.zier
                        b.abweichung = .keine
                        b.abweichung.zier = zier
                    }
                }
            }
        }
    }

    // WARUM nach jedem Absatz so viel Platz steht.
    //
    // Gefragt hat der Nutzer nach dem Abstand (09/2026: „Nach wie vor weiß
    // ich nicht, warum bei dem Text nach jedem Absatz so viel Platz
    // gelassen wird"). Die Hälfte der Antwort ist der Schieber darüber; die
    // andere Hälfte ist, dass in seinem Text JEDE ZEILE ein eigener Absatz
    // ist — hart umbrochen eingelesen, und die Erkennung in
    // `Textaufbereitung` hat bei diesem Text nicht gegriffen. Dann steht der
    // Absatzabstand eben nach jeder Zeile, und das sieht aus wie eine
    // Einstellung, die niemand gemacht hat.
    //
    // Deshalb zählt dieser Abschnitt die Absätze und bietet das
    // Zusammenführen an der Stelle an, an der die Frage entsteht. **Eine
    // Zahl, die den Befund erklärt, ist mehr wert als ein Regler, der ihn
    // verdeckt.**
    @ViewBuilder
    private func absatzAbschnitt(_ block: Block) -> some View {
        if case let .text(inhalt) = block.inhalt {
            // Gezählt wird die zwischengespeicherte Liste. Bis 1.0.14 stand
            // hier ein `components(separatedBy:)` über den ganzen Text —
            // bei jedem Neuzeichnen, also beim Schieben sechzigmal je
            // Sekunde.
            let zeilen = absaetze
            Section {
                LabeledContent("Absätze in diesem Kasten", value: "\(zeilen.count)")
                if zeilen.count > 2 {
                    Button {
                        werk.textSchreiben(block.id, text: Textaufbereitung.erzwingen(inhalt))
                    } label: {
                        Label("Absätze zusammenführen", systemImage: "text.append")
                    }
                }
            } header: {
                Text("Absätze")
            } footer: {
                Text(zeilen.count > 2
                     ? "Der Absatzabstand steht nach JEDEM Absatz. Ist ein eingelesener Text hart umbrochen, ist jede Zeile einer — dann sieht es nach zu viel Luft aus, obwohl die Einstellung stimmt. Das Zusammenführen macht aus fortlaufenden Zeilen wieder Absätze; rückgängig geht es mit dem Pfeil oben."
                     : "Der Absatzabstand oben gilt nach jedem Absatz dieses Kastens.")
            }
        }
    }

    // EINEN KASTEN TEILEN UND AUF EINER WEITEREN SEITE FORTFÜHREN
    //
    // Ansage des Nutzers, 09/2026: „Im Nachhinein möchte ich eine Textbox
    // gegebenenfalls teilen können und sie manuell auf einer weiteren
    // Seite fortführen können." Zwei Wege, weil es zwei Fragen sind: Der
    // erste schiebt das weiter, was unten herausfällt — dafür muss man
    // keine Stelle suchen, der Satz sagt sie. Der zweite teilt nach einem
    // Absatz, den man selbst aussucht; er gilt auch dann, wenn gar nichts
    // herausfällt.
    //
    // Ausgesucht wird nach dem ANFANG des Absatzes und nicht nach seiner
    // Nummer: „Absatz 4" sagt niemandem etwas, „Am Morgen zogen wir …"
    // schon.
    //
    // **Die Auswahl steht in einem BLATT und nicht in einem Menü** (ab
    // 1.0.15). Bis 1.0.14 baute dieser Abschnitt je Absatz einen Knopf —
    // in einem `Menu`, dessen Inhalt beim Zeichnen des Formulars entsteht.
    // Ein eingelesener Tagebuchtext ist hart umbrochen, also ist JEDE
    // ZEILE ein Absatz: Bei einem Tag mit zweihundert Zeilen wurden
    // zweihundert Knöpfe samt zweihundert Textausschnitten gebaut, und
    // das bei jedem Neuzeichnen des Inspektors. Ein Blatt mit einer
    // `List` baut nur, was zu sehen ist, und erst beim Öffnen.
    @ViewBuilder
    private func teilenAbschnitt(_ block: Block) -> some View {
        if case .text = block.inhalt {
            Section {
                Button {
                    werk.textTeilen(block.id)
                } label: {
                    Label("Rest auf die nächste Seite", systemImage: "text.line.first.and.arrowtriangle.forward")
                }
                if absaetze.count > 1 {
                    Button {
                        absatzwahl = Absatzwahl(blockID: block.id, absaetze: absaetze)
                    } label: {
                        Label("Nach einem Absatz teilen…", systemImage: "text.append")
                    }
                }
            } header: {
                Text("Teilen")
            } footer: {
                Text("„Rest auf die nächste Seite\u{201C} lässt stehen, was in den Kasten passt, und legt den Überhang als zweiten Kasten auf die folgende Seite — steht dort schon etwas, bekommt er eine eigene. Der Kasten hier behält seine Größe; kleiner wird er nur von Hand.")
            }
        }
    }

    // Was abgeschnitten wird, steht hier im Klartext — samt dem Knopf, der
    // es auflöst. Gerechnet wird der Befund NICHT hier: Er steht in
    // `werk.textUeberlauf` und wird einmal je Änderung gemessen.
    @ViewBuilder
    private func ueberlaufAbschnitt(_ block: Block) -> some View {
        if let noetig = werk.textUeberlauf, werk.gewaehlterBlock == block.id {
            Section("Text passt nicht") {
                Label("Unten fällt Text aus dem Kasten heraus.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                Text(String(format: "Nötig wären %.0f mm Höhe, der Kasten hat %.0f mm.",
                            Druckmass.mm(noetig), Druckmass.mm(block.rahmen.hoehe)))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    werk.hoeheAnTextAnpassen(block.id)
                } label: {
                    Label("Rahmen an Text anpassen", systemImage: "arrow.down.to.line")
                }
            }
        }
    }

    @ViewBuilder
    private func fotoAbschnitt(_ block: Block, fotoID: UUID) -> some View {
        if let foto = werk.foto(fotoID) {
            Section("Bild") {
                Button {
                    werk.ausschnittsmodus = werk.ausschnittsmodus == block.id ? nil : block.id
                } label: {
                    Label(werk.ausschnittsmodus == block.id
                              ? "Ausschnitt fertig"
                              : "Ausschnitt auf der Seite verschieben",
                          systemImage: "crop")
                }
                Text("Der Regler \u{201E}Vergrößerung\u{201C} vergrößert den Ausschnitt im Rahmen; \u{201E}Ausschnitt verschieben\u{201C} rückt ihn zurecht. Zwei Finger zoomen immer die Seite. Die Kanten und Ecken ziehen dagegen den RAHMEN — den Platz auf der Seite.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading) {
                    LabeledContent("Vergrößerung",
                                   value: String(format: "%.2f ×", block.ausschnitt.zoom))
                    Slider(value: Binding(
                        get: { block.ausschnitt.zoom },
                        set: { neu in
                            werk.aendere(block.id, merken: false) { b in
                                var ausschnitt = b.ausschnitt
                                ausschnitt.zoom = neu
                                b.ausschnitt = ausschnitt.begrenzt(
                                    bildgroesse: CGSize(width: foto.breite, height: foto.hoehe),
                                    rahmen: b.rahmen.rect)
                            }
                        }
                    ), in: 1...6)
                }
                if !block.ausschnitt.istVoll {
                    Button("Ausschnitt zurücksetzen") {
                        werk.aendere(block.id) { $0.ausschnitt = .voll }
                    }
                }
                // Die Unterschrift ist eine Möglichkeit und kein Muss:
                // Erst der Schalter, dann das Feld. Ein Textfeld, das immer
                // dasteht, sieht aus wie eine Pflichtangabe.
                Toggle("Bildunterschrift zeigen", isOn: Binding(
                    get: { foto.unterschriftZeigen },
                    set: { neu in werk.unterschriftUmschalten(foto.id, an: neu) }
                ))
                if foto.unterschriftZeigen {
                    TextField("Bildunterschrift", text: Binding(
                        get: { foto.unterschrift },
                        set: { neu in
                            var geaendert = foto
                            geaendert.unterschrift = neu
                            werk.reise.setzeFoto(geaendert)
                        }
                    ), axis: .vertical)
                    // DIE AUSRICHTUNG NUR FÜR DIESES BILD (ab 1.0.88).
                    //
                    // Gemeldet 09/2026 an einer Zeile, die halb unter dem
                    // Nachbarfoto verschwand: „Ich möchte bei jedem Bild
                    // die Möglichkeit haben, die Standardausrichtung zu
                    // durchbrechen."
                    //
                    // Sie steht HIER und nicht nur am Unterschriftenblock:
                    // Die Zeile ist flach und liegt im Zweifel unter einem
                    // Bild — dann ist sie gar nicht anzutippen, und der
                    // Weg über ihren eigenen Inspektor ist zu.
                    Picker("Ausrichtung", selection: Binding(
                        get: { foto.unterschriftAusrichtung ?? buchausrichtung },
                        set: { neu in
                            var geaendert = foto
                            geaendert.unterschriftAusrichtung = neu
                            werk.reise.setzeFoto(geaendert)
                        }
                    )) {
                        ForEach(Ausrichtung.allCases) { art in
                            Label(art.name, systemImage: art.symbol).tag(art)
                        }
                    }
                    .pickerStyle(.menu)
                    if foto.unterschriftAusrichtung != nil {
                        Button("Wieder wie im Buch") {
                            var geaendert = foto
                            geaendert.unterschriftAusrichtung = nil
                            werk.reise.setzeFoto(geaendert)
                        }
                    }
                    Text(unterschriftsatz(eigen: foto.unterschriftAusrichtung != nil))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Aufnahme", value: foto.aufnahme.map { zeitform.string(from: $0) } ?? "unbekannt")
                LabeledContent("Ort", value: foto.ortsquelle.name)
                if foto.hatOrt, let ort = foto.koordinate {
                    LabeledContent("Koordinate",
                                   value: String(format: "%.4f, %.4f", ort.breite, ort.laenge))
                        .font(.caption)
                }
            }
        }
    }

    /// Wohin der Ausrichtungs-Picker schreibt: bei einer Bild- oder
    /// Kartenunterschrift an die dauerhafte Stelle, sonst in die
    /// Abweichung des Blocks.
    private func ausrichtung(_ block: Block, gilt: Ausrichtung) -> Binding<Ausrichtung> {
        switch block.inhalt {
        case let .bildunterschrift(id):
            return Binding(
                get: { werk.foto(id)?.unterschriftAusrichtung ?? gilt },
                set: { neu in
                    guard var foto = werk.foto(id) else { return }
                    foto.unterschriftAusrichtung = neu
                    werk.reise.setzeFoto(foto)
                }
            )
        case .kartenunterschrift:
            // Der Tag DES BLOCKS und nie der gewählte (Lehre aus 1.0.51).
            let stelle = werk.block(block.id)?.tag
            return Binding(
                get: {
                    guard let stelle, werk.reise.tage.indices.contains(stelle) else { return gilt }
                    return werk.reise.tage[stelle].kartentextAusrichtung ?? gilt
                },
                set: { neu in
                    guard let stelle, werk.reise.tage.indices.contains(stelle) else { return }
                    werk.reise.tage[stelle].kartentextAusrichtung = neu
                }
            )
        default:
            return binden(block, \.ausrichtung, gilt)
        }
    }

    /// Die Ausrichtung, die für Unterschriften im ganzen Buch gilt — der
    /// Wert, den der Picker zeigt, solange es keine Ausnahme gibt.
    private var buchausrichtung: Ausrichtung {
        werk.reise.typografie.bildunterschrift.ausrichtung
    }

    private func unterschriftsatz(eigen: Bool) -> String {
        var text = "Schrift, Größe und Farbe stellst du unter Ganzes Buch \u{2192} Schrift "
        text += "für alle Bildunterschriften auf einmal ein. "
        if eigen {
            text += "Die Ausrichtung gilt nur für dieses Bild und übersteht jedes "
            text += "Neuanordnen \u{2014} sie steht am Foto und nicht im Block."
        } else {
            text += "Die Ausrichtung folgt dem Buch; hier eingestellt gilt sie nur "
            text += "für dieses Bild."
        }
        return text
    }

    // WO DIESE KARTE HINGEHÖRT.
    //
    // Gefragt wird der Tag DES BLOCKS und nicht `werk.tag`. Das ist kein
    // Feinschliff: Seit 1.0.28 steht das ganze Buch untereinander, und der
    // „gewählte Tag" folgt dem, was oben im Bild steht. Wer eine Karte
    // antippt, während über ihr noch die letzte Seite des Vortags steht,
    // bekam bis 1.0.50 den Abschnitt des VORTAGS zu sehen — und stellte
    // dort etwas um, das er gar nicht gemeint hatte. Zeigte
    // `gewaehlterTag` auf einen Tag, den es nicht mehr gibt, fiel der
    // ganze Abschnitt sogar weg, und die Karteneinstellungen waren von
    // hier aus unerreichbar.
    private var kartenstelle: (block: Block, tag: Reisetag, stelle: Int)? {
        guard let block, block.inhalt == .karte,
              let ort = werk.block(block.id),
              werk.reise.tage.indices.contains(ort.tag) else { return nil }
        return (block, werk.reise.tage[ort.tag], ort.tag)
    }

    @ViewBuilder
    private func karteAbschnitt(_ block: Block) -> some View {
        if let (_, tag, stelle) = kartenstelle {
            let gilt = Kartenwahl.geltend(block: block, tag: tag, reise: werk.reise)

            // DIE KARTE IST AUCH NUR EIN BILD (ab 1.0.87).
            //
            // Derselbe Abschnitt wie beim Foto und an derselben Stelle im
            // Blatt: erst der Schalter, dann das Feld. Ein Textfeld, das
            // immer dasteht, sieht aus wie eine Pflichtangabe.
            Section {
                Toggle("Kartenunterschrift zeigen", isOn: Binding(
                    get: { tag.kartentextZeigen },
                    set: { neu in werk.kartenunterschriftUmschalten(tag.id, an: neu) }
                ))
                if tag.kartentextZeigen {
                    TextField("Kartenunterschrift", text: Binding(
                        get: { tag.kartentext },
                        set: { neu in werk.reise.tage[stelle].kartentext = neu }
                    ), axis: .vertical)
                    Picker("Ausrichtung", selection: Binding(
                        get: { tag.kartentextAusrichtung ?? buchausrichtung },
                        set: { neu in werk.reise.tage[stelle].kartentextAusrichtung = neu }
                    )) {
                        ForEach(Ausrichtung.allCases) { art in
                            Label(art.name, systemImage: art.symbol).tag(art)
                        }
                    }
                    .pickerStyle(.menu)
                    if tag.kartentextAusrichtung != nil {
                        Button("Wieder wie im Buch") {
                            werk.reise.tage[stelle].kartentextAusrichtung = nil
                        }
                    }
                }
            } header: {
                Text("Unterschrift")
            } footer: {
                Text("Sie steht am TAG und nicht am Block — eine Karte zeigt die Spur dieses Tages und wechselt ihn nie. Die Karte wird dafür um die Höhe der Zeile kürzer, statt zusätzlichen Platz zu verlangen.")
            }

            // DIESE EINE KARTE (ab 1.0.51).
            //
            // Ansage des Nutzers, 09/2026: „Hier wollte ich gerade
            // speziell nur für diese Karte Änderungen in den Einstellungen
            // treffen. Zum Beispiel, dass Standortpunkte doch angezeigt
            // werden und nicht nur die Linien. Offenbar kann ich das aber
            // nicht für einzelne Karten, sondern nur global."
            //
            // Es ist eine ABWEICHUNG und keine Kopie: Der Schalter aus
            // heißt „folgt dem Tag" und damit, wo der Tag nichts sagt,
            // „folgt dem Buch". Wer ihn anlegt, bekommt die geltende
            // Einstellung als Anfang — und kann sie jederzeit wieder
            // zurücknehmen.
            Section {
                Toggle("Eigene Einstellung nur für diese Karte", isOn: Binding(
                    get: { block.kartenbild != nil },
                    set: { an in
                        werk.karteAendern(block.id) { $0.kartenbild = an ? gilt.bild : nil }
                    }
                ))
                if block.kartenbild == nil {
                    LabeledContent("Gilt gerade", value: gilt.bildHerkunft.name)
                }
                LabeledContent("Punkte", value: "\(tag.spur.count)")
                if tag.hatStrecke {
                    LabeledContent("Länge", value: Spurbau.laengeText(tag.spur))
                }
            } header: {
                Text("Diese Karte")
            } footer: {
                Text(kartensatz(block))
            }

            if block.kartenbild != nil {
                KartenbildWahl(titel: "Nur diese Karte", bild: Binding(
                    get: { block.kartenbild ?? gilt.bild },
                    set: { neu in werk.karteAendern(block.id, merken: false) { $0.kartenbild = neu } }
                ))
            }

            // DER AUSSCHNITT.
            //
            // Bis 1.0.10 stand hier nur „Wieder automatisch rahmen" — das
            // Rückgängig zu einer Tat, die es gar nicht gab: Gesetzt werden
            // konnte der Ausschnitt nirgends. Gerahmt wurde deshalb immer
            // um die Spur, und bei einem einzigen Punkt sind das rund 900
            // Meter (`Kartenwerk.region`). Genau das war der Befund
            // (09/2026: „auf der Karte wird ja quasi nichts dargestellt.
            // Der Ort könnte sonst wo sein.").
            Section {
                LabeledContent("Zeigt", value: ausschnittstext(tag, ausschnitt: gilt.ausschnitt))
                Toggle("Eigener Ausschnitt nur für diese Karte", isOn: Binding(
                    get: { block.kartenausschnitt != nil },
                    set: { an in
                        guard an else {
                            werk.karteAendern(block.id) { $0.kartenausschnitt = nil }
                            return
                        }
                        let mitte = gilt.ausschnitt?.mitte
                            ?? Koordinate(Kartenwerk.region(Ausreisser.gerahmt(tag.spur),
                                                            ausschnitt: nil).center)
                        let feld = Kartenausschnitt(
                            mitte: mitte,
                            spanne: geltendeSpanne(tag, ausschnitt: gilt.ausschnitt)
                        )
                        werk.karteAendern(block.id) { $0.kartenausschnitt = feld }
                    }
                ))
                Button {
                    ausschnittOffen = true
                } label: {
                    Label("Ausschnitt auf der Karte wählen …", systemImage: "viewfinder")
                }
                // Die beiden Knöpfe daneben sind der kurze Weg: Wer nur
                // „etwas weiter weg" will, soll dafür keinen Bildschirm
                // öffnen müssen. Sie rechnen vom GELTENDEN Ausschnitt aus —
                // auch vom automatischen, wenn es noch keinen eigenen gibt.
                HStack {
                    Text("Maßstab")
                    Spacer()
                    Button("näher") {
                        ausschnittZoomen(block, tag, stelle: stelle, gilt: gilt, faktor: 0.55)
                    }
                    .buttonStyle(.bordered)
                    Button("weiter") {
                        ausschnittZoomen(block, tag, stelle: stelle, gilt: gilt, faktor: 1.8)
                    }
                    .buttonStyle(.bordered)
                }
                if block.kartenausschnitt != nil {
                    Button("Diese Karte wieder wie der Tag rahmen") {
                        werk.karteAendern(block.id) { $0.kartenausschnitt = nil }
                    }
                }
                if tag.kartenausschnitt != nil {
                    Button("Den ganzen Tag wieder automatisch rahmen") {
                        werk.merken()
                        werk.reise.tage[stelle].kartenausschnitt = nil
                    }
                }
            } header: {
                Text("Ausschnitt")
            } footer: {
                Text(ausschnittsatz(block))
            }

            // DER WEG NACH OBEN. Wer hier steht, hat die Frage gerade
            // („und für alle?") — dieselbe Überlegung wie beim Fotostil
            // seit 1.0.10. Der Tag steht dazwischen, weil es ihn gibt: Ein
            // Tag darf die Karte des Buches überschreiben, und ohne diesen
            // Schalter wüsste hinterher niemand mehr, welche Tage der
            // Buchgestaltung folgen und welche ihr eigenes Bild tragen.
            Section {
                Toggle("Eigene Karte für diesen Tag", isOn: Binding(
                    get: { tag.kartenbild != nil },
                    set: { an in
                        werk.merken()
                        werk.reise.tage[stelle].kartenbild = an ? werk.reise.kartenbild : nil
                    }
                ))
                Button {
                    // Seit 1.0.79 das eigene Kartenblatt und nicht mehr die
                    // Gestaltung: Dort lag es, solange jener Bildschirm die
                    // Karte auch im Namen führte.
                    blatt = .kartenstil
                } label: {
                    Label("Für alle Karten im Buch einstellen \u{2026}", systemImage: "map")
                }
            } header: {
                Text("Weiter oben")
            }

            if tag.kartenbild != nil {
                KartenbildWahl(titel: "Karte dieses Tages", bild: Binding(
                    get: { werk.reise.tage[stelle].kartenbild ?? werk.reise.kartenbild },
                    set: { werk.reise.tage[stelle].kartenbild = $0 }
                ))
            }
        }
    }

    // Wohin Maßstab und Kartenwahl schreiben, hängt am Schalter darüber —
    // und das gehört hingeschrieben, sonst stellt jemand hier etwas um und
    // findet es an der Karte von gestern wieder.
    private func ausschnittsatz(_ block: Block) -> String {
        var satz = "Ohne eigenen Ausschnitt rahmt die Karte die Tagesspur selbst. Bei "
        satz += "einem einzigen Punkt ist das ein Umkreis von rund einem Kilometer "
        satz += "\u{2014} dann steht wenig auf der Karte, woran sich der Ort erkennen "
        satz += "l\u{00E4}sst.\n\n"
        if block.kartenausschnitt == nil {
            satz += "Ma\u{00DF}stab und Kartenwahl schreiben gerade an den ganzen TAG. "
            satz += "Soll nur diese eine Karte anders stehen, zuerst den Schalter "
            satz += "dar\u{00FC}ber anlegen."
        } else {
            satz += "Ma\u{00DF}stab und Kartenwahl schreiben nur in DIESE Karte. Der "
            satz += "Ausschnitt des Tages bleibt, wie er ist."
        }
        return satz
    }

    // Der Fußtext des Kartenabschnitts — ausgelagert, weil ein `?:` mitten
    // in einer `+`-Kette den Typprüfer sprengt (die Lehre aus 1.0.38).
    private func kartensatz(_ block: Block) -> String {
        guard block.kartenbild == nil else {
            return "Diese Karte trägt ihre eigene Einstellung. Was am Tag oder am "
                + "ganzen Buch geändert wird, geht an ihr vorbei, bis der Schalter "
                + "wieder aus ist."
        }
        return "Ohne eigene Einstellung folgt diese Karte dem Tag \u{2014} und wo der "
            + "nichts sagt, dem ganzen Buch. Eine spätere Änderung am Buchganzen "
            + "trifft sie damit weiterhin."
    }

    private func lageAbschnitt(_ block: Block) -> some View {
        Section("Lage auf der Seite") {
            zahl("Links", wert: block.rahmen.x) { neu in
                werk.aendere(block.id, merken: false) { $0.rahmen.x = neu }
            }
            zahl("Oben", wert: block.rahmen.y) { neu in
                werk.aendere(block.id, merken: false) { $0.rahmen.y = neu }
            }
            zahl("Breite", wert: block.rahmen.breite) { neu in
                werk.aendere(block.id, merken: false) { $0.rahmen.breite = max(neu, 12) }
            }
            zahl("Höhe", wert: block.rahmen.hoehe) { neu in
                werk.aendere(block.id, merken: false) { $0.rahmen.hoehe = max(neu, 8) }
            }
            VStack(alignment: .leading) {
                LabeledContent("Drehung", value: String(format: "%.1f°", block.drehung))
                Slider(value: Binding(
                    get: { block.drehung },
                    // Über das Werk und nicht über `aendere`: Die
                    // Bildunterschrift dreht mit (ab 1.0.86), und zwei
                    // Wege zum Drehen liefen auseinander.
                    set: { neu in werk.drehe(block.id, auf: neu) }
                ), in: -15...15, step: 0.5)
            }
            Button("Auf dem Satzspiegel ausrichten") { ausrichten(block) }
        }
    }

    private func wirkungAbschnitt(_ block: Block) -> some View {
        let wirkung = werk.wirkung(block)
        return Section {
            // Was hier steht, ist eine ABWEICHUNG vom Buch. Wer nichts
            // anfasst, folgt der Einstellung unter „Buch“ → „Fotos“ — und
            // eine Änderung dort trifft dann auch diesen Block.
            if block.istFoto {
                Button {
                    blatt = .fotostil
                } label: {
                    Label(block.folgtDemBuch
                              ? "Folgt dem Buch \u{2013} für alle Fotos einstellen\u{2026}"
                              : "Für alle Fotos einstellen\u{2026}",
                          systemImage: "photo.stack")
                }
            }
            Picker("Schatten", selection: Binding(
                get: { wirkung.schatten },
                set: { neu in werk.aendere(block.id) { $0.schatten = neu } }
            )) {
                ForEach(Schattenart.allCases) { art in Text(art.name).tag(art) }
            }
            if block.istFoto {
                VStack(alignment: .leading) {
                    LabeledContent("Weißer Rand", value: String(format: "%.1f mm", wirkung.fotorand)
                        .replacingOccurrences(of: ".", with: ","))
                    // Der weiße Rand liegt AUSSERHALB des Rahmens und
                    // bestimmt damit, wie weit die Bildunterschrift
                    // abrückt (ab 1.0.92). Nachgezogen wird beim
                    // Loslassen, nicht bei jedem Bildpunkt: Der Lauf geht
                    // über jede Seite des Buches.
                    Slider(value: Binding(
                        get: { wirkung.fotorand },
                        set: { neu in werk.aendere(block.id, merken: false) { $0.fotorand = neu } }
                    ), in: 0...10, step: 0.5) { laeuft in
                        if !laeuft { werk.zeilenAnsBildLegen() }
                    }
                }
                if block.fotorand == nil,
                   block.fotoID.flatMap({ werk.foto($0)?.durchsichtig }) == true
                {
                    Text("Das Bild hat durchsichtige Stellen \u{2013} deshalb ohne weißen Rand. Mit dem Regler bekommt es trotzdem einen.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if !block.folgtDemBuch {
                    Button("Wieder wie im Buch") {
                        werk.aendere(block.id) { b in
                            b.schatten = nil
                            b.fotorand = nil
                            b.randbreite = nil
                            b.rand = nil
                        }
                        werk.zeilenAnsBildLegen()
                    }
                }
            }
            Toggle("Bis über den Rand (randabfallend)", isOn: Binding(
                get: { block.randabfallend },
                set: { an in randabfallendSetzen(block, an: an) }
            ))
            .disabled(werk.reise.gestaltung.anschnitt < 0.5)
        } header: {
            Text("Wirkung")
        } footer: {
            if werk.reise.gestaltung.anschnitt < 0.5 {
                Text("Randabfallend geht erst mit Anschnitt. Er steht unter Ganzes Buch → Ränder und Druckzugaben und sollte 3 mm betragen.")
            } else {
                Text("Randabfallend heißt: Der Block wird bis über die Schnittkante gezogen, damit nach dem Beschneiden kein weißer Faden stehen bleibt.")
            }
        }
    }

    private func rahmenAbschnitt(_ block: Block) -> some View {
        let wirkung = werk.wirkung(block)
        return Section {
            // Der Weg vom Einzelfall zum Ganzen — dieselbe Zeile wie beim
            // Foto, und aus demselben Grund: Wer hier steht, hat die Frage
            // gerade („Kann ich global einstellen, wie die Einstellungen
            // für die Textfelder sein sollen?", 09/2026).
            if block.inhalt.istText {
                Button {
                    blatt = .textstil
                } label: {
                    Label(block.folgtDemBuchAlsText
                              ? "Folgt dem Buch \u{2013} für alle Textfelder einstellen\u{2026}"
                              : "Für alle Textfelder einstellen\u{2026}",
                          systemImage: "textformat.size")
                }
            }
            // Dasselbe für die Karte (ab 1.0.119): Rand und Schatten aller
            // Karten stehen unter Ganzes Buch → Karten.
            if block.inhalt == .karte {
                Button {
                    blatt = .kartenstil
                } label: {
                    Label("Rand für alle Karten einstellen\u{2026}", systemImage: "map")
                }
            }
            VStack(alignment: .leading) {
                LabeledContent("Randbreite", value: String(format: "%.1f pt", wirkung.randbreite))
                Slider(value: Binding(
                    get: { wirkung.randbreite },
                    set: { neu in
                        werk.aendere(block.id, merken: false) {
                            $0.randbreite = neu
                            if neu > 0, $0.rand == nil { $0.rand = .leise }
                        }
                    }
                ), in: 0...6, step: 0.5)
            }
            ColorPicker("Randfarbe", selection: Binding(
                get: { (wirkung.randfarbe ?? .leise).farbe },
                set: { neu in werk.aendere(block.id, merken: false) { $0.rand = Farbwert(neu) } }
            ))
            // AUSschalten heißt seit 1.0.12 „hier ausdrücklich keiner" und
            // nicht mehr bloß „nichts Eigenes gesetzt": Gibt das Buch einen
            // Grund vor, käme der sonst zurück, und der Schalter täte
            // nichts. Ein Schalter, der nichts tut, ist ein kaputter.
            Toggle("Farbiger Grund", isOn: Binding(
                get: { wirkung.grund != nil },
                set: { an in
                    let buchgrund = werk.reise.gestaltung.textgrund
                    werk.aendere(block.id) {
                        $0.ohneGrund = !an
                        if an {
                            if $0.grund == nil, !$0.inhalt.istText || buchgrund == nil {
                                $0.grund = Farbwert(rot: 0.96, gruen: 0.95, blau: 0.92,
                                                    deckung: 0.85)
                            }
                            // Ein Grund ohne Innenabstand lässt die Schrift
                            // an der Kante der Fläche anfangen, und das
                            // sieht aus wie ein Satzfehler. Gesetzt wird er
                            // nur beim EINSCHALTEN und nie beim Ausschalten:
                            // Wer ihn danach von Hand ändert, soll ihn
                            // behalten.
                            if $0.inhalt.istText, $0.innenabstand == nil,
                               werk.reise.gestaltung.textinnenabstand <= 0
                            {
                                $0.innenabstand = 6
                            }
                        } else {
                            $0.grund = nil
                        }
                    }
                }
            ))
            if let grund = wirkung.grund {
                ColorPicker("Grundfarbe", selection: Binding(
                    get: { grund.farbe },
                    set: { neu in
                        werk.aendere(block.id, merken: false) {
                            $0.grund = Farbwert(neu, deckung: grund.deckung)
                        }
                    }
                ), supportsOpacity: false)
                // Die Deckkraft steht als EIGENER Schieber da und nicht nur
                // im Farbwähler von iOS: Dort liegt sie hinter einem Tipp
                // auf das Farbfeld, und wer sie sucht, findet sie nicht.
                // Sie ist hier auch nicht Schmuck, sondern der Zweck —
                // „So könnte beispielsweise auch Text auf einem
                // Hintergrundbild gemacht werden" (Ansage des Nutzers,
                // 09/2026): Ein halbdurchsichtiges Feld lässt das Bild
                // durch und die Schrift trotzdem lesbar bleiben.
                VStack(alignment: .leading) {
                    LabeledContent("Deckkraft",
                                   value: "\(Int((grund.deckung * 100).rounded())) %")
                    Slider(value: Binding(
                        get: { grund.deckung },
                        set: { neu in
                            werk.aendere(block.id, merken: false) {
                                var farbe = $0.grund ?? grund
                                farbe.deckung = neu
                                $0.grund = farbe
                            }
                        }
                    ), in: 0...1)
                }
            }
            if block.inhalt.istText {
                VStack(alignment: .leading) {
                    LabeledContent("Innenabstand",
                                   value: Druckmass.mmText(wirkung.textrand))
                    Slider(value: Binding(
                        get: { wirkung.textrand },
                        set: { neu in
                            werk.aendere(block.id, merken: false) { $0.innenabstand = neu }
                        }
                    ), in: 0...40, step: 1)
                }
                if !block.folgtDemBuchAlsText {
                    Button("Wieder wie im Buch") {
                        werk.aendere(block.id) { b in
                            b.schatten = nil
                            b.randbreite = nil
                            b.rand = nil
                            b.grund = nil
                            b.innenabstand = nil
                            b.ohneGrund = false
                        }
                    }
                }
            }
        } header: {
            Text("Rand und Grund")
        } footer: {
            if block.inhalt.istText {
                Text("Der Innenabstand hält die Schrift vom Rand des Kastens weg — ohne ihn fängt sie unmittelbar an der Kante der Fläche an. Er wird mitgerechnet: Der Hinweis „Text passt nicht\u{201C} und die Druckprüfung messen mit ihm.")
            } else {
                Text("Der Grund liegt unter dem Inhalt des Blocks, die Linie außen darum herum.")
            }
        }
    }

    private func werkzeugAbschnitt(_ block: Block) -> some View {
        Section {
            // ZWEITER ZUGANG, EINE STELLE (ab 1.0.65). Dieselben drei
            // Handgriffe wie im Blockmenü unten in der Leiste und dieselben
            // Funktionen im Werk — zwei Fassungen liefen auseinander.
            Button("Ausschneiden", systemImage: "scissors") {
                werk.blockAusschneiden(block.id)
            }
            Button("Kopieren", systemImage: "doc.on.doc") {
                werk.blockInDieAblage(block.id)
            }
            Button("Nach vorn holen", systemImage: "square.3.layers.3d.top.filled") {
                werk.blockNachVorn(block.id)
            }
            Button(role: .destructive) {
                werk.blockLoeschen(block.id)
            } label: {
                Label("Block entfernen", systemImage: "trash")
            }
        } footer: {
            Text("Ausgeschnitten oder kopiert liegt der Block in der Zwischenablage: Tippe danach die Zielseite an — auch in einem anderen Tag oder auf dem Umschlag — und wähle im Plus-Menü „Einfügen“. Ein entfernter Fotoblock nimmt das Foto nicht mit; es bleibt in der Ablage und lässt sich wieder einsetzen.")
        }
    }

    // MARK: - Hilfen

    private var zeitform: DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "d. MMM yyyy, HH:mm"
        f.timeZone = TimeZone(secondsFromGMT: 0)
        return f
    }

    private func zahl(_ name: String, wert: Double, setzen: @escaping (Double) -> Void) -> some View {
        HStack {
            Text(name)
            Spacer()
            // Angezeigt wird in MILLIMETERN: Ein Buch wird in Millimetern
            // bestellt, und niemand kann einschätzen, ob 184 Punkte viel
            // sind. Gespeichert bleibt es in Punkten.
            TextField(name, value: Binding(
                get: { Druckmass.mm(wert) },
                set: { setzen(Druckmass.pt($0)) }
            ), format: .number.precision(.fractionLength(1)))
                .multilineTextAlignment(.trailing)
                .keyboardType(.numbersAndPunctuation)
                .frame(width: 80)
            Text("mm").foregroundStyle(.tertiary).font(.caption)
        }
    }

    private func binden<W>(_ block: Block, _ pfad: WritableKeyPath<Schriftabweichung, W?>,
                           _ gilt: W) -> Binding<W>
    {
        Binding(
            get: { block.abweichung[keyPath: pfad] ?? gilt },
            set: { neu in
                werk.aendere(block.id, merken: false) { $0.abweichung[keyPath: pfad] = neu }
            }
        )
    }

    // Randabfallend ist keine Marke, die man nur setzt — der Block muss
    // auch wirklich bis in den Anschnitt reichen. Beides getrennt zu
    // machen, hieße einen Schalter anzubieten, der nichts tut.
    private func randabfallendSetzen(_ block: Block, an: Bool) {
        let anschnitt = werk.reise.gestaltung.anschnittPt
        let bogen = werk.reise.gestaltung.randabfallend(werk.reise.format)
        let satz = werk.reise.gestaltung.satzspiegel(werk.reise.format)
        werk.aendere(block.id) { b in
            b.randabfallend = an
            guard an else { return }
            // Die Kanten, die schon nah am Papierrand liegen, werden über
            // ihn hinausgezogen; die anderen bleiben, wo sie sind. Ein
            // Block in der Seitenmitte soll nicht plötzlich die ganze Seite
            // füllen.
            let nah = anschnitt * 2 + 6
            var r = b.rahmen
            if r.x <= satz.minX + nah {
                let rechts = r.x + r.breite
                r.x = bogen.minX
                r.breite = rechts - r.x
            }
            if r.x + r.breite >= satz.maxX - nah { r.breite = bogen.maxX - r.x }
            if r.y <= satz.minY + nah {
                let unten = r.y + r.hoehe
                r.y = bogen.minY
                r.hoehe = unten - r.y
            }
            if r.y + r.hoehe >= satz.maxY - nah { r.hoehe = bogen.maxY - r.y }
            b.rahmen = r
        }
    }

    private func ausrichten(_ block: Block) {
        let satz = werk.reise.gestaltung.satzspiegel(werk.reise.format)
        werk.aendere(block.id) { b in
            b.rahmen.x = satz.minX
            b.rahmen.breite = satz.width
        }
    }
}
