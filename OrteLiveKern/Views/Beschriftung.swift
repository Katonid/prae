import SwiftUI

/// Unten in der großen Ansicht: Kamera, Stand und auf Wunsch die Uhrzeit.
struct Beschriftung: View {
    let quelle: Quelle
    let show: Bool
    @AppStorage(Vorgabe.uhr) private var uhr = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 20) {
            VStack(alignment: .leading, spacing: 2) {
                Text(quelle.kamera.ort).font(.title.weight(.semibold))
                Text(quelle.kamera.blick).font(.title3)
                Stand(quelle: quelle).font(.callout).opacity(0.85).padding(.top, 2)
            }
            .id(quelle.id)
            .transition(.opacity)
            Spacer(minLength: 0)
            if show, uhr {
                TimelineView(.everyMinute) { t in
                    Text(t.date, format: .dateTime.hour().minute())
                        .font(.system(size: 44 * Mass.faktor, weight: .medium)).monospacedDigit()
                }
            }
        }
        .animation(.easeInOut(duration: 0.8), value: quelle.id)
        .shadow(color: .black.opacity(0.7), radius: 6)
        .padding(.horizontal, 28)
        .padding(.top, 80)
        .padding(.bottom, 24)
        .background {
            LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}

/// „Live“ nur, wenn wirklich ein Video läuft; Fotos nennen ihre Aufnahmezeit.
struct Stand: View {
    let quelle: Quelle

    var body: some View {
        HStack(spacing: 6) {
            if quelle.live, quelle.zustand == .da {
                Circle().fill(Color(hex: "#ff5a4f")).frame(width: 8, height: 8)
                Text("Live")
            } else if let t = quelle.bild?.aufnahme {
                Text(Calendar.current.isDateInToday(t)
                     ? "Foto von \(t.formatted(date: .omitted, time: .shortened)) Uhr"
                     : "Foto vom \(t.formatted(date: .numeric, time: .shortened)) Uhr")
            } else if quelle.bild != nil, let neu = quelle.kamera.neu {
                Text(quelle.klein ? "Foto" : "Foto, \(neu)")
            }
        }
    }
}
