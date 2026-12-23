import MapKit
import SwiftUI

/// Die Karte ist eine `MKMapView`: SwiftUIs `Map` kann keine freien Karten
/// (Kachelschichten) zeigen.
struct KarteView: UIViewRepresentable {
    let modell: Modell
    let ansicht: Kartenansicht
    /// Zählt hoch, wenn der ganze Track gezeigt werden soll.
    let einpassen: Int

    func makeCoordinator() -> Zeichner { Zeichner() }

    func makeUIView(context: Context) -> Karte {
        let karte = Karte()
        karte.delegate = context.coordinator
        karte.showsScale = true
        return karte
    }

    func updateUIView(_ karte: Karte, context: Context) {
        let z = context.coordinator
        z.ansichtSetzen(ansicht, auf: karte)
        // SwiftUI ruft nur dann wieder an, wenn die Werte HIER gelesen werden
        // und nicht erst im aufgeschobenen Auftrag.
        _ = (modell.ausgabe, modell.stelle)
        // Erst zeichnen, wenn die Karte eine Größe hat (siehe `Karte`).
        karte.sobaldSichtbar = { [weak karte] in
            guard let karte else { return }
            aktualisieren(karte, z)
        }
    }

    private func aktualisieren(_ karte: Karte, _ z: Zeichner) {
        z.trackSetzen(modell, auf: karte)
        z.punktSetzen(modell.stand, auf: karte)
        if z.einpassen != einpassen {
            z.einpassen = einpassen
            z.zeigeAlles(auf: karte, bewegt: true)
        }
    }

    /// Eine Karte ohne Größe kennt keinen Maßstab: Linien, die dann schon
    /// dazukommen, zeichnet MapKit für den falschen und vergrößert sie nur –
    /// sie stehen viel zu dick da. Der Auftrag wartet deshalb auf das erste
    /// Layout.
    final class Karte: MKMapView {
        var sobaldSichtbar: (() -> Void)? {
            didSet { ausfuehren() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            ausfuehren()
        }

        private func ausfuehren() {
            guard !bounds.isEmpty, let auftrag = sobaldSichtbar else { return }
            sobaldSichtbar = nil
            auftrag()
        }
    }

    final class Zeichner: NSObject, MKMapViewDelegate {
        var einpassen = 0
        private var ansicht: Kartenansicht?
        private var kacheln: Kachelschicht?
        private var ausgabe = -1
        private var linien: [MKOverlay] = []
        private var zeichen: [MKAnnotation] = []
        private var rahmen = MKMapRect.null
        private let punkt = Zeichen(.punkt)

        func ansichtSetzen(_ neu: Kartenansicht, auf karte: MKMapView) {
            guard neu != ansicht else { return }
            ansicht = neu
            karte.preferredConfiguration = neu.grundkarte
            if let kacheln { karte.removeOverlay(kacheln) }
            kacheln = neu.quelle.map(Kachelschicht.init)
            // Ganz nach unten, unter die Linien.
            if let kacheln { karte.insertOverlay(kacheln, at: 0, level: .aboveLabels) }
        }

        @MainActor func trackSetzen(_ modell: Modell, auf karte: MKMapView) {
            guard modell.ausgabe != ausgabe else { return }
            ausgabe = modell.ausgabe
            karte.removeOverlays(linien)
            karte.removeAnnotations(zeichen)
            karte.removeAnnotation(punkt)
            linien = []
            zeichen = []
            rahmen = .null
            guard let datei = modell.datei, let track = modell.gewaehlt,
                  let verlauf = modell.verlauf, let start = verlauf.punkte.first,
                  let ende = verlauf.punkte.last else { return }

            let andere = datei.tracks.indices
                .filter { modell.trackNr != nil && $0 != modell.trackNr }
                .flatMap { datei.tracks[$0].abschnitte }
            if !andere.isEmpty { linien.append(Linie(andere, .andere)) }
            // Der helle Rand hält die Linie auch auf dem Satellitenbild sichtbar.
            linien.append(Linie(track.abschnitte, .rand))
            let linie = Linie(track.abschnitte, .track)
            linien.append(linie)
            // Erst der Ausschnitt, dann die Linien – aus demselben Grund.
            rahmen = linie.boundingMapRect
            zeigeAlles(auf: karte, bewegt: false)
            karte.addOverlays(linien, level: .aboveLabels)

            zeichen = datei.wegpunkte.map { Zeichen(.wegpunkt, bei: $0.ort, titel: $0.name) }
            zeichen.append(Zeichen(.ende, bei: ende))
            zeichen.append(Zeichen(.start, bei: start))
            karte.addAnnotations(zeichen)
            punkt.coordinate = Zeichen.ort(start)
            karte.addAnnotation(punkt)
        }

        func punktSetzen(_ stand: Verlauf.Stand?, auf karte: MKMapView) {
            guard let stand else { return }
            let ort = Zeichen.ort(stand.ort)
            guard ort.latitude != punkt.coordinate.latitude
                    || ort.longitude != punkt.coordinate.longitude else { return }
            punkt.coordinate = ort
            nachfuehren(karte)
        }

