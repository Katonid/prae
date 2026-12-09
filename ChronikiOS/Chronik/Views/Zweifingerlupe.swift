import SwiftUI
import UIKit

// DIE SEITENLUPE MIT DEM ZWEIFINGER-ERKENNER VON UIKIT (ab 1.0.52).
//
// Gemeldet 11/2026: „Auch das Zoomen der Seiten ist jedes Mal eine müßige
// Aufgabe, weil ich mehrfach anfassen muss, bevor etwas passiert." Bis
// 1.0.51 hing ein SwiftUI-`MagnifyGesture` als `simultaneousGesture` am
// Inhalt des `ScrollView` (seit dem Reisebuch 1.0.28). Ob er beginnt,
// entscheidet SwiftUI im Wettstreit mit dem Schiebeerkenner der Rollfläche,
// und den verliert er in den ersten Millisekunden immer wieder.
//
// Hier hängt ein `UIPinchGestureRecognizer` DIREKT an der `UIScrollView`,
// die SwiftUI unter dem `ScrollView` baut, mit der ausdrücklichen Erlaubnis,
// gleichzeitig mit ihren eigenen Erkennern zu laufen. Ein UIKit-Pinch
// beginnt, sobald zwei Finger liegen und sich der Abstand ändert — kein
// Wettstreit. Während er läuft, ruht das Schieben der Rollfläche, damit
// der Punkt unter den Fingern stehen bleibt (`Zoomanker`).
//
// Die Ansicht selbst ist unsichtbar und nimmt keinen Finger an. Sie sucht
// beim Einhängen ihre Rollfläche in der Kette der Oberansichten. Findet sie
// keine (ein künftiges iOS baut den `ScrollView` anders), meldet sie das
// über `angebracht(false)` — dann bleibt die SwiftUI-Geste die Lupe.
struct Zweifingerlupe: UIViewRepresentable {
    enum Phase { case beginnt, laeuft, endet }

    // WIRD GERADE GEZOOMT? (ab 1.0.53) Seit zwei Finger immer die Seite
    // zoomen, kann der erste Finger zugleich auf einem gewählten Block
    // liegen und ihn ziehen. `SeitenflaecheView.ziehen` fragt diese Zahl:
    // Hat seit dem Aufsetzen ein Zoom begonnen, wird die Ziehbewegung
    // verworfen statt geschrieben.
    static var zoomzaehler = 0
    static var zoomLaeuft = false
    static var spruenge = 0
    // Bis wann ein Rollen GEWOLLT ist (ab 1.0.65): gesetzt direkt vor einem
    // `scrollTo` der Bühne.
    static var erwartetBis = Date.distantPast
    static var nachgestellt = 0

    /// Ob gezoomt werden darf (über einem gewählten Foto gehören zwei Finger
    /// dem Bildausschnitt).
    var erlaubt: Bool
    /// Phase, Faktor seit dem Aufsetzen, Aufsetzpunkt in den Koordinaten
    /// DIESER Ansicht (= des Bühneninhalts, ungezoomt).
    var bewegung: (Phase, Double, CGPoint) -> Void
    var angebracht: (Bool) -> Void
    /// Über diesen Griff rollt `ReiseView` nach dem Zoomen DIREKT
    /// (ab 1.0.53) — siehe `Lupengriff`.
    var griff: Lupengriff

    func makeCoordinator() -> Lenker { Lenker() }

    func makeUIView(context: Context) -> Traeger {
        let ansicht = Traeger()
        ansicht.isUserInteractionEnabled = false
        ansicht.backgroundColor = .clear
        ansicht.lenker = context.coordinator
        context.coordinator.traeger = ansicht
        return ansicht
    }

    func updateUIView(_ ansicht: Traeger, context: Context) {
        context.coordinator.erlaubt = erlaubt
        context.coordinator.bewegung = bewegung
        context.coordinator.angebracht = angebracht
        griff.lenker = context.coordinator
    }

    static func dismantleUIView(_ ansicht: Traeger, coordinator: Lenker) {
        coordinator.abnehmen()
    }

    final class Traeger: UIView {
        weak var lenker: Lenker?
        // Hier und nicht später: `layoutSubviews` läuft im SELBEN
        // Durchgang, in dem SwiftUI den Inhalt auf den neuen Maßstab
        // bringt, also bevor das Bild auf den Schirm kommt. Wird die
        // Rollfläche erst danach gestellt, steht für einen Augenblick die
        // falsche Seite da.
        override func layoutSubviews() {
            super.layoutSubviews()
            lenker?.ausstehendAnwenden(nurBeiNeuerGroesse: true)
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { lenker?.anbringen() } else { lenker?.abnehmen() }
        }
    }

