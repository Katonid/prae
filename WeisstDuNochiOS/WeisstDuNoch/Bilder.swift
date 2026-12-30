import ImageIO
import SwiftUI

enum Bildquelle {
    /// Verkleinert schon beim Lesen, damit große Bilder den Speicher nicht füllen.
    static func lies(_ datei: URL, kante: CGFloat) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let q = CGImageSourceCreateWithURL(datei as CFURL, nil),
                  let b = CGImageSourceCreateThumbnailAtIndex(q, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceCreateThumbnailWithTransform: true,
                      kCGImageSourceShouldCacheImmediately: true,
                      kCGImageSourceThumbnailMaxPixelSize: kante,
                  ] as CFDictionary) else { return nil }
            return UIImage(cgImage: b)
        }.value
    }
}

/// Foto oder Standbild eines Videos, das seinen Rahmen füllt.
struct Foto: View {
    let aufnahme: Aufnahme
    let kante: CGFloat
    var beiBild: (UIImage) -> Void = { _ in }
    @Environment(Empfang.self) private var empfang
    @State private var bild: UIImage?

    var body: some View {
        Color.flaeche
            .overlay {
                if let bild {
                    Image(uiImage: bild).resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").font(.title2).foregroundStyle(Color.leise.opacity(0.6))
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .task(id: bild == nil ? empfang.stand : -1) {
                guard bild == nil, let b = await Bildquelle.lies(empfang.ablage.bild(aufnahme.id), kante: kante) else { return }
                bild = b
                beiBild(b)
            }
    }
}

/// Mit zwei Fingern oder Doppeltipp vergrößern.
struct Zoombild: UIViewRepresentable {
    let bild: UIImage

    func makeUIView(context: Context) -> Rolle { Rolle() }
    func updateUIView(_ v: Rolle, context: Context) { v.bildfeld.image = bild }

    final class Rolle: UIScrollView, UIScrollViewDelegate {
        let bildfeld = UIImageView()

        override init(frame: CGRect) {
            super.init(frame: frame)
            delegate = self
            maximumZoomScale = 4
            showsVerticalScrollIndicator = false
            showsHorizontalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            isScrollEnabled = false     // sonst käme das Blättern nicht durch
            bildfeld.contentMode = .scaleAspectFit
            addSubview(bildfeld)
            let doppelt = UITapGestureRecognizer(target: self, action: #selector(doppeltipp))
            doppelt.numberOfTapsRequired = 2
            addGestureRecognizer(doppelt)
        }
        required init?(coder: NSCoder) { fatalError() }

        private var masse = CGSize.zero
        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != masse else { return }
            masse = bounds.size
            zoomScale = 1
            bildfeld.frame = CGRect(origin: .zero, size: masse)
            contentSize = masse
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { bildfeld }
        func scrollViewDidZoom(_ scrollView: UIScrollView) { isScrollEnabled = zoomScale > 1.01 }

        @objc private func doppeltipp(_ g: UITapGestureRecognizer) {
            if zoomScale > 1.01 { setZoomScale(1, animated: true); return }
            let p = g.location(in: bildfeld)
            let b = bounds.width / 2.5, h = bounds.height / 2.5
            zoom(to: CGRect(x: p.x - b / 2, y: p.y - h / 2, width: b, height: h), animated: true)
        }
    }
}
