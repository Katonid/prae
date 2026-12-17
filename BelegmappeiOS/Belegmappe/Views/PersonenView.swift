import SwiftUI

/// „Für wen?" — die Frage beim Start. Je Person eine Karte mit dem, was
/// gerade offen ist, damit man schon hier sieht, wo etwas drängt.
struct PersonenwahlView: View {
    @Environment(Belegwerk.self) private var werk
    @State private var neuePerson = false
    @State private var erschienen = false
    @State private var bearbeitet: Person?

    var body: some View {
        ZStack {
            Aurora()
            ScrollView {
                VStack(spacing: 22) {
                    VStack(spacing: 6) {
                        Text(begruessung)
                            .font(.title3.weight(.medium))
                            .foregroundStyle(.white.opacity(0.7))
                        Text("Für wen?")
                            .font(.system(size: 40, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .padding(.top, 40)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 14)], spacing: 14) {
                        ForEach(Array(werk.personen.enumerated()), id: \.element.id) { i, p in
                            karte(p, index: i)
                        }
                        if werk.personen.count > 1 {
                            karte(nil, index: werk.personen.count)
                        }
                        Button {
                            neuePerson = true
                        } label: {
                            VStack(spacing: 10) {
                                Image(systemName: "person.crop.circle.badge.plus")
                                    .font(.system(size: 38, weight: .light))
                                Text("Person anlegen").font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(maxWidth: .infinity, minHeight: 170)
                            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .strokeBorder(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                        }
                        .buttonStyle(.plain)
                        .opacity(erschienen ? 1 : 0)
                    }
                    .padding(.horizontal)
                }
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $neuePerson) {
            PersonEditor(person: Person(name: "", farbe: werk.personen.count))
        }
        .sheet(item: $bearbeitet) { p in PersonEditor(person: p) }
        .onAppear {
            withAnimation(.spring(duration: 0.7, bounce: 0.3).delay(0.1)) { erschienen = true }
        }
    }

    private var begruessung: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<11: return "Guten Morgen"
        case 11..<17: return "Hallo"
        case 17..<22: return "Guten Abend"
        default: return "Gute Nacht"
        }
    }

    private func karte(_ p: Person?, index: Int) -> some View {
        let k = werk.kennzahlen(fuer: p?.id)
        let zuletzt = werk.einstellungen.letztePerson == (p?.id.uuidString ?? "alle")
        return Button {
            withAnimation(.spring(duration: 0.55, bounce: 0.2)) { werk.waehle(p?.id) }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Avatar(person: p, groesse: 52)
                    Spacer()
                    if k.ueberfaellig > 0 {
                        Plakette(text: "\(k.ueberfaellig)", symbol: "exclamationmark.triangle.fill", farbe: Stil.koralle)
                    } else if k.faelligBald > 0 {
                        Plakette(text: "\(k.faelligBald)", symbol: "clock.fill", farbe: Stil.bernstein)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 3) {
                    Text(p?.name ?? "Alle")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(zeile(k, p))
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 170, alignment: .leading)
            .glassEffect(.regular.tint((p.map { Stil.person($0.farbe) } ?? Stil.violett).opacity(0.35)).interactive(),
                         in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if zuletzt {
                    Circle().fill(Stil.minze).frame(width: 8, height: 8).padding(10)
                        .accessibilityLabel("zuletzt gewählt")
                }
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let p {
                Button { bearbeitet = p } label: { Label("\(p.vorname) bearbeiten", systemImage: "pencil") }
            }
        }
        .opacity(erschienen ? 1 : 0)
        .offset(y: erschienen ? 0 : 30)
        .animation(.spring(duration: 0.6, bounce: 0.3).delay(Double(index) * 0.06), value: erschienen)
    }

    private func zeile(_ k: Belegwerk.Kennzahlen, _ p: Person?) -> String {
        if k.anzahlOffen == 0 && k.anzahlErstattungOffen == 0 {
            return p.map { $0.aufteilung } ?? "Alles erledigt"
        }
        var teile: [String] = []
        if k.anzahlOffen > 0 { teile.append("\(Geld.text(k.zuZahlen)) zu zahlen") }
        if k.erstattungOffen > 0 { teile.append("\(Geld.text(k.erstattungOffen)) Erstattung offen") }
        return teile.joined(separator: "\n")
    }
}

// MARK: - Einrichtung

/// Der allererste Start: noch keine Person. Statt einer leeren Liste die
/// Frage, für wen die Mappe angelegt wird.
struct EinrichtungView: View {
    @State private var anlegen = false

    var body: some View {
        ZStack {
            Aurora()
            VStack(spacing: 26) {
                Spacer()
                Markenzeichen(groesse: 130)
                VStack(spacing: 12) {
                    Text("Willkommen in der Belegmappe")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .multilineTextAlignment(.center)
                    Text("Scannen, erkennen, bezahlen, einreichen, erstatten – jede Arztrechnung an einem Ort, für jede Person der Familie.")
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal)
                }
                .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 14) {
                    punkt("doc.viewfinder", "Scannen wie ein Profi", "Ränder finden, gerade ziehen, Texte lesen")
                    punkt("percent", "Beihilfe und Kasse", "Erstattung je Person mit eigenem Satz")
                    punkt("bell.badge", "Nie mehr Mahnungen", "Erinnerung vor dem Zahlungsziel")
                    punkt("icloud", "Auf allen Geräten", "Abgleich und Ordner in iCloud Drive")
                }
                .padding(20)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal)
                Spacer()
                Button {
                    anlegen = true
                } label: {
                    Text("Erste Person anlegen")
                        .font(.headline)
                        .frame(maxWidth: 360)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .tint(Stil.petrol)
                .padding(.horizontal, 30)
                Spacer().frame(height: 30)
            }
            .frame(maxWidth: 600)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $anlegen) {
            PersonEditor(person: Person(name: "", farbe: 0))
        }
    }

