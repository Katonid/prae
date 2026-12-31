import SwiftUI

struct EinstellungenView: View {
    @Environment(Ablage.self) private var ablage
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @AppStorage("farbig") private var farbig = false
    @AppStorage("bogen") private var bogen: Bogen = .a4
    @AppStorage("nachDruckFragen") private var nachDruckFragen = true
    @AppStorage("datumVoran") private var datumVoran = true
    @State private var bild = Einstellungen.bild
    @AppStorage("scanner") private var scanner: Scannerwahl = .messkamera

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Bildstil", selection: $bild.stil) {
                        ForEach(Bildstil.allCases) { s in
                            Label(s.titel, systemImage: s.symbol).tag(s)
                        }
                    }
                    if bild.feinVerstellt {
                        Button("Regler auf Standard zurücksetzen") {
                            bild = Bildeinstellung(stil: bild.stil)
                        }
                    }
                } header: {
                    Text("Neue Scans")
                } footer: {
                    Text("\(bild.stil.erklaerung) In der Vorschau lässt sich jede Seite einzeln verstellen; „Als Standard“ merkt sich die Einstellung hier.")
                }

                if Messkamera.verfuegbar && Dokumentscanner.verfuegbar {
                    Section {
                        Picker("Scanner", selection: $scanner) {
                            ForEach(Scannerwahl.allCases) { Text($0.titel).tag($0) }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    } header: {
                        Text("Scannen")
                    } footer: {
                        Text(scanner == .messkamera
                             ? "Misst jedes Blatt beim Scannen (\(Messkamera.mitLidar ? "mit LiDAR" : "ohne LiDAR – iPhone dabei leicht bewegen")) und behält das ganze Foto: Die Ecken lassen sich später vollständig neu setzen, auch bei abgelegten Dokumenten."
                             : "Apples Scanner misst nicht – die Größe wird aus der Schrift geschätzt. Er gibt nur das schon beschnittene Bild heraus; abgeschnittener Rand lässt sich später nicht zurückholen.")
                    }
                }

                Section("Drucken") {
                    Picker("Papier", selection: $bogen) {
                        ForEach(Bogen.allCases) { Text($0.titel).tag($0) }
                    }
                    Toggle("Farbig drucken", isOn: $farbig)
                    Toggle("Danach fragen, ob abgelegt wird", isOn: $nachDruckFragen)
                }

                Section {
                    speicherort
                    LabeledContent("Dokumente", value: "\(ablage.dokumente.count)")
                    if ablage.ausstehend > 0 {
                        LabeledContent("Noch in iCloud", value: "\(ablage.ausstehend)")
                    }
                    Toggle("Datum vor den Dateinamen", isOn: $datumVoran)
                    Button("Ordner in der Dateien-App öffnen", systemImage: "folder") {
                        if let url = URL(string: "shareddocuments://" + ablage.ordner.path) { openURL(url) }
                    }
                } header: {
                    Text("Ablage")
                } footer: {
                    Text(ablageHinweis)
                }

                if !ablage.verbindungen.isEmpty {
                    Section {
                        ForEach(ablage.verbindungen) { v in
                            let pfad = ablage.geteiltePfade[v.id]
                            LabeledContent {
                                Text(pfad.flatMap { ablage.freigabe[$0] } ?? "nicht erreichbar")
                                    .foregroundStyle(pfad == nil ? Color.orange : Color.secondary)
                            } label: {
                                Label(v.name, systemImage: "folder.badge.person.crop")
                            }
                            .swipeActions {
                                Button("Trennen", role: .destructive) { ablage.geteiltenOrdnerTrennen(v.id) }
                            }
                        }
                    } header: {
                        Text("Geteilte Ordner")
                    } footer: {
                        Text("Verbunden auf diesem Gerät. Trennen entfernt nur die Verbindung – in iCloud Drive bleibt alles. „Nicht erreichbar“ heißt: nicht mehr geteilt, umbenannt oder gelöscht; dann trennen und neu verbinden.")
                    }
                }

                Section {
                    LabeledContent("Fassung", value: fassung)
                } footer: {
                    Text("Scannen und Texterkennung laufen auf dem Gerät. Ins Netz geht nur der iCloud-Abgleich mit deinem eigenen Apple-Account – und bei geteilten Ordnern mit den Personen, die du einlädst.")
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .onChange(of: bild) { _, neu in Einstellungen.bild = neu }
        }
    }

    @ViewBuilder
    private var speicherort: some View {
        switch ablage.ort {
        case .suche:
            LabeledContent {
                ProgressView()
            } label: {
                Label("Verbinde mit iCloud …", systemImage: "icloud")
            }
        case .wolke:
            LabeledContent {
                Text("iCloud Drive")
            } label: {
                Label {
                    Text("Abgeglichen")
                } icon: {
                    Image(systemName: "checkmark.icloud.fill").foregroundStyle(Farbe.blau)
                }
            }
        case let .geraet(grund):
            VStack(alignment: .leading, spacing: 4) {
                Label {
                    Text("Nur auf diesem Gerät")
                } icon: {
                    Image(systemName: "exclamationmark.icloud").foregroundStyle(.orange)
                }
                Text(grund)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var ablageHinweis: String {
        switch ablage.ort {
        case .wolke:
            return "Die PDFs liegen in iCloud Drive im Ordner „Kopie & Ablage“ und erscheinen auf all deinen Geräten – auch in der Dateien-App und am Mac im Finder. Die Einstellungen dieser Seite und dein Textentwurf werden ebenfalls abgeglichen."
        case .suche:
            return "Die App sucht gerade nach iCloud Drive."
        case .geraet:
            return "Die PDFs liegen in der Dateien-App unter „Auf meinem iPhone › Kopie & Ablage“ (auf dem iPad „Auf meinem iPad“). Ist iCloud Drive beim nächsten Start verfügbar, zieht die App sie dorthin um."
        }
    }

    private var fassung: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }
}
