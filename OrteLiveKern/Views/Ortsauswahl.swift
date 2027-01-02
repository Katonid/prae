import SwiftUI

#if os(iOS)
/// Die Ebene über der Kameraübersicht: alle Orte auf einen Blick. Kommt mit einem
/// Wisch vom linken Rand, egal wie weit die Übersicht gerade gescrollt ist.
struct Ortsauswahl: View {
    let schliesse: () -> Void
    /// Nach dem Wisch darf die Kachel unter dem Finger nicht mehr auslösen.
    @State private var geht = false

    var body: some View {
        ScrollViewReader { leser in
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    ForEach(Ort.gruppen) { g in
                        VStack(alignment: .leading, spacing: 14) {
                            Text(g.name).font(Mass.gruppe).accessibilityAddTraits(.isHeader)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 155, maximum: 300), spacing: 14)], spacing: 14) {
                                ForEach(g.orte) { o in kachel(o).id(o.id) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .top, spacing: 0) { kopf }
            .onAppear { leser.scrollTo(Ort.hier.id, anchor: .center) }
        }
        .background {
            LinearGradient(colors: [Color(hex: "#232452"), Color(hex: "#0e0e26")], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .foregroundStyle(.white)
        // Zurück nach links schiebt die Auswahl wieder weg.
        .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { w in
            if !geht, w.translation.width < -60, -w.translation.width > abs(w.translation.height) {
                geht = true
                schliesse()
            }
        })
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, schliesse)
    }

    /// Bleibt stehen, damit der Knopf zum Schließen immer zu sehen ist.
    private var kopf: some View {
        HStack {
            Text("Orte").font(Mass.ortsname.bold()).accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: schliesse) {
                Image(systemName: "xmark").font(.headline).frame(width: 46, height: 46)
                    .background(.ultraThinMaterial, in: Circle())
                    .contentShape(Circle())
            }
            .appKnopf()
            .accessibilityLabel("Schließen")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(maxWidth: 1100)
        .frame(maxWidth: .infinity)
        .background {
            LinearGradient(stops: [.init(color: Color(hex: "#232452"), location: 0.8), .init(color: Color(hex: "#232452").opacity(0), location: 1)], startPoint: .top, endPoint: .bottom)
                .padding(.bottom, -14)
                .ignoresSafeArea()
        }
    }

    private func kachel(_ o: Ort) -> some View {
        let hier = o.id == Ort.hier.id
        let form = RoundedRectangle(cornerRadius: 18)
        return Button {
            guard !geht else { return }
            Ortswahl.gemeinsam.waehle(o)
            schliesse()
        } label: {
            LinearGradient(colors: o.himmel + [o.grund], startPoint: .top, endPoint: .bottom)
                .overlay { Canvas { c, g in o.silhouette(&c, g) } }
                .aspectRatio(4 / 3, contentMode: .fit)
                .overlay(alignment: .topLeading) {
                    Text(o.name).font(.headline).multilineTextAlignment(.leading)
                        .shadow(color: .black.opacity(0.6), radius: 4)
                        .padding(12)
                }
                .clipShape(form)
                .overlay { form.strokeBorder(hier ? o.akzent : .white.opacity(0.14), lineWidth: hier ? 3 : 1) }
                .shadow(color: .black.opacity(0.45), radius: 12, y: 6)
                .contentShape(form)
        }
        .appKnopf()
        .accessibilityLabel(o.name)
        .accessibilityAddTraits(hier ? .isSelected : [])
    }
}
#endif
