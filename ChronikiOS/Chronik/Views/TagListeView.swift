import SwiftUI

struct TagListeView: View {
    @ObservedObject var werk: Reisewerk
    @Binding var blatt: ReiseView.Blatt?
    @State private var neuerTag = false
    @State private var neuesDatum = Date()

    var body: some View {
        List(selection: auswahl) {
            Section("Buch") {
                if werk.reise.titelseite {
                    Label(werk.reise.titel, systemImage: "book.closed")
                        .tag(ReiseView.titelseitenKennung)
                }
                if !werk.reise.heimatlose.isEmpty {
                    Button {
                        blatt = .ablage
                    } label: {
                        Label("\(werk.reise.heimatlose.count) Fotos ohne Kapitel",
                              systemImage: "tray.full")
                            .foregroundStyle(.orange)
                    }
                }
            }
            Section("Kapitel") {
                ForEach(werk.reise.tage) { tag in
                    TagZeile(tag: tag, reise: werk.reise)
                        .tag(tag.id)
                        .swipeActions {
                            Button("Löschen", role: .destructive) { werk.tagLoeschen(tag.id) }
                        }
                }
            }
        }
        .navigationTitle(werk.reise.anzeigename)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    neuesDatum = werk.reise.tage.last(where: { !$0.sonderteil })?.datum.naechster().mittag ?? Date()
                    neuerTag = true
                } label: {
                    Label("Kapitel anlegen", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $neuerTag) {
            NavigationStack {
                Form {
                    DatePicker("Ein Datum im Kapitel", selection: $neuesDatum, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                }
                .navigationTitle("Kapitel anlegen")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") { neuerTag = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Anlegen") {
                            werk.tagHinzufuegen(Tagesdatum(neuesDatum))
                            neuerTag = false
                        }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var auswahl: Binding<UUID?> {
        // Ein Tipp in der Liste ist eine AUSDRÜCKLICHE Wahl — nur sie rollt
        // die Bühne (ab 1.0.61, `Reisewerk.kapitelsprung`).
        //
        // ECHO IST KEIN TIPP (ab 1.0.86, gemeldet 12/2026 vom Mac: „springt
        // ständig zurück zur Titelseite … Ich bin jetzt auf der 3., 4. oder
        // 5. Seite und verändere etwas"). Auf dem Mac steht diese Liste
        // dauernd neben der Bühne, und die Bühne setzt `gewaehlterTag`
        // beim Blättern selbst (auch auf die Titelseite, die hier eine
        // eigene Zeile hat). Meldet die Liste diese Wahl zurück — gleich
        // oder verspätet, nachdem die Bühne schon weiter ist —, rollte das
        // als „Kapitelwahl" an den Anfang: bei der Titelseite an die
        // Titelseite. Ursache aus dem Quelltext geschlossen, nicht gemessen.
        // Deshalb rollt nur eine Wahl, die vom bisherigen Stand abweicht und
        // nicht kurz nach einer Wahl der Bühne kommt.
        Binding(get: { werk.gewaehlterTag }, set: { neu in
            guard neu != werk.gewaehlterTag else { return }
            werk.gewaehlterTag = neu
            guard Date().timeIntervalSince(werk.buehnenwahlZeit) > 1.0 else { return }
            werk.sprungquelle = "Tipp in der Kapitelliste"
            werk.kapitelsprung = neu
        })
    }
}

private struct TagZeile: View {
    let tag: Reisetag
    let reise: Reise

    var body: some View {
        HStack(spacing: 11) {
            // EIN BILD ZUM TAG (ab 1.0.20). So machen es die Apps, die
            // dieselbe Liste zeigen — Fotos, Apple Books, jede Reise-App:
            // Ein Datum sagt nichts darüber, welcher Tag das war, ein Bild
            // sofort. Genommen wird das erste Foto des Tages; gibt es
            // keines, bleibt der Platz leer stehen, damit die Zeilen nicht
            // unterschiedlich weit eingerückt sind.
            tagesbild
            inhalt
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var tagesbild: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(.quaternary)
            if let erstes = tag.fotos.first, let foto = reise.foto(erstes) {
                Ladebild(datei: foto.datei, reise: reise.id, kante: 120) { bild in
                    Image(uiImage: bild)
                        .resizable()
                        .scaledToFill()
                }
            } else {
                Image(systemName: "calendar")
                    .font(.system(size: 15))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: 7))
    }

    private var inhalt: some View {
        VStack(alignment: .leading, spacing: 2) {
            // KAPITELWEISE: Ein Eintrag ist ein Kapitel — seine Überschrift
            // („2009") steht oben, der Zeitraum darunter.
            // Ein gesperrtes Kapitel trägt ein Schloss (ab 1.0.28).
            HStack(spacing: 4) {
                Text(tag.ueberschrift.isEmpty ? tag.datum.mittel : tag.ueberschrift)
                    .font(.subheadline.weight(.semibold))
                if tag.gesperrt {
                    Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary)
                }
            }
            Text(tag.datumstext ?? reise.kapitel(tag.datum).zeitraum)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(spacing: 8) {
                marke("photo", "\(tag.fotos.count)")
                marke("text.alignleft", "\(reise.kapiteleintraege(tag.datum).count)")
                marke("doc", "\(tag.seiten.count)")
                if tag.seiten.contains(where: \.vonHand) {
                    // Wer von Hand gearbeitet hat, muss das sehen — sonst
                    // ordnet er ahnungslos neu an und verliert es.
                    Image(systemName: "hand.draw")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.accentColor)
                }
                if tag.text.isEmpty {
                    Image(systemName: "text.badge.xmark")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func marke(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol).font(.system(size: 9))
            Text(text).font(.system(size: 10))
        }
        .foregroundStyle(.tertiary)
    }
}
