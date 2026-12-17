import SwiftUI

// MARK: - Halten zum Bestätigen

/// Ein Häkchen, das sich nicht aus Versehen setzen lässt.
///
/// **Setzen:** gedrückt halten, bis sich der Ring füllt (0,8 s) — ein Tipp
/// beim Scrollen reicht dafür nicht. Ein kurzer Tipp sagt nur, wie es geht.
/// **Zurücknehmen:** antippen und in einer Rückfrage bestätigen. Beide Wege
/// sind absichtlich verschieden: Das Setzen geschieht oft, das Zurücknehmen
/// selten, und es soll sich auch so anfühlen.
struct HaltenSchalter: View {
    var titel: String
    var untertitel: String?
    var symbol: String
    var farbe: Color
    var gesetztAm: Date?
    var gesperrt = false
    var setzen: () -> Void
    var zuruecknehmen: () -> Void
    /// Ist dies gesetzt, lässt sich das Datum eines erledigten Schritts
    /// ändern — „überwiesen am 12.12.", auch wenn erst heute bestätigt.
    var datumAendern: ((Date) -> Void)? = nil

    @State private var fuellung: CGFloat = 0
    @State private var datumOffen = false
    @State private var neuesDatum = Date()
    @State private var haelt = false
    @State private var hinweis = false
    @State private var rueckfrage = false
    private let dauer = 0.8

