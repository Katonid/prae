import SwiftUI

/// Der Auftakt beim Öffnen — und zugleich der Sperrbildschirm.
///
/// Das Zeichen baut sich auf: Blätter fächern auf, ein Scanstrahl läuft
/// über die vordere Seite, das Häkchen springt hinein, der Name erscheint
/// Buchstabe für Buchstabe. Währenddessen fragt die App schon nach Face ID,
/// damit der Auftakt keine Wartezeit ist, sondern die Zeit füllt, die das
/// Entsperren ohnehin braucht.
///
/// Face ID startet von selbst — niemand soll erst auf „Entsperren" tippen
/// müssen (Ansage des Nutzers, 1.0.4). Die Sperre setzt ein, wenn die App in
/// den Hintergrund geht; dann erscheint diese Ansicht, solange die App noch
/// HINTEN ist, und eine Abfrage dort lehnt iOS ab. Deshalb wird beim
/// nächsten Aktivwerden still neu gefragt. Der Knopf ist nur der Rückfall,
/// wenn jemand abgebrochen hat oder nicht erkannt wurde.
struct StartView: View {
    var vollerAuftakt: Bool
    var sperreAn: Bool
    var fertig: () -> Void

    @State private var stufe = 0
    @State private var strahl: CGFloat = -1
    @State private var buchstaben = 0
    @State private var fehlgeschlagen = false
    @State private var pruefe = false
    /// In dieser Vordergrund-Runde schon von selbst gefragt? Die Abfrage
    /// macht die App kurz inaktiv und wieder aktiv — ohne diese Marke fragte
    /// sie nach einem Abbruch endlos neu.
    @State private var automatischGefragt = false
    @State private var stilleWiederholungen = 0
    @State private var entsperrtOK = false
    @State private var auftaktFertig = false
    @State private var gemeldet = false
    @Environment(\.scenePhase) private var phase

    private let name = Array("Belegmappe")

    var body: some View {
        ZStack {
            Aurora()
            VStack(spacing: 28) {
                Spacer()
                Markenzeichen(groesse: 150, gefaechert: stufe >= 1, strahl: strahl, haekchen: stufe >= 3)
                    .scaleEffect(stufe >= 1 ? 1 : 0.55)
                    .opacity(stufe >= 1 ? 1 : 0)
                    .rotation3DEffect(.degrees(stufe >= 1 ? 0 : -35), axis: (x: 1, y: 0.2, z: 0))
                VStack(spacing: 10) {
                    HStack(spacing: 0) {
                        ForEach(Array(name.enumerated()), id: \.offset) { i, zeichen in
                            Text(String(zeichen))
                                .opacity(i < buchstaben ? 1 : 0)
                                .offset(y: i < buchstaben ? 0 : 14)
                                .blur(radius: i < buchstaben ? 0 : 6)
                        }
                    }
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    Text("Arztrechnungen · erfasst · erstattet")
                        .font(.headline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .opacity(stufe >= 4 ? 1 : 0)
                        .offset(y: stufe >= 4 ? 0 : 8)
                }
                Spacer()
                if sperreAn {
                    entsperrKnopf
                        .opacity(stufe >= 4 ? 1 : 0)
                }
                Spacer().frame(height: 40)
            }
            .padding()
        }
        .preferredColorScheme(.dark)
        .task { await ablauf() }
        .onChange(of: phase) { _, neu in
            switch neu {
            case .active:
                Task { await automatisch() }
            case .background:
                // Neue Runde: beim nächsten Öffnen wieder von selbst fragen.
                automatischGefragt = false
                stilleWiederholungen = 0
                fehlgeschlagen = false
            default:
                break
            }
        }
    }

    private var entsperrKnopf: some View {
        let verfahren = Sperre.verfahren
        return VStack(spacing: 12) {
            if fehlgeschlagen {
                Text("Nicht entsperrt.")
                    .font(.subheadline).foregroundStyle(.white.opacity(0.75))
            }
            Button {
                Task { await entsperren(stillWiederholen: false) }
            } label: {
                Label("Mit \(verfahren.name) entsperren", systemImage: verfahren.symbol)
                    .font(.headline)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glass)
            .disabled(pruefe)
        }
    }

    private func ablauf() async {
        // Face ID sofort anstoßen — parallel zum Auftakt, nicht erst danach.
        if sperreAn { Task { await automatisch() } }
        if !vollerAuftakt {
            stufe = 4
            buchstaben = name.count
            auftaktZuEnde()
            return
        }
        withAnimation(.spring(duration: 0.8, bounce: 0.35)) { stufe = 1 }
        try? await Task.sleep(for: .milliseconds(450))
        strahl = 0
        withAnimation(.easeInOut(duration: 0.9)) { strahl = 1 }
        // Den Namen schon während des Strahls schreiben
        for i in 1...name.count {
            withAnimation(.spring(duration: 0.35)) { buchstaben = i }
            try? await Task.sleep(for: .milliseconds(55))
        }
        try? await Task.sleep(for: .milliseconds(250))
        strahl = -1
        withAnimation(.spring(duration: 0.5, bounce: 0.6)) { stufe = 3 }
        try? await Task.sleep(for: .milliseconds(250))
        withAnimation(.easeOut(duration: 0.5)) { stufe = 4 }
        if !sperreAn { try? await Task.sleep(for: .milliseconds(700)) }
        auftaktZuEnde()
    }

    /// Der Auftakt ist durch: ohne Sperre geht es weiter, mit Sperre erst,
    /// wenn auch Face ID durch ist.
    private func auftaktZuEnde() {
        auftaktFertig = true
        if !sperreAn || entsperrtOK { melden() }
    }

    private func melden() {
        guard !gemeldet else { return }
        gemeldet = true
        fertig()
    }

    /// Von selbst fragen — nur, wenn die App wirklich vorn ist, und nur
    /// einmal je Vordergrund-Runde.
    private func automatisch() async {
        guard sperreAn, phase == .active, !automatischGefragt, !pruefe, !entsperrtOK else { return }
        automatischGefragt = true
        await entsperren(stillWiederholen: true)
    }

    private func entsperren(stillWiederholen: Bool) async {
        guard !pruefe, !entsperrtOK else { return }
        pruefe = true
        let ergebnis = await Sperre.entsperren()
        pruefe = false
        switch ergebnis {
        case .ok:
            entsperrtOK = true
            withAnimation { fehlgeschlagen = false }
            if auftaktFertig { melden() }
        case .abgebrochen:
            withAnimation { fehlgeschlagen = true }
        case .nichtJetzt:
            // App war nicht vorn: beim nächsten Aktivwerden erneut. Ist sie
            // schon wieder vorn, gleich noch einmal — höchstens zweimal, damit
            // nichts im Kreis läuft.
            automatischGefragt = false
            if phase == .active && stilleWiederholungen < 2 {
                stilleWiederholungen += 1
                try? await Task.sleep(for: .milliseconds(350))
                await automatisch()
            } else if !stillWiederholen && phase == .active {
                withAnimation { fehlgeschlagen = true }
            }
        }
    }
}

/// Deckt den Inhalt ab, solange die App nicht im Vordergrund ist — damit
/// im App-Umschalter keine Rechnung zu lesen ist.
struct Sichtschutz: View {
    var body: some View {
        ZStack {
            Aurora()
            Markenzeichen(groesse: 110, gefaechert: true, strahl: -1, haekchen: true)
        }
        .preferredColorScheme(.dark)
    }
}
