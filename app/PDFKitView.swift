import SwiftUI
import PDFKit
import AppKit

struct PDFKitView: NSViewRepresentable {
    var url: URL?
    var continuous: Bool = false

    final class Coordinator {
        var lastURL: URL?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        configure(view)
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        configure(view)

        guard let url else {
            view.document = nil
            context.coordinator.lastURL = nil
            return
        }

        if view.document?.documentURL?.standardizedFileURL != url.standardizedFileURL {
            view.document = PDFDocument(url: url)
            context.coordinator.lastURL = url
            view.layoutSubtreeIfNeeded()
            fit(view)
            DispatchQueue.main.async {
                fit(view)
                view.needsDisplay = true
            }
        }
    }

    private func configure(_ view: PDFView) {
        view.backgroundColor = .windowBackgroundColor
        view.displayMode = continuous ? .singlePageContinuous : .singlePage
        view.displayBox = .mediaBox
        view.displayDirection = .vertical
        view.displaysPageBreaks = continuous
        view.pageShadowsEnabled = true
        view.autoScales = true
    }

    private func fit(_ view: PDFView) {
        guard view.document != nil else { return }
        view.autoScales = true
        let scale = view.scaleFactorForSizeToFit
        if scale.isFinite, scale > 0 {
            view.scaleFactor = scale
        }
    }
}