    final class Lenker: NSObject, UIGestureRecognizerDelegate {
        weak var traeger: UIView?
        var erlaubt = true
        var bewegung: (Phase, Double, CGPoint) -> Void = { _, _, _ in }
        var angebracht: (Bool) -> Void = { _ in }
        private var erkenner: UIPinchGestureRecognizer?
        private weak var rolle: UIScrollView?
        private var start: CGPoint = .zero
        // Wohin nach dem Zoom gerollt werden soll: der Ursprung des Inhalts
        // im Sichtfeld (`Zoomanker.sollversatz`). Gilt eine kurze Weile,
        // weil der `LazyVStack` seine Höhe nach dem ersten Durchgang noch
        // einmal nachrechnen kann.
        private var ausstehend: CGPoint?
        private var groesseBeimWunsch: CGSize = .zero
        private var wunschnummer = 0

        func rollen(soll: CGPoint) {
            guard rolle != nil, let traeger else { return }
            wunschnummer += 1
            let nummer = wunschnummer
            ausstehend = soll
            groesseBeimWunsch = traeger.bounds.size
            for verzug in [0.0, 0.05, 0.15, 0.3] {
                DispatchQueue.main.asyncAfter(deadline: .now() + verzug) { [weak self] in
                    guard let self, self.wunschnummer == nummer else { return }
                    self.ausstehendAnwenden(nurBeiNeuerGroesse: false)
                    if verzug >= 0.3 { self.ausstehend = nil }
                }
            }
        }

        // ANTEILIG NACH DEM ZOOM (ab 1.0.62). Beim Aufsetzen gemerkt: wo der
        // Punkt unter den Fingern im Inhalt lag (Anteil der Breite/Höhe) und
        // wo auf dem Bildschirm. Nach dem Zoom kommt derselbe Anteil der
        // NEUEN Inhaltsgröße wieder an dieselbe Bildschirmstelle.
        private var zoomAnteil: CGPoint?
        private var zoomFinger: CGPoint = .zero
        private var anteilAusstehend = false
        private var groesseVorZoom: CGSize = .zero
        private var eigenesRollenBis = Date.distantPast

        func nachZoomRollen() -> Bool {
            guard rolle != nil, let traeger, zoomAnteil != nil else { return false }
            wunschnummer += 1
            let nummer = wunschnummer
            ausstehend = nil
            anteilAusstehend = true
            groesseVorZoom = traeger.bounds.size
            eigenesRollenBis = Date().addingTimeInterval(1.2)
            for verzug in [0.0, 0.05, 0.15, 0.35, 0.6, 1.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + verzug) { [weak self] in
                    guard let self, self.wunschnummer == nummer else { return }
                    self.anteilAnwenden(nurBeiNeuerGroesse: verzug < 0.3)
                    if verzug >= 1.0 { self.anteilAusstehend = false }
                }
            }
            return true
        }

        private func anteilAnwenden(nurBeiNeuerGroesse: Bool) {
            guard anteilAusstehend, let anteil = zoomAnteil, let rolle, let traeger else { return }
            let groesse = traeger.bounds.size
            if nurBeiNeuerGroesse, groesse == groesseVorZoom { return }
            if rolle.isDragging || rolle.isDecelerating { anteilAusstehend = false; return }
            let lage = traeger.convert(CGPoint.zero, to: rolle)
            let punkt = CGPoint(x: lage.x + anteil.x * groesse.width,
                                y: lage.y + anteil.y * groesse.height)
            stellen(rolle, auf: CGPoint(x: punkt.x - zoomFinger.x, y: punkt.y - zoomFinger.y),
                    inhalt: CGSize(width: lage.x + groesse.width, height: lage.y + groesse.height))
        }

        private func stellen(_ rolle: UIScrollView, auf wunsch: CGPoint, inhalt: CGSize) {
            let rand = rolle.adjustedContentInset
            let breite = max(rolle.contentSize.width, inhalt.width)
            let hoehe = max(rolle.contentSize.height, inhalt.height)
            let maxX = max(-rand.left, breite - rolle.bounds.width + rand.right)
            let maxY = max(-rand.top, hoehe - rolle.bounds.height + rand.bottom)
            let ziel = CGPoint(x: min(max(wunsch.x, -rand.left), maxX),
                               y: min(max(wunsch.y, -rand.top), maxY))
            if abs(rolle.contentOffset.x - ziel.x) > 0.5 || abs(rolle.contentOffset.y - ziel.y) > 0.5 {
                // NUR DIESER EINE SCHRITT ist ausgenommen (ab 1.0.63). 1.0.62
                // sah nach jedem Zoom 0,8 s lang ganz weg — und verschluckte
                // damit genau die Sprünge, die der Nutzer danach meldete
                // („Dann wundert mich, dass das nicht aufgezeichnet ist").
                let vorher = rolle.contentOffset
                eigenerSchritt = true
                rolle.setContentOffset(ziel, animated: false)
                eigenerSchritt = false
                let weg = Double(ziel.y - vorher.y)
                if abs(weg) > Double(rolle.bounds.height) * 0.5 {
                    nachstellzaehler += 1
                    Tempomesser.melde("Nachstellen nach Zoom", dauer: 0,
                                      zusatz: "\(nachstellzaehler)× über ½ Bildschirm · zuletzt "
                                          + String(format: "%.0f pt", weg))
                }
            }
        }
        private var eigenerSchritt = false
        private var nachstellzaehler = 0