        /// Läuft der Punkt aus dem Bild, schiebt sich die Karte gerade so
        /// weit mit, dass er am Rand sichtbar bleibt.
        private func nachfuehren(_ karte: MKMapView) {
            let sichtbar = karte.bounds.inset(by: karte.safeAreaInsets).insetBy(dx: 50, dy: 50)
            guard sichtbar.width > 0, sichtbar.height > 0 else { return }
            let p = karte.convert(punkt.coordinate, toPointTo: karte)
            // Liegt der Punkt weit außerhalb (gekippte Karte: hinter dem
            // Horizont), ist die Umrechnung nicht mehr zu gebrauchen.
            guard p.x.isFinite, p.y.isFinite, abs(p.x) < 5_000, abs(p.y) < 5_000 else {
                karte.setCenter(punkt.coordinate, animated: false)
                return
            }
            let dx = p.x - min(max(p.x, sichtbar.minX), sichtbar.maxX)
            let dy = p.y - min(max(p.y, sichtbar.minY), sichtbar.maxY)
            guard dx != 0 || dy != 0 else { return }
            let mitte = karte.convert(karte.centerCoordinate, toPointTo: karte)
            let neu = karte.convert(CGPoint(x: mitte.x + dx, y: mitte.y + dy), toCoordinateFrom: karte)
            karte.setCenter(CLLocationCoordinate2DIsValid(neu) ? neu : punkt.coordinate, animated: false)
        }

        func zeigeAlles(auf karte: MKMapView, bewegt: Bool) {
            guard !rahmen.isNull else { return }
            // Ein Track auf der Stelle ergäbe sonst den größtmöglichen Zoom.
            let mindestens = 300 * MKMapPointsPerMeterAtLatitude(
                MKMapPoint(x: rahmen.midX, y: rahmen.midY).coordinate.latitude)
            let r = rahmen.insetBy(dx: min(0, (rahmen.width - mindestens) / 2),
                                   dy: min(0, (rahmen.height - mindestens) / 2))
            karte.setVisibleMapRect(r, edgePadding: UIEdgeInsets(top: 40, left: 40, bottom: 40, right: 40),
                                    animated: bewegt)
        }

        // MARK: Zeichnen

        func mapView(_ karte: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let k = overlay as? Kachelschicht { return MKTileOverlayRenderer(tileOverlay: k) }
            guard let linie = overlay as? Linie else { return MKOverlayRenderer(overlay: overlay) }
            let r = MKMultiPolylineRenderer(multiPolyline: linie)
            r.lineJoin = .round
            r.lineCap = .round
            switch linie.art {
            case .andere:
                r.strokeColor = UIColor.darkGray.withAlphaComponent(0.6)
                r.lineWidth = 3
            case .rand:
                r.strokeColor = .white
                r.lineWidth = 7
            case .track:
                r.strokeColor = .systemBlue
                r.lineWidth = 4
            }
            return r
        }

        func mapView(_ karte: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let z = annotation as? Zeichen else { return nil }
            if z.art == .wegpunkt {
                let v = MKMarkerAnnotationView(annotation: z, reuseIdentifier: nil)
                v.markerTintColor = .systemGray
                v.glyphImage = UIImage(systemName: "mappin")
                return v
            }
            let v = MKAnnotationView(annotation: z, reuseIdentifier: nil)
            let (groesse, farbe): (CGFloat, UIColor) = switch z.art {
            case .punkt: (24, .systemOrange)
            case .start: (15, .systemGreen)
            default: (15, .systemRed)
            }
            v.bounds = CGRect(x: 0, y: 0, width: groesse, height: groesse)
            v.backgroundColor = farbe
            v.layer.cornerRadius = groesse / 2
            v.layer.borderWidth = z.art == .punkt ? 4 : 2.5
            v.layer.borderColor = UIColor.white.cgColor
            v.layer.shadowOpacity = 0.35
            v.layer.shadowRadius = 2
            v.layer.shadowOffset = CGSize(width: 0, height: 1)
            v.displayPriority = .required
            v.zPriority = z.art == .punkt ? .max : .defaultUnselected
            v.isEnabled = false
            v.isAccessibilityElement = z.art != .punkt
            v.accessibilityLabel = z.art == .start ? "Start" : "Ende"
            return v
        }
    }
}

private final class Linie: MKMultiPolyline {
    enum Art { case andere, rand, track }
    private(set) var art = Art.track

    convenience init(_ abschnitte: [[Punkt]], _ art: Art) {
        self.init(abschnitte.filter { $0.count > 1 }.map { a in
            let orte = a.map(Zeichen.ort)
            return MKPolyline(coordinates: orte, count: orte.count)
        })
        self.art = art
    }
}

private final class Zeichen: MKPointAnnotation {
    enum Art { case punkt, start, ende, wegpunkt }
    let art: Art

    init(_ art: Art, bei p: Punkt? = nil, titel: String? = nil) {
        self.art = art
        super.init()
        if let p { coordinate = Self.ort(p) }
        title = titel
    }

    static func ort(_ p: Punkt) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: p.breite, longitude: p.laenge)
    }
}
