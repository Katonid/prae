import SwiftUI

struct Titelbild: View {
    var body: some View {
        VStack(spacing: 22) {
            Image("Objektiv").resizable().scaledToFit().frame(width: 150)
                .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                .shadow(color: .violett.opacity(0.6), radius: 30, y: 12)
                .accessibilityHidden(true)
            Text("Weißt du noch?").font(.system(.largeTitle, design: .rounded, weight: .heavy))
        }
    }
}

struct StartView: View {
    let laeuft: Bool
    let verteilen: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Titelbild()
                if laeuft {
                    ProgressView("Einladung wird angenommen …")
                } else {
                    Text("Jeden Tag die Fotos und Videos, die am selben Tag vor ein paar Jahren entstanden sind.")
                    Text("Du hast eine Einladung bekommen? Tippe einfach auf den Link in der Nachricht, dann geht es hier los.")
                        .foregroundStyle(Color.leise)
                    Button("Ich möchte Fotos verteilen", action: verteilen)
                        .buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large).tint(.glasblau)
                        .padding(.top, 10)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: 480).padding(28).frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .background(Licht(bild: nil))
    }
}
