import SwiftUI

/// Belege durchwischen (Ansage des Nutzers, 1.0.14): „einen Beleg suchen,
/// dessen Datum ich ungefähr weiß — aufrufen, und falls er es nicht ist,
/// schnell weiterwischen". Seitwärts wischen = nächster/voriger Beleg in der
/// Reihenfolge der Übersicht (`Belegwerk.blaetterfolge`: Offen/Archiv,
/// Sortierung, Suche). Die Seiten EINES Belegs scrollen senkrecht wie bisher.
/// Unten: Titel, Datum, Betrag, „3 von 40" und ein Schieber zum Springen.
struct BlaettererView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen

    let folge: [UUID]
    @State private var aktuell: UUID
    /// „Zur Rechnung": öffnet die Rechnung des gerade gezeigten Belegs.
    var oeffnen: (UUID) -> Void

    @State private var teilen: URL?

    init(folge: [UUID], start: UUID, oeffnen: @escaping (UUID) -> Void) {
        self.folge = folge.contains(start) ? folge : [start]
        _aktuell = State(initialValue: start)
        self.oeffnen = oeffnen
    }

    private var index: Int { folge.firstIndex(of: aktuell) ?? 0 }

    var body: some View {
        NavigationStack {
            TabView(selection: $aktuell) {
                ForEach(folge, id: \.self) { id in
                    BelegSeite(id: id).tag(id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(Color(.secondarySystemBackground))
            .ignoresSafeArea(edges: .bottom)
            .safeAreaInset(edge: .bottom) { leiste }
            .navigationTitle(werk.rechnung(aktuell)?.titel ?? "Beleg")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } }
                ToolbarItemGroup(placement: .topBarLeading) {
                    if let teilen {
                        ShareLink(item: teilen) { Image(systemName: "square.and.arrow.up") }
                    }
                    Button { Task { await drucken() } } label: { Image(systemName: "printer") }
                        .accessibilityLabel("Drucken")
                    Button {
                        let id = aktuell
                        schliessen()
                        oeffnen(id)
                    } label: {
                        Label("Zur Rechnung", systemImage: "doc.text")
                    }
                }
            }
            .task(id: aktuell) { await teilenVorbereiten() }
        }
    }

    // MARK: Leiste

    private var leiste: some View {
        let r = werk.rechnung(aktuell)
        return VStack(spacing: 8) {
            HStack(spacing: 12) {
                Button { schritt(-1) } label: {
                    Image(systemName: "chevron.left").font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .disabled(index == 0)
                .accessibilityLabel("Voriger Beleg")
                VStack(spacing: 2) {
                    Text(r?.titel ?? "–").font(.headline).lineLimit(1)
                    Text(zeile(r)).font(.subheadline).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                Button { schritt(1) } label: {
                    Image(systemName: "chevron.right").font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44)
                }
                .disabled(index >= folge.count - 1)
                .accessibilityLabel("Nächster Beleg")
            }
            if folge.count > 2 {
                Slider(value: Binding(get: { Double(index) },
                                      set: { neu in
                                          let i = max(0, min(folge.count - 1, Int(neu.rounded())))
                                          if folge[i] != aktuell { aktuell = folge[i] }
                                      }),
                       in: 0...Double(folge.count - 1), step: 1)
                    .tint(Stil.petrol)
                    .accessibilityLabel("Zu Beleg springen")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(.bar)
    }

    private func zeile(_ r: Rechnung?) -> String {
        guard let r else { return "" }
        let teile: [String?] = [werk.person(r.personID)?.vorname,
                                r.rechnungsdatum?.text,
                                r.betragCent.map { Geld.text($0) },
                                "\(index + 1) von \(folge.count)"]
        return teile.compactMap { $0 }.joined(separator: " · ")
    }

    private func schritt(_ richtung: Int) {
        let i = index + richtung
        guard folge.indices.contains(i) else { return }
        withAnimation(.easeInOut(duration: 0.25)) { aktuell = folge[i] }
    }

    // MARK: Teilen und Drucken

    private func teilenVorbereiten() async {
        teilen = nil
        guard let r = werk.rechnung(aktuell), let url = await werk.ablage?.scanBereitstellen(r.id) else { return }
        let name = (Ablage.belegpfad(r, person: werk.person(r.personID)) as NSString).lastPathComponent
        teilen = Teilen.kopie(von: url, name: name)
    }

    private func drucken() async {
        guard let r = werk.rechnung(aktuell), let url = await werk.ablage?.scanBereitstellen(r.id),
              let daten = try? Data(contentsOf: url) else { return }
        await Druckwerk.einzeln(daten, name: r.titel)
    }
}

/// Ein Beleg im Blätterer: lädt seinen Scan (auch aus iCloud) erst, wenn er
/// gezeigt wird.
private struct BelegSeite: View {
    @Environment(Belegwerk.self) private var werk
    let id: UUID
    @State private var url: URL?
    @State private var fehlt = false

    var body: some View {
        Group {
            if let url {
                PDFAnsicht(url: url)
            } else if fehlt {
                ContentUnavailableView("Kein Scan", systemImage: "doc.questionmark",
                                       description: Text("Zu diesem Beleg liegt keine Datei vor – oder sie ist noch nicht aus iCloud geladen."))
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: id) {
            let gefunden = await werk.ablage?.scanBereitstellen(id)
            url = gefunden
            fehlt = gefunden == nil
        }
    }
}