    var body: some View {
        HStack(spacing: 14) {
            knopf
            VStack(alignment: .leading, spacing: 2) {
                Text(titel).font(.body.weight(.semibold))
                    .foregroundStyle(gesperrt ? .secondary : .primary)
                if let gesetztAm {
                    Text("am " + gesetztAm.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "de_DE"))))
                        .font(.footnote).foregroundStyle(farbe)
                } else if hinweis {
                    Text("Zum Bestätigen gedrückt halten")
                        .font(.footnote.weight(.medium)).foregroundStyle(farbe)
                        .transition(.opacity)
                } else if let untertitel {
                    Text(untertitel).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .opacity(gesperrt ? 0.5 : 1)
        .onTapGesture {
            guard !gesperrt else { return }
            if gesetztAm != nil {
                rueckfrage = true
            } else {
                withAnimation { hinweis = true }
                Task {
                    try? await Task.sleep(for: .seconds(2))
                    withAnimation { hinweis = false }
                }
            }
        }
        .onLongPressGesture(minimumDuration: dauer, maximumDistance: 24) {
            guard gesetztAm == nil, !gesperrt else { return }
            setzen()
            fuellung = 0
        } onPressingChanged: { drueckt in
            guard gesetztAm == nil, !gesperrt else { return }
            haelt = drueckt
            if drueckt {
                withAnimation(.linear(duration: dauer)) { fuellung = 1 }
            } else if gesetztAm == nil {
                withAnimation(.easeOut(duration: 0.2)) { fuellung = 0 }
            }
        }
        .sensoryFeedback(.success, trigger: gesetztAm != nil) { alt, neu in !alt && neu }
        .sensoryFeedback(.impact(weight: .light), trigger: haelt) { _, neu in neu }
        .confirmationDialog(datumAendern == nil ? "„\(titel)\u{201C} zurücknehmen?" : titel,
                            isPresented: $rueckfrage, titleVisibility: .visible) {
            if datumAendern != nil {
                Button("Datum ändern") {
                    neuesDatum = gesetztAm ?? Date()
                    datumOffen = true
                }
            }
            Button("Zurücknehmen", role: .destructive, action: zuruecknehmen)
        } message: {
            Text(datumAendern == nil ? "Der Schritt gilt dann wieder als offen."
                 : "Datum ändern, oder zurücknehmen – dann gilt der Schritt wieder als offen.")
        }
        .sheet(isPresented: $datumOffen) {
            NavigationStack {
                DatePicker(titel, selection: $neuesDatum, in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.locale, Locale(identifier: "de_DE"))
                    .tint(farbe)
                    .padding()
                    .navigationTitle(titel)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { datumOffen = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Übernehmen") {
                                datumAendern?(neuesDatum)
                                datumOffen = false
                            }
                            .fontWeight(.bold)
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(gesetztAm != nil ? "erledigt" : "offen")
        .accessibilityAction(named: gesetztAm != nil ? "Zurücknehmen" : "Bestätigen") {
            if gesetztAm != nil { rueckfrage = true } else { setzen() }
        }
    }

    private var knopf: some View {
        ZStack {
            Circle().fill(gesetztAm != nil ? farbe : farbe.opacity(0.12))
            Circle().trim(from: 0, to: fuellung)
                .stroke(farbe, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(2)
            Image(systemName: gesetztAm != nil ? "checkmark" : symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(gesetztAm != nil ? .white : farbe)
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(width: 44, height: 44)
        .scaleEffect(haelt ? 0.9 : 1)
        .animation(.spring(duration: 0.3), value: haelt)
        .animation(.spring(duration: 0.45, bounce: 0.5), value: gesetztAm != nil)
    }
}

// MARK: - Betrag

/// Ein Eurofeld, das deutsch schreibt und liest („1.234,56"). Gespeichert
/// wird in Cent.
struct BetragFeld: View {
    var titel: String
    @Binding var cent: Int?
    var vorschlag: Int? = nil

    @State private var text = ""
    @FocusState private var fokus: Bool

    var body: some View {
        HStack {
            Text(titel).foregroundStyle(.secondary)
            Spacer()
            TextField(vorschlag.map { Geld.text($0, zeichen: false) } ?? "0,00", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.body.monospacedDigit().weight(.semibold))
                .focused($fokus)
                .frame(maxWidth: 160)
            Text("€").foregroundStyle(.secondary)
        }
        .onAppear { text = cent.map { Geld.text($0, zeichen: false) } ?? "" }
        .onChange(of: cent) { _, neu in
            if !fokus { text = neu.map { Geld.text($0, zeichen: false) } ?? "" }
        }
        .onChange(of: text) { _, neu in
            if fokus { cent = Geld.cent(aus: neu) }
        }
        .onChange(of: fokus) { _, jetzt in
            if !jetzt { text = cent.map { Geld.text($0, zeichen: false) } ?? "" }
        }
    }
}

// MARK: - Datum

/// Ein Datum, das auch fehlen darf.
struct DatumFeld: View {
    var titel: String
    @Binding var tag: Kalendertag?
    var hinweis: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(titel)
                Spacer()
                if let t = tag {
                    DatePicker("", selection: Binding(get: { t.datum }, set: { tag = Kalendertag($0) }),
                               displayedComponents: .date)
                        .labelsHidden()
                        .environment(\.locale, Locale(identifier: "de_DE"))
                    Button {
                        tag = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                } else {
                    Button("Datum setzen") { tag = .heute }
                        .font(.subheadline.weight(.medium))
                }
            }
            if let hinweis, tag != nil {
                Text(hinweis).font(.caption).foregroundStyle(Stil.bernstein)
            }
        }
    }
}

// MARK: - Erkannt-Marke

/// Ein kleiner Funke an Feldern, die die Texterkennung gefüllt hat — damit
/// man weiß, was man prüfen sollte.
struct ErkanntMarke: View {
    var body: some View {
        Image(systemName: "sparkles")
            .font(.caption.weight(.bold))
            .foregroundStyle(Stil.violett.gradient)
            .accessibilityLabel("automatisch erkannt")
    }
}

// MARK: - Kopieren

struct KopierZeile: View {
    var titel: String
    var wert: String
    var schrift: Font = .body.monospaced()
    @State private var kopiert = false

    var body: some View {
        Button {
            // Die IBAN ohne Leerzeichen — so nimmt sie jedes Banking-Formular.
            UIPasteboard.general.string = titel == "IBAN" ? wert.replacingOccurrences(of: " ", with: "") : wert
            withAnimation(.spring) { kopiert = true }
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                withAnimation { kopiert = false }
            }
        } label: {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titel).font(.caption).foregroundStyle(.secondary)
                    Text(wert.isEmpty ? "—" : wert).font(schrift).foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: kopiert ? "checkmark.circle.fill" : "doc.on.doc")
                    .foregroundStyle(kopiert ? Stil.minze : Stil.petrol)
                    .contentTransition(.symbolEffect(.replace))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(wert.isEmpty)
        .sensoryFeedback(.success, trigger: kopiert) { _, neu in neu }
    }
}

// MARK: - Ausdrucke je Rechnung

/// Wie viele Ausdrucke diese Rechnung noch braucht — mit Plus und Minus.
/// Vorbelegt mit der Vorgabe der Person; abweichend steht das dabei.
struct KopienWahl: View {
    var anzahl: Int
    var vorgabe: Int
    var gedrucktAm: Date?
    var setzen: (Int) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: anzahl > 0 ? "printer.fill" : "printer")
                .font(.title3)
                .foregroundStyle(anzahl > 0 ? Stil.petrol : Color.secondary)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(titel)
                    .font(.subheadline.weight(.semibold))
                    .contentTransition(.numericText())
                Text(zeile).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Stepper("Ausdrucke", value: Binding(get: { anzahl }, set: { neu in withAnimation(.spring) { setzen(neu) } }),
                    in: 0...9)
                .labelsHidden()
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(titel)
        .accessibilityAdjustableAction { richtung in
            switch richtung {
            case .increment: setzen(min(9, anzahl + 1))
            case .decrement: setzen(max(0, anzahl - 1))
            @unknown default: break
            }
        }
    }

    private var titel: String {
        switch anzahl {
        case 0: return "Kein Ausdruck nötig"
        case 1: return "1 Ausdruck nötig"
        default: return "\(anzahl) Ausdrucke nötig"
        }
    }

    private var zeile: String {
        if anzahl == 0, let gedrucktAm {
            return "gedruckt am " + Kalendertag(gedrucktAm).text
        }
        if anzahl == vorgabe { return "wie bei der Person eingestellt" }
        return "abweichend – die Person hat \(vorgabe)"
    }
}
