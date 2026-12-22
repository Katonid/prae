import QuickLook
import SwiftUI

enum Bereich: Hashable { case suche, merkliste, quellen }

struct HauptView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(Suchmodell.self) private var suche
    @State private var bereich: Bereich? = .suche
    @State private var auswahl: String?
    @State private var quelle: String?
    @State private var gemerkt: [Treffer] = []
    // Auf dem iPhone soll sofort die Suche dastehen, nicht die Seitenleiste.
    @State private var spalte = NavigationSplitViewColumn.content
    @State private var einstellungen = false

    var body: some View {
        @Bindable var zentrale = zentrale
        NavigationSplitView(preferredCompactColumn: $spalte) {
            Seitenleiste(bereich: $bereich, spalte: $spalte, einstellungen: $einstellungen)
                .navigationSplitViewColumnWidth(min: 190, ideal: 230)
        } content: {
            Group {
                switch bereich ?? .suche {
                case .suche: TrefferlisteView(auswahl: $auswahl, zuQuellen: { bereich = .quellen })
                case .merkliste: Merkliste(auswahl: $auswahl, liste: $gemerkt)
                case .quellen: QuellenView(auswahl: $quelle)
                }
            }
            .navigationSplitViewColumnWidth(min: 320, ideal: 400)
        } detail: {
            if bereich == .quellen {
                if let quelle, zentrale.quelle(quelle) != nil { NavigationStack { QuelleView(id: quelle) }.id(quelle) }
                else { ContentUnavailableView("Keine Quelle gewählt", systemImage: "folder", description: Text("Wähle links eine Quelle aus.")) }
            } else if let t = (bereich == .merkliste ? gemerkt : suche.treffer).first(where: { $0.id == auswahl }) {
                VorschauView(dokument: t.dokument, anfrage: bereich == .merkliste ? Suchanfrage() : suche.anfrage).id(t.id)
            } else {
                ContentUnavailableView("Kein Dokument gewählt", systemImage: "doc.text.magnifyingglass",
                                       description: Text("Suche nach einem Wort, das im Dokument vorkommt."))
            }
        }
        .onChange(of: bereich) { auswahl = nil }
        .quickLookPreview($zentrale.gezeigt)
        .alert("DocFinder", isPresented: Binding { zentrale.hinweis != nil } set: { if !$0 { zentrale.hinweis = nil } }) {
            Button("OK") {}
        } message: { Text(zentrale.hinweis ?? "") }
        #if os(iOS)
        .sheet(isPresented: $einstellungen) {
            NavigationStack {
                EinstellungenView()
                    .navigationTitle("Einstellungen")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { einstellungen = false } } }
            }
        }
        #endif
    }
}

private struct Seitenleiste: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(Suchmodell.self) private var suche
    @Binding var bereich: Bereich?
    @Binding var spalte: NavigationSplitViewColumn
    @Binding var einstellungen: Bool

    var body: some View {
        List(selection: $bereich) {
            Section {
                Label("Suche", systemImage: "magnifyingglass").tag(Bereich.suche)
                Label("Merkliste", systemImage: "star").badge(suche.gemerkt.count).tag(Bereich.merkliste)
                Label("Quellen", systemImage: "externaldrive").badge(zentrale.quellen.count).tag(Bereich.quellen)
            }
            if !zentrale.quellen.isEmpty {
                Section("Suchen in") {
                    ForEach(zentrale.quellen.filter(\.aktiv)) { q in
                        Button { umschalten(q.id) } label: {
                            HStack {
                                Label(q.name, systemImage: q.art.symbol)
                                Spacer()
                                if gewaehlt(q.id) { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.tint) }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(gewaehlt(q.id) ? .isSelected : [])
                    }
                }
            }
            if !suche.gespeichert.isEmpty {
                Section("Gespeicherte Suchen") {
                    ForEach(suche.gespeichert) { s in
                        Button { oeffnen(s.anfrage) } label: { Label(s.name, systemImage: "bookmark").contentShape(.rect) }
                            .buttonStyle(.plain)
                            .contextMenu { Button("Löschen", systemImage: "trash", role: .destructive) { suche.loeschen(s) } }
                            .swipeActions { Button("Löschen", role: .destructive) { suche.loeschen(s) } }
                    }
                }
            }
            if !suche.verlauf.isEmpty {
                Section("Verlauf") {
                    ForEach(suche.verlauf.prefix(8), id: \.self) { t in
                        Button {
                            var a = suche.anfrage
                            a.text = t
                            oeffnen(a)
                        } label: { Label(t, systemImage: "clock").lineLimit(1).contentShape(.rect) }
                            .buttonStyle(.plain)
                    }
                    Button("Verlauf löschen") { suche.verlaufLoeschen() }.font(.footnote)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("DocFinder")
        .onChange(of: bereich) { spalte = .content }
        .safeAreaInset(edge: .bottom) { if let id = zentrale.laufend { Laufanzeige(id: id).padding(10) } }
        #if os(iOS)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Einstellungen", systemImage: "gearshape") { einstellungen = true } } }
        #endif
    }

    private func gewaehlt(_ id: String) -> Bool { suche.anfrage.filter.quellen.isEmpty || suche.anfrage.filter.quellen.contains(id) }

    /// Alle gewählt = kein Filter; das erste Abwählen lässt die übrigen stehen.
    private func umschalten(_ id: String) {
        let alle = Set(zentrale.quellen.filter(\.aktiv).map(\.id))
        var s = suche.anfrage.filter.quellen.isEmpty ? alle : suche.anfrage.filter.quellen.intersection(alle)
        if s.contains(id) { s.remove(id) } else { s.insert(id) }
        suche.anfrage.filter.quellen = s == alle || s.isEmpty ? [] : s
    }

    private func oeffnen(_ a: Suchanfrage) {
        suche.anfrage = a
        bereich = .suche
        spalte = .content
    }
}

private struct Laufanzeige: View {
    @Environment(Zentrale.self) private var zentrale
    var id: String

    var body: some View {
        let f = zentrale.fortschritt[id]
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(zentrale.quelle(id)?.name ?? "").font(.caption.bold()).lineLimit(1)
                Spacer()
                Button("Anhalten", systemImage: "pause.fill") { zentrale.allesAnhalten() }.labelStyle(.iconOnly).buttonStyle(.borderless)
            }
            ProgressView(value: f?.anteil)
            Text(f?.phase == .lesen ? "\(f?.erledigt ?? 0) von \(f?.gesamt ?? 0) gelesen" : "\(f?.gefunden ?? 0) Dateien gefunden")
                .font(.caption2).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(10)
        .background(.regularMaterial, in: .rect(cornerRadius: 12))
    }
}

private struct Merkliste: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(Suchmodell.self) private var suche
    @Binding var auswahl: String?
    @Binding var liste: [Treffer]

    var body: some View {
        List(liste, selection: $auswahl) { t in
            Trefferzeile(treffer: t).tag(t.id)
                .swipeActions { Button("Entfernen", role: .destructive) { suche.merken(t.dokument) } }
        }
        .direktOeffnen(liste)
        .overlay {
            if liste.isEmpty {
                ContentUnavailableView("Nichts gemerkt", systemImage: "star", description: Text("Mit dem Stern in der Vorschau merkst du dir ein Dokument."))
            }
        }
        .navigationTitle("Merkliste")
        .task(id: [suche.gemerkt.count, zentrale.indexfassung]) { liste = await suche.gemerkteDokumente() }
    }
}
