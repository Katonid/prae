import SwiftUI
import UniformTypeIdentifiers

struct HauptView: View {
    @Environment(Modell.self) private var modell
    @Environment(\.verticalSizeClass) private var hoehe
    @Environment(\.scenePhase) private var phase
    @AppStorage("ansicht") private var ansicht = Kartenansicht.karte
    @State private var waehltDatei = false
    @State private var zeigtListe = false
    @State private var einpassen = 0

    /// Auch die Kennung, unter der eine andere App `.gpx` angemeldet hat;
    /// manche Programme liefern GPX schlicht als XML.
    private static let typen = UTType.types(tag: "gpx", tagClass: .filenameExtension, conformingTo: nil)
        + [UTType(importedAs: "com.topografix.gpx"), .xml]

    var body: some View {
        @Bindable var modell = modell
        NavigationStack {
            inhalt
                .navigationTitle(titel)
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Dateien", systemImage: "folder") { zeigtListe = true }
                    }
                    if modell.verlauf != nil {
                        ToolbarItem(placement: .topBarTrailing) { kartenmenue }
                    }
                }
        }
        .fileImporter(isPresented: $waehltDatei, allowedContentTypes: Self.typen,
                      allowsMultipleSelection: true) { ergebnis in
            switch ergebnis {
            case .success(let adressen): modell.einlesen(adressen)
            case .failure(let fehler): modell.meldung = fehler.localizedDescription
            }
        }
        .sheet(isPresented: $zeigtListe) {
            DateilisteView { waehltDatei = true }
        }
        .alert("Hinweis", isPresented: Binding(get: { modell.meldung != nil },
                                               set: { if !$0 { modell.meldung = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(modell.meldung ?? "")
        }
        .onOpenURL { adresse in
            zeigtListe = false
            modell.einlesen([adresse])
        }
        // Auch bei der Rückkehr: iCloud kann inzwischen eingeschaltet sein.
        .task(id: phase) {
            if phase == .active { await modell.starten() }
        }
    }

    private var titel: String {
        modell.dateiname.map { ($0 as NSString).deletingPathExtension } ?? "Wegzeit"
    }

    @ViewBuilder private var inhalt: some View {
        if modell.verlauf != nil {
            // Quer am iPhone ist die Höhe knapp: dann der Regler daneben.
            // `AnyLayout` behält beim Drehen dieselbe Karte.
            let quer = hoehe == .compact
            let anordnung = quer ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            anordnung {
                KarteView(modell: modell, ansicht: ansicht, einpassen: einpassen)
                    .ignoresSafeArea(edges: quer ? [.leading, .bottom] : .horizontal)
                    .overlay(alignment: .bottomTrailing) { lizenz }
                ReglerView()
                    .frame(maxWidth: quer ? 320 : .infinity)
            }
        } else if modell.laedt {
            ProgressView("Wird gelesen …")
        } else {
            ContentUnavailableView {
                Label("Noch kein Track", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
            } description: {
                Text("Öffne eine GPX-Datei, um den Weg auf der Karte zu sehen und ihn mit dem Regler zeitlich abzufahren.")
            } actions: {
                Button("GPX-Datei öffnen …") { waehltDatei = true }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var kartenmenue: some View {
        Menu("Kartenansicht", systemImage: "square.3.layers.3d") {
            Picker("Kartenansicht", selection: $ansicht) {
                ForEach(Kartenansicht.allCases) { a in
                    Label(a.name, systemImage: a.symbol).tag(a)
                }
            }
            .pickerStyle(.inline)
            Button("Ganzen Track zeigen", systemImage: "arrow.up.left.and.arrow.down.right") {
                einpassen += 1
            }
        }
    }

    /// Die Lizenz der freien Karten verlangt die Nennung auf der Karte.
    @ViewBuilder private var lizenz: some View {
        if let quelle = ansicht.quelle {
            Text(quelle.lizenz)
                .font(.system(size: 9))
                .foregroundStyle(.black)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(.white.opacity(0.75), in: .rect(cornerRadius: 4))
                .padding(4)
                .padding(.bottom, 24)  // Apples „Rechtl. Informationen“ frei lassen
                .allowsHitTesting(false)
        }
    }
}

/// Die eingelesenen Dateien.
struct DateilisteView: View {
    let neueOeffnen: () -> Void
    @Environment(Modell.self) private var modell
    @Environment(\.dismiss) private var schliessen
    @State private var willOeffnen = false

    var body: some View {
        NavigationStack {
            List {
                Button("GPX-Datei öffnen …", systemImage: "plus") {
                    willOeffnen = true
                    schliessen()
                }
                Section {
                    ForEach(modell.ablage.eintraege) { zeile($0) }
                } header: {
                    if !modell.ablage.eintraege.isEmpty { Text("Eingelesen") }
                } footer: {
                    Text(ortstext)
                }
            }
            .navigationTitle("Dateien")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { schliessen() }
                }
            }
        }
        .onAppear { modell.ablage.neuLaden() }
        // Der Dateiwähler geht erst auf, wenn dieses Blatt ganz zu ist.
        .onDisappear { if willOeffnen { neueOeffnen() } }
    }

    private var ortstext: String {
        switch modell.ablage.ort {
        case .suche: "iCloud wird gesucht …"
        case .wolke: "Liegt in iCloud Drive im Ordner „Wegzeit“ und erscheint auf allen deinen Geräten. Auch Löschen gilt überall."
        case .geraet(let grund): "\(grund) Die Dateien liegen nur auf diesem Gerät."
        }
    }

    private func zeile(_ eintrag: Ablage.Eintrag) -> some View {
        let name = eintrag.name
        return Button {
            modell.oeffnen(name)
            schliessen()
        } label: {
            HStack {
                Text((name as NSString).deletingPathExtension)
                    .foregroundStyle(Color.primary)
                Spacer()
                if !eintrag.geladen {
                    Image(systemName: "icloud.and.arrow.down")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Wird aus iCloud geladen")
                }
                if name == modell.dateiname {
                    Image(systemName: "checkmark").accessibilityLabel("Geöffnet")
                }
            }
        }
        .swipeActions {
            Button("Löschen", systemImage: "trash", role: .destructive) { loeschen(name) }
        }
        .contextMenu {
            Button("Löschen", systemImage: "trash", role: .destructive) { loeschen(name) }
        }
    }

    private func loeschen(_ name: String) {
        Task { await modell.loeschen(name) }
    }
}
