import SwiftUI
import Combine

// DIE SEITENLEISTE (ab 1.0.87): kleine Bilder aller Seiten am linken Rand
// der Bühne. Ein Tipp springt zur Seite.
//
// Ansage des Nutzers 12/2026: „Irgendeine Vorschau in klein, bei der die
// Seiten am linken Rand ohne zu ruckeln scrollbar sind … Man muss schnell
// im Dokument navigieren können, ohne dass man immer komplett alle Seiten
// verwischen muss." Anlass: Ein Buch mit nur EINEM Kapitel hat in der
// Kapitelliste keine Sprungmarke.
//
// DREI DINGE HALTEN SIE RUCKELFREI:
// 1. Gerollt werden nur fertige Bilder (`Seitenminiaturen`, gezeichnet
//    abseits des Hauptfadens, gemerkt nach Schlüssel). Keine
//    Seitenansicht in klein — die kostete so viel wie eine große.
// 2. Die Leiste rechnet die Seitenliste NICHT bei jeder Änderung am Buch
//    neu, sondern 0,4 s nach der letzten (`stand`, über `werk.$reise`
//    entprellt). Während einer Geste auf der Bühne tut sie also nichts.
// 3. Beim Rollen der Leiste wird nichts ins Werk geschrieben (Lehre
//    1.0.16/1.0.59: kein `@Published` beim Rollen). Erst der Tipp setzt
//    `sprungZuSeite` — derselbe Weg wie „Foto zeigen" und die Druckprüfung,
//    also `scrollTo` der Bühne und nie ein Versatz von außen (Lehre 1.0.65).
struct SeitenleisteView: View {
    @ObservedObject var werk: Reisewerk
    @StateObject private var wache: Leistenwache

    init(werk: Reisewerk) {
        self.werk = werk
        _wache = StateObject(wrappedValue: Leistenwache(werk))
    }

    struct Eintrag: Identifiable {
        let id: UUID
        let seite: Buchseite
        let name: String
        let hoehe: CGFloat
        let schluessel: Int
        /// Steht über der ersten Seite eines Kapitels (Name des Kapitels).
        let kapitelkopf: String?
    }

    @State private var stand: [Eintrag] = []
    @State private var reise: Reise?

    var body: some View {
        ScrollViewReader { leser in
            ScrollView(.vertical) {
                LazyVStack(spacing: 10) {
                    ForEach(stand) { eintrag in
                        if let kopf = eintrag.kapitelkopf {
                            Text(kopf)
                                .font(.caption.weight(.semibold))
                                .lineLimit(2)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 6)
                        }
                        if let reise {
                            Button {
                                springen(eintrag)
                            } label: {
                                Seitenminiatur(eintrag: eintrag, reise: reise,
                                               gewaehlt: werk.gewaehlteSeite == eintrag.id)
                            }
                            .buttonStyle(.plain)
                            .id(eintrag.id)
                            .accessibilityLabel(eintrag.name)
                        }
                    }
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 8)
            }
            .background(Color(uiColor: .secondarySystemBackground))
            .onAppear {
                auffrischen()
                if let da = werk.gewaehlteSeite {
                    DispatchQueue.main.async { leser.scrollTo(da, anchor: .center) }
                }
            }
            .onChange(of: wache.zaehler) { _, _ in auffrischen() }
            // Die Leiste folgt der Bühne — aber nur so weit wie nötig
            // (`anchor: nil` rollt nicht, wenn die Seite schon zu sehen ist).
            // `gewaehlteSeite` ändert sich, wenn auf der Bühne eine andere
            // Seite in die Mitte kommt, nicht beim Rollen der Leiste.
            .onChange(of: werk.gewaehlteSeite) { _, neu in
                guard let neu else { return }
                withAnimation(.easeOut(duration: 0.2)) { leser.scrollTo(neu, anchor: nil) }
            }
        }
        .frame(width: Seitenminiaturen.breite + 16)
    }

    private func springen(_ eintrag: Eintrag) {
        if !eintrag.seite.ausgleich { werk.gewaehlteSeite = eintrag.id }
        werk.sprungquelle = "Seitenleiste"
        werk.sprungZuSeite = eintrag.id
    }

    // Die Seitenliste und die Schlüssel, EINMAL je Änderung (entprellt).
    // Der Schlüssel nimmt alles, woraus die Seite gezeichnet wird: ihre
    // Blöcke, Nummer und Lage, die Gestaltung und Typografie des Buches,
    // den Umschlag und den Kapitelnamen. Ändert sich nur eine Seite,
    // ändert sich nur ihr Schlüssel — nur sie wird neu gezeichnet.
    private func auffrischen() {
        let aktuell = werk.reise
        let seiten = werk.sichtbareSeiten
        var buch = Hasher()
        buch.combine(aktuell.gestaltung)
        buch.combine(aktuell.typografie)
        buch.combine(aktuell.umschlag)
        let buchwert = buch.finalize()

        var neu: [Eintrag] = []
        neu.reserveCapacity(seiten.count)
        var letztesKapitel: UUID?
        var erste = true
        for buchseite in seiten {
            let masse = aktuell.flaeche(buchseite).groesse
            let hoehe = masse.width > 1
                ? (Seitenminiaturen.breite * masse.height / masse.width).rounded()
                : Seitenminiaturen.breite * 1.41
            var h = Hasher()
            h.combine(buchwert)
            h.combine(buchseite.seite)
            h.combine(buchseite.nummer)
            h.combine(buchseite.rang)
            h.combine(buchseite.bogen)
            h.combine(buchseite.tag?.ueberschrift)
            h.combine(buchseite.tag?.unterueberschrift)
            h.combine(buchseite.grund(aktuell.gestaltung.hintergrund))
            h.combine(Double(masse.width))
            h.combine(Double(masse.height))

            var kopf: String?
            let kapitel = buchseite.tag?.id
            if let tag = buchseite.tag, kapitel != letztesKapitel || erste {
                let name = tag.ueberschrift.trimmingCharacters(in: .whitespacesAndNewlines)
                kopf = name.isEmpty ? "Kapitel" : name
            }
            letztesKapitel = kapitel
            erste = false

            neu.append(Eintrag(id: buchseite.id, seite: buchseite, name: buchseite.kurzname,
                               hoehe: hoehe, schluessel: h.finalize(), kapitelkopf: kopf))
        }
        reise = aktuell
        stand = neu
    }
}

