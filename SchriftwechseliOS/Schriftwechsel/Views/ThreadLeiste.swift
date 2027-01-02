import SwiftUI

extension Thema {
    /// Auf jedem Gerät dieselbe Farbe. Ohne Orange, das gehört dem Papierkorb.
    var farbe: Color {
        let farben: [Color] = [.blue, .green, .purple, .pink, .brown, .indigo, .mint]
        return farben[id.utf8.reduce(0) { ($0 * 31 + Int($1)) % 9973 } % farben.count]
    }
}

/// Die Threads dieses Verlaufs zum Umschalten, darunter die Befehle zum
/// gerade gezeigten.
struct ThreadLeiste: View {
    enum Befehl { case verlaufSichern, verlaufDrucken, einzelnSichern, melden, umbenennen, loeschen }
    var themen: [Thema]
    var vorhanden: Set<String>
    @Binding var gewaehlt: String?
    var gesperrt: Bool
    var befehl: (Befehl, Thema) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    knopf("Alle Mails", farbe: .secondary, an: gewaehlt == nil) { gewaehlt = nil }
                    ForEach(themen) { t in
                        knopf("\(t.name)  \(t.kennungen.intersection(vorhanden).count.formatted())", farbe: t.farbe, an: gewaehlt == t.id) { gewaehlt = gewaehlt == t.id ? nil : t.id }
                    }
                }.padding(.horizontal)
            }.scrollIndicators(.hidden)
            if let t = themen.first(where: { $0.id == gewaehlt }) {
                HStack(spacing: 14) {
                    Button("Verlauf sichern …", systemImage: "arrow.down.doc") { befehl(.verlaufSichern, t) }.help("Diesen Thread als ein fortlaufendes PDF")
                    Button("Drucken …", systemImage: "printer") { befehl(.verlaufDrucken, t) }
                    Spacer(minLength: 0)
                    Menu {
                        Button("Bei neuen Mails dazu melden …", systemImage: "bell") { befehl(.melden, t) }
                        Button("Umbenennen …", systemImage: "pencil") { befehl(.umbenennen, t) }
                        Button("Mails einzeln als PDF …", systemImage: "doc.on.doc") { befehl(.einzelnSichern, t) }.disabled(gesperrt)
                        Divider()
                        Button("Thread auflösen …", systemImage: "trash", role: .destructive) { befehl(.loeschen, t) }
                    } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.button).menuIndicator(.hidden).fixedSize().accessibilityLabel("Thread bearbeiten")
                }.font(.callout).buttonStyle(.borderless).disabled(gesperrt).padding(.horizontal)
            }
        }.padding(.vertical, 8).background(.bar)
    }

    private func knopf(_ s: String, farbe: Color, an: Bool, _ tun: @escaping () -> Void) -> some View {
        Button(action: tun) {
            HStack(spacing: 6) {
                Circle().fill(farbe).frame(width: 8, height: 8)
                Text(s).lineLimit(1).frame(maxWidth: 240).fixedSize()
            }
            .font(.callout.weight(an ? .semibold : .regular)).padding(.horizontal, 11).padding(.vertical, 5)
            .background(farbe.opacity(an ? 0.28 : 0.1), in: .capsule)
            .overlay { if an { Capsule().strokeBorder(farbe, lineWidth: 1.5) } }
            .contentShape(.capsule)
        }.buttonStyle(.plain).accessibilityAddTraits(an ? .isSelected : [])
    }
}
