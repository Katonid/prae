import SwiftUI

/// Hält den Inhalt aus Bildschirmfotos und -aufnahmen heraus.
///
/// Verbieten kann eine App Bildschirmfotos unter iOS nicht (`contentCaptureProtected` gibt es
/// nur für visionOS). Zwei Wege zusammen:
/// - Der Inhalt liegt in der Zeichenfläche eines Passwortfelds. Die lässt das System bei
///   Aufnahmen weg; zu sehen ist dann nur der Hinweis dahinter. Kein zugesicherter Weg: Ändert
///   Apple den Aufbau des Felds, wird der Inhalt ungeschützt, aber weiter richtig angezeigt.
/// - Läuft eine Aufnahme oder Bildschirmübertragung (`isSceneCaptured`), kommt der Inhalt ganz
///   weg, damit auch kein Ton mitläuft.
struct Aufnahmeschutz<Inhalt: View>: View {
    @ViewBuilder let inhalt: () -> Inhalt
    @Environment(\.isSceneCaptured) private var wirdAufgenommen

    var body: some View {
        if wirdAufgenommen {
            VStack(spacing: 14) {
                Image(systemName: "eye.slash").font(.largeTitle)
                Text("Solange der Bildschirm aufgenommen oder übertragen wird, sind die Fotos ausgeblendet.")
                    .font(.system(.title3, design: .rounded)).multilineTextAlignment(.center)
            }
            .foregroundStyle(Color.leise).padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.grund.ignoresSafeArea())
        } else {
            // Die Umgebung reicht nicht in die eigene Ansichtssteuerung hinein: Farben hier noch einmal.
            Schutzflaeche(inhalt: inhalt().tint(.glasblau).environment(\.colorScheme, .dark)).ignoresSafeArea()
        }
    }
}

private struct Schutzflaeche<Inhalt: View>: UIViewControllerRepresentable {
    let inhalt: Inhalt
    func makeUIViewController(context: Context) -> Schutzsteuerung<Inhalt> { Schutzsteuerung(inhalt) }
    func updateUIViewController(_ s: Schutzsteuerung<Inhalt>, context: Context) { s.innen.rootView = inhalt }
}

private final class Schutzsteuerung<Inhalt: View>: UIViewController {
    let innen: UIHostingController<Inhalt>
    private let feld = UITextField()     // muss leben, solange seine Fläche benutzt wird

    init(_ inhalt: Inhalt) {
        innen = UIHostingController(rootView: inhalt)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(Color.grund)

        // Steht hinter dem Inhalt und ist nur auf Bildschirmfotos zu sehen.
        let hinweis = UILabel()
        hinweis.text = "Diese Erinnerungen lassen sich nicht abfotografieren."
        hinweis.font = .preferredFont(forTextStyle: .title3)
        hinweis.textColor = UIColor(Color.leise)
        hinweis.textAlignment = .center
        hinweis.numberOfLines = 0
        hinweis.isAccessibilityElement = false
        fuelle(view, mit: hinweis, rand: 32)

        feld.isSecureTextEntry = true
        feld.layoutIfNeeded()
        var flaeche: UIView = view
        if let geschuetzt = feld.subviews.first {
            geschuetzt.subviews.forEach { $0.removeFromSuperview() }
            geschuetzt.isUserInteractionEnabled = true
            fuelle(view, mit: geschuetzt)
            flaeche = geschuetzt
        } else {
            assertionFailure("Passwortfeld ohne Zeichenfläche: Bildschirmfotos sind nicht geschützt")
        }
        addChild(innen)
        innen.view.backgroundColor = .clear
        fuelle(flaeche, mit: innen.view)
        innen.didMove(toParent: self)
    }

    private func fuelle(_ aussen: UIView, mit v: UIView, rand: CGFloat = 0) {
        v.translatesAutoresizingMaskIntoConstraints = false
        aussen.addSubview(v)
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: aussen.topAnchor), v.bottomAnchor.constraint(equalTo: aussen.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: aussen.leadingAnchor, constant: rand),
            v.trailingAnchor.constraint(equalTo: aussen.trailingAnchor, constant: -rand),
        ])
    }

    override var childForStatusBarStyle: UIViewController? { innen }
    override var childForHomeIndicatorAutoHidden: UIViewController? { innen }
}