// Zählt hoch, 0,4 s nachdem sich das Buch zuletzt geändert hat. Ein
// eigenes Objekt mit EINER Verbindung, die so lange lebt wie die Leiste —
// ein `onReceive` mit einer im Körper gebauten Kette würde bei jedem
// Zeichnen neu verbunden, und die Entprellung finge immer wieder von vorn an.
@MainActor
final class Leistenwache: ObservableObject {
    @Published private(set) var zaehler = 0
    private var verbindung: AnyCancellable?

    init(_ werk: Reisewerk) {
        verbindung = werk.$reise
            .map { _ in () }
            .debounce(for: .seconds(0.4), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.zaehler += 1 }
    }
}

private struct Seitenminiatur: View {
    let eintrag: SeitenleisteView.Eintrag
    let reise: Reise
    let gewaehlt: Bool
    @State private var bild: UIImage?

    init(eintrag: SeitenleisteView.Eintrag, reise: Reise, gewaehlt: Bool) {
        self.eintrag = eintrag
        self.reise = reise
        self.gewaehlt = gewaehlt
        // Liegt das Bild schon im Vorrat, steht es beim ersten Zeichnen da —
        // sonst blitzte beim Zurückrollen jede Zeile einmal weiß auf.
        _bild = State(initialValue: Seitenminiaturen.shared.ausVorrat(eintrag.schluessel))
    }

    var body: some View {
        VStack(spacing: 3) {
            Group {
                if let bild {
                    Image(uiImage: bild)
                        .resizable()
                        .interpolation(.medium)
                } else {
                    Color.white
                }
            }
            .frame(width: Seitenminiaturen.breite, height: eintrag.hoehe)
            .overlay(
                Rectangle()
                    .strokeBorder(gewaehlt ? Color.accentColor : Color.black.opacity(0.18),
                                  lineWidth: gewaehlt ? 3 : 0.5)
            )
            .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
            Text(eintrag.name)
                .font(.caption2)
                .foregroundStyle(gewaehlt ? Color.accentColor : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .contentShape(Rectangle())
        // Ein neuer Schlüssel zeichnet neu; das alte Bild bleibt stehen,
        // bis das neue da ist (kein Aufblitzen nach jeder Änderung).
        .task(id: eintrag.schluessel) {
            if let da = Seitenminiaturen.shared.ausVorrat(eintrag.schluessel) {
                bild = da
                return
            }
            if let neu = await Seitenminiaturen.shared.bild(eintrag.seite, reise: reise,
                                                           schluessel: eintrag.schluessel)
            {
                bild = neu
            }
        }
    }
}
