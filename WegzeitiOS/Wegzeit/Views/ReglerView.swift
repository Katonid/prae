import SwiftUI

/// Uhrzeit, Werte und der Schieberegler.
struct ReglerView: View {
    @Environment(Modell.self) private var modell

    var body: some View {
        @Bindable var modell = modell
        if let verlauf = modell.verlauf, let stand = modell.stand {
            VStack(spacing: 10) {
                if (modell.datei?.tracks.count ?? 0) > 1 { trackwahl }
                kopf(verlauf, stand)
                HStack(spacing: 12) {
                    schritt("Voriger Punkt", "chevron.left") {
                        modell.stelle = verlauf.voriger(vor: modell.stelle)
                    }
                    .disabled(modell.stelle <= 0)
                    Slider(value: $modell.stelle, in: 0...max(verlauf.laenge, 0.001))
                        .accessibilityLabel(verlauf.hatZeiten ? "Zeitpunkt" : "Stelle auf der Strecke")
                        .accessibilityValue(ansage(stand))
                    schritt("Nächster Punkt", "chevron.right") {
                        modell.stelle = verlauf.naechster(nach: modell.stelle)
                    }
                    .disabled(modell.stelle >= verlauf.laenge)
                }
                fuss(verlauf)
                if verlauf.hatPausen {
                    Toggle("Pausen überspringen", isOn: $modell.pausenUeberspringen)
                        .font(.subheadline)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
    }

    private var trackwahl: some View {
        Picker("Track", selection: Binding(get: { modell.trackNr }, set: { modell.waehlen($0) })) {
            if modell.datei?.alleZusammen != nil {
                Text("Alle Tracks").tag(Int?.none)
            }
            ForEach(modell.datei?.tracks.indices ?? 0..<0, id: \.self) { nr in
                Text(modell.trackname(nr)).tag(Int?.some(nr))
            }
        }
        .pickerStyle(.menu)
        .lineLimit(1)
    }

    private func kopf(_ verlauf: Verlauf, _ stand: Verlauf.Stand) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                if let zeit = stand.ort.zeit, verlauf.hatZeiten {
                    Text(uhrzeit(zeit, sekunden: true))
                        .font(.title.weight(.semibold))
                    Text(datum(zeit))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(kilometer(stand.strecke))
                        .font(.title.weight(.semibold))
                    Text("Datei ohne Uhrzeiten")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            if verlauf.hatZeiten {
                wert("Strecke", kilometer(stand.strecke))
                wert("Tempo", stand.tempo.map { zahl($0 * 3.6, $0 * 3.6 < 20 ? 1 : 0) + " km/h" } ?? "–")
            }
            if let hoehe = stand.ort.hoehe {
                wert("Höhe", zahl(hoehe, 0) + " m")
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private func wert(_ name: String, _ inhalt: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(inhalt).font(.subheadline.weight(.medium))
            Text(name).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .padding(.leading, 6)
    }

    private func schritt(_ name: String, _ symbol: String, _ tun: @escaping () -> Void) -> some View {
        Button(action: tun) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .frame(width: 36, height: 36)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .buttonRepeatBehavior(.enabled)  // gedrückt halten läuft weiter
        .accessibilityLabel(name)
    }

    /// Anfang und Ende unter dem Regler.
    private func fuss(_ verlauf: Verlauf) -> some View {
        HStack {
            if verlauf.hatZeiten, let a = verlauf.punkte.first?.zeit, let e = verlauf.punkte.last?.zeit {
                let mehrtaegig = !kalender.isDate(Date(timeIntervalSince1970: a),
                                                  inSameDayAs: Date(timeIntervalSince1970: e))
                Text(rand(a, mehrtaegig))
                Spacer()
                Text(rand(e, mehrtaegig))
            } else {
                Text("Start")
                Spacer()
                Text(kilometer(verlauf.meter))
            }
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }

    // MARK: Texte

    private static let sprache = Locale(identifier: "de_DE")

    private var kalender: Calendar {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = modell.zone
        return k
    }

    private func format(_ zeit: Double, _ stil: Date.FormatStyle) -> String {
        var stil = stil.locale(Self.sprache)
        stil.timeZone = modell.zone
        return Date(timeIntervalSince1970: zeit).formatted(stil)
    }

    private func uhrzeit(_ zeit: Double, sekunden: Bool) -> String {
        let stil = Date.FormatStyle().hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
        return format(zeit, sekunden ? stil.second(.twoDigits) : stil)
    }

    /// Datum, und die Zeitzone dazu, sobald sie von der des Geräts abweicht.
    private func datum(_ zeit: Double) -> String {
        let tag = format(zeit, .init().weekday(.abbreviated).day().month(.abbreviated).year())
        let moment = Date(timeIntervalSince1970: zeit)
        guard modell.zone.secondsFromGMT(for: moment) != TimeZone.current.secondsFromGMT(for: moment)
        else { return tag }
        return tag + " · " + (modell.zone.abbreviation(for: moment) ?? "Ortszeit")
    }

    private func rand(_ zeit: Double, _ mitTag: Bool) -> String {
        let uhr = uhrzeit(zeit, sekunden: false)
        return mitTag ? format(zeit, .init().day().month(.defaultDigits)) + " " + uhr : uhr
    }

    private func zahl(_ z: Double, _ stellen: Int) -> String {
        z.formatted(.number.precision(.fractionLength(stellen)).locale(Self.sprache))
    }

    private func kilometer(_ m: Double) -> String { zahl(m / 1000, m < 100_000 ? 2 : 0) + " km" }

    private func ansage(_ stand: Verlauf.Stand) -> String {
        if let zeit = stand.ort.zeit { return uhrzeit(zeit, sekunden: true) }
        return kilometer(stand.strecke)
    }
}