        func ausstehendAnwenden(nurBeiNeuerGroesse: Bool) {
            if anteilAusstehend { anteilAnwenden(nurBeiNeuerGroesse: nurBeiNeuerGroesse) }
            guard let soll = ausstehend, let rolle, let traeger else { return }
            if nurBeiNeuerGroesse, traeger.bounds.size == groesseBeimWunsch { return }
            // Wer inzwischen selbst schiebt, hat das letzte Wort.
            if rolle.isDragging || rolle.isDecelerating { ausstehend = nil; return }
            let lage = traeger.convert(CGPoint.zero, to: rolle)
            let rand = rolle.adjustedContentInset
            let breite = max(rolle.contentSize.width, lage.x + traeger.bounds.width)
            let hoehe = max(rolle.contentSize.height, lage.y + traeger.bounds.height)
            let maxX = max(-rand.left, breite - rolle.bounds.width + rand.right)
            let maxY = max(-rand.top, hoehe - rolle.bounds.height + rand.bottom)
            let ziel = CGPoint(x: min(max(lage.x - soll.x, -rand.left), maxX),
                               y: min(max(lage.y - soll.y, -rand.top), maxY))
            if abs(rolle.contentOffset.x - ziel.x) > 0.5 || abs(rolle.contentOffset.y - ziel.y) > 0.5 {
                rolle.setContentOffset(ziel, animated: false)
            }
        }