    private func punkt(_ symbol: String, _ titel: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Stil.minze)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(titel).font(.subheadline.weight(.bold)).foregroundStyle(.white)
                Text(text).font(.footnote).foregroundStyle(.white.opacity(0.7))
            }
        }
    }
}

// MARK: - Person bearbeiten

struct PersonEditor: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    @State var person: Person
    @State private var eigenerSatz = false
    @State private var loeschfrage = false

    private var istNeu: Bool { werk.person(person.id) == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        Avatar(person: person.name.isEmpty ? Person(name: "?", farbe: person.farbe) : person, groesse: 84)
                            .animation(.spring, value: person.farbe)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                    TextField("Name", text: $person.name)
                        .font(.title3.weight(.semibold))
                        .textContentType(.name)
                    farbwahl
                }

                Section {
                    aufteilungsbalken
                        .listRowInsets(EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16))
                    Picker("Beihilfesatz", selection: Binding(
                        get: { eigenerSatz ? -1 : person.beihilfeProzent },
                        set: { neu in
                            if neu == -1 { eigenerSatz = true } else {
                                eigenerSatz = false
                                withAnimation(.spring) { person.beihilfeProzent = neu }
                            }
                        })) {
                        Text("50 %").tag(50)
                        Text("70 %").tag(70)
                        Text("80 %").tag(80)
                        Text("Eigener").tag(-1)
                    }
                    .pickerStyle(.segmented)
                    if eigenerSatz {
                        Stepper("Beihilfe: \(person.beihilfeProzent) %",
                                value: Binding(get: { person.beihilfeProzent },
                                               set: { neu in withAnimation(.spring) { person.beihilfeProzent = neu } }),
                                in: 0...100, step: 5)
                    }
                } header: {
                    Text("Wer trägt wie viel?")
                } footer: {
                    Text("Üblich sind 50 % für Beihilfeberechtigte, 70 % für Ehegatten und Versorgungsempfänger, 80 % für Kinder. Den Rest trägt die private Krankenversicherung. 0 % heißt: keine Beihilfe.")
                }

                Section {
                    LabeledContent {
                        TextField("z. B. Debeka, DBK, Allianz", text: $person.kasse)
                            .multilineTextAlignment(.trailing)
                    } label: {
                        Label("Krankenkasse", systemImage: "cross.case.fill").foregroundStyle(Stil.petrol)
                    }
                    LabeledContent {
                        TextField("z. B. LBV NRW", text: $person.beihilfestelle)
                            .multilineTextAlignment(.trailing)
                    } label: {
                        Label("Beihilfestelle", systemImage: "building.columns.fill").foregroundStyle(Stil.violett)
                    }
                } header: {
                    Text("Wo eingereicht wird")
                } footer: {
                    Text("Die Namen stehen an jeder Rechnung bei „eingereicht\u{201C}.")
                }

                Section {
                    Picker("Ausdrucke je Rechnung", selection: $person.kopien) {
                        Text("0").tag(0)
                        Text("1").tag(1)
                        Text("2").tag(2)
                    }
                    .pickerStyle(.segmented)
                    Text(kopienErklaerung)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .animation(.default, value: person.kopien)
                } header: {
                    Text("Ausdrucke je Rechnung")
                } footer: {
                    Text("Gedruckt wird gleich beim Erfassen oder gesammelt über das Druckersymbol in der Übersicht – dort nur, was noch nicht eingereicht und noch nicht gedruckt ist.")
                }

                if !istNeu {
                    Section {
                        Button("Person löschen", role: .destructive) { loeschfrage = true }
                            .disabled(!werk.kannLoeschen(person))
                    } footer: {
                        if !werk.kannLoeschen(person) {
                            Text("Solange Rechnungen dieser Person in der Mappe liegen, lässt sie sich nicht löschen.")
                        }
                    }
                }
            }
            .navigationTitle(istNeu ? "Neue Person" : "Person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { schliessen() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        person.name = person.name.trimmingCharacters(in: .whitespaces)
                        werk.personSichern(person)
                        if istNeu && werk.personen.count == 1 { werk.waehle(person.id) }
                        schliessen()
                    }
                    .disabled(person.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("\(person.name) löschen?", isPresented: $loeschfrage, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    werk.personLoeschen(person)
                    schliessen()
                }
            }
            .onAppear { eigenerSatz = ![50, 70, 80].contains(person.beihilfeProzent) }
        }
    }

    private var kopienErklaerung: String {
        switch person.kopien {
        case 0: return "Alles wird per App eingereicht – keine Ausdrucke."
        case 1: return "Das erhaltene Exemplar geht an die Krankenkasse, ein Ausdruck an die Beihilfestelle."
        default: return "Zwei Ausdrucke von jeder Rechnung."
        }
    }

    private var farbwahl: some View {
        HStack(spacing: 10) {
            ForEach(0..<Stil.personenfarben.count, id: \.self) { i in
                Circle()
                    .fill(Stil.verlauf(i))
                    .frame(width: 30, height: 30)
                    .overlay(Circle().strokeBorder(.primary.opacity(person.farbe == i ? 0.9 : 0), lineWidth: 2.5).padding(-4))
                    .onTapGesture { person.farbe = i }
                    .accessibilityLabel("Farbe \(i + 1)")
                    .accessibilityAddTraits(person.farbe == i ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    private var aufteilungsbalken: some View {
        let b = person.beihilfeProzent
        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { g in
                HStack(spacing: 3) {
                    if b > 0 {
                        RoundedRectangle(cornerRadius: 8).fill(Stil.violett.gradient)
                            .frame(width: max(0, (g.size.width - 3) * CGFloat(b) / 100))
                            .overlay(Text("\(b) %").font(.caption.weight(.bold)).foregroundStyle(.white))
                    }
                    if b < 100 {
                        RoundedRectangle(cornerRadius: 8).fill(Stil.petrol.gradient)
                            .overlay(Text("\(100 - b) %").font(.caption.weight(.bold)).foregroundStyle(.white))
                    }
                }
            }
            .frame(height: 30)
            HStack {
                Label("Beihilfe", systemImage: "building.columns.fill").foregroundStyle(Stil.violett)
                Spacer()
                Label("Krankenkasse", systemImage: "cross.case.fill").foregroundStyle(Stil.petrol)
            }
            .font(.caption.weight(.semibold))
        }
    }
}
