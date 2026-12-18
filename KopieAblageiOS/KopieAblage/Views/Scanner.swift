import PhotosUI
import SwiftUI
import VisionKit

/// Apples Dokumentscanner: findet die Ecken des Blatts, löst von selbst
/// aus, zieht die Seite gerade und nimmt beliebig viele Seiten
/// nacheinander auf. Die Ecken lassen sich darin von Hand nachziehen.
struct Dokumentscanner: UIViewControllerRepresentable {
    var fertig: ([UIImage]) -> Void
    var abbruch: () -> Void

    static var verfuegbar: Bool { VNDocumentCameraViewController.isSupported }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let c = VNDocumentCameraViewController()
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ c: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Koordinator { Koordinator(self) }

    final class Koordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let eltern: Dokumentscanner
        init(_ e: Dokumentscanner) { eltern = e }

        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let seiten = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            if seiten.isEmpty { eltern.abbruch() } else { eltern.fertig(seiten) }
        }

        func documentCameraViewControllerDidCancel(_ c: VNDocumentCameraViewController) {
            eltern.abbruch()
        }

        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFailWithError error: Error) {
            eltern.abbruch()
        }
    }
}

/// Fotos aus der Mediathek laden und gerade ziehen.
enum Fotoleser {
    static func bilder(_ auswahl: [PhotosPickerItem]) async -> [UIImage] {
        var bilder: [UIImage] = []
        for eintrag in auswahl {
            guard let daten = try? await eintrag.loadTransferable(type: Data.self),
                  let bild = UIImage(data: daten) else { continue }
            bilder.append(await Bildwerk.entzerrt(bild))
        }
        return bilder
    }
}