        func anbringen() {
            guard erkenner == nil, let traeger else { return }
            var weiter = traeger.superview
            while let ansicht = weiter, !(ansicht is UIScrollView) { weiter = ansicht.superview }
            guard let gefunden = weiter as? UIScrollView else {
                DispatchQueue.main.async { self.angebracht(false) }
                return
            }
            let neu = UIPinchGestureRecognizer(target: self, action: #selector(gekniffen(_:)))
            neu.delegate = self
            neu.cancelsTouchesInView = false
            neu.delaysTouchesBegan = false
            gefunden.addGestureRecognizer(neu)
            erkenner = neu
            rolle = gefunden
            // SPRUNGWACHE (ab 1.0.60, gemeldet 12/2026: „Die App springt …
            // grundsätzlich immer auf benachbarte Seiten, wenn ich eine
            // Aktion auf einer Seite ausgeführt habe."). Jede Bewegung der
            // Rolle um mehr als eine halbe Bildschirmhöhe in EINEM Schritt,
            // die weder ein Finger noch ein Zoom verursacht hat, wird mit dem
            // letzten Handgriff unter Einstellungen → Tempo vermerkt
            // („Sprung der Seite"). Damit lässt sich beim nächsten Befund
            // sagen, welcher Handgriff springt, statt es zu vermuten.
            beobachtung = gefunden.observe(\.contentOffset, options: [.old, .new]) { [weak self] rolle, wert in
                guard let alt = wert.oldValue, let neu = wert.newValue else { return }
                let weg = hypot(neu.x - alt.x, neu.y - alt.y)
                guard weg > rolle.bounds.height * 0.5, !rolle.isDragging, !rolle.isDecelerating,
                      !Zweifingerlupe.zoomLaeuft else { return }
                // Das eigene Nachstellen nach einem Zoom ist kein Sprung —
                // es HÄLT die Stelle (ab 1.0.62). Gezählt wird nur, was
                // danach noch woandershin rollt.
                guard self?.eigenerSchritt != true else { return }
                if Zweifingerlupe.erwartetBis > Date() {
                    DispatchQueue.main.async {
                        Zweifingerlupe.nachgestellt += 1
                        Tempomesser.melde("Nachstellen nach Zoom", dauer: 0,
                                          zusatz: "\(Zweifingerlupe.nachgestellt)× · zuletzt "
                                              + String(format: "%.0f pt", Double(neu.y - alt.y)))
                    }
                    return
                }
                // Verschiebt in der Zeit des Nachstellens jemand anderes die
                // Rolle (SwiftUI, das seine eigene Lage wiederherstellt),
                // wird sofort wieder an den gemerkten Punkt gestellt — und
                // der Sprung trotzdem gezählt, mit Vermerk.
                let imNachstellen = (self?.eigenesRollenBis ?? .distantPast) > Date()
                if imNachstellen {
                    DispatchQueue.main.async { self?.anteilAnwenden(nurBeiNeuerGroesse: false) }
                }
                DispatchQueue.main.async {
                    let was = MainActor.assumeIsolated { Haengerwache.notiz() }
                    Zweifingerlupe.spruenge += 1
                    var zusatz = "\(Zweifingerlupe.spruenge)× · zuletzt "
                        + String(format: "%.0f pt", Double(neu.y - alt.y))
                    if !was.isEmpty { zusatz += " nach: " + was }
                    if imNachstellen { zusatz += " (während des Nachstellens, zurückgestellt)" }
                    Tempomesser.melde("Sprung der Seite", dauer: 0, zusatz: zusatz)
                }
            }
            DispatchQueue.main.async { self.angebracht(true) }
        }

        private var beobachtung: NSKeyValueObservation?

        func abnehmen() {
            beobachtung?.invalidate()
            beobachtung = nil
            if let erkenner { erkenner.view?.removeGestureRecognizer(erkenner) }
            erkenner = nil
            rolle?.panGestureRecognizer.isEnabled = true
            rolle = nil
        }

        @objc private func gekniffen(_ g: UIPinchGestureRecognizer) {
            guard let traeger else { return }
            switch g.state {
            case .began:
                Zweifingerlupe.zoomzaehler += 1
                Zweifingerlupe.zoomLaeuft = true
                start = g.location(in: traeger)
                // Für das anteilige Nachstellen (ab 1.0.62): Lage im Inhalt
                // als Anteil, Lage auf dem Bildschirm in Punkten.
                let groesse = traeger.bounds.size
                if groesse.width > 1, groesse.height > 1, let rolle {
                    zoomAnteil = CGPoint(x: start.x / groesse.width, y: start.y / groesse.height)
                    let imInhalt = g.location(in: rolle)
                    zoomFinger = CGPoint(x: imInhalt.x - rolle.contentOffset.x,
                                         y: imInhalt.y - rolle.contentOffset.y)
                } else {
                    zoomAnteil = nil
                }
                // Das Schieben ruht, solange gezoomt wird: Sonst wanderte
                // der Inhalt unter den Fingern weg, und der Brennpunkt,
                // um den skaliert wird, stimmte nicht mehr.
                rolle?.panGestureRecognizer.isEnabled = false
                bewegung(.beginnt, Double(g.scale), start)
            case .changed:
                bewegung(.laeuft, Double(g.scale), start)
            case .ended, .cancelled, .failed:
                Zweifingerlupe.zoomLaeuft = false
                rolle?.panGestureRecognizer.isEnabled = true
                bewegung(.endet, Double(g.scale), start)
            default:
                break
            }
        }

        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { erlaubt }

        func gestureRecognizer(_ g: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith anderer: UIGestureRecognizer) -> Bool {
            true
        }
    }
}

/// Ein Griff, über den `ReiseView` die Rollfläche stellen kann (ab 1.0.53).
///
/// Bis 1.0.52 rollte die Bühne nach dem Zoomen über `scrollTo` auf eine
/// SEITE mit Anker. Ein `LazyVStack` kennt die Lage einer Seite, die er noch
/// nicht gebaut hat, aber nur geschätzt — gemeldet 11/2026: „beim Zoomen
/// [verspringt] die Seite und zunächst [wird] eine andere angezeigt".
/// Jetzt wird der Versatz der Rollfläche direkt gesetzt, aus derselben
/// Rechnung (`Zoomanker.sollversatz`); `scrollTo` bleibt nur als Rückfall.
final class Lupengriff {
    weak var lenker: Zweifingerlupe.Lenker?

    /// `false`, wenn keine Rollfläche greifbar ist — dann rollt der Aufrufer
    /// selbst.
    func rollen(soll: CGPoint) -> Bool {
        guard let lenker else { return false }
        lenker.rollen(soll: soll)
        return true
    }

    /// Nach einem Zweifinger-Zoom (ab 1.0.62): den Punkt, der beim Aufsetzen
    /// unter den Fingern lag, anteilig wieder dorthin stellen.
    func nachZoomRollen() -> Bool {
        guard let lenker else { return false }
        return lenker.nachZoomRollen()
    }
}
