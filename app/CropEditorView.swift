import SwiftUI
import AppKit

struct CropEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var model: AppModel
    @ObservedObject var session: DocumentSession

    var pageID: UUID

    @State private var image: NSImage?
    @State private var cropRect = PDFService.fullCrop
    @State private var preset: CropPreset = .free
    @State private var dragStartRect: CGRect?
    @State private var isLoading = true

    private let minSize: CGFloat = 0.03

    private var pageNumber: Int? {
        guard let index = session.pages.firstIndex(where: { $0.id == pageID }) else { return nil }
        return index + 1
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("Recortar página %lld", pageNumber ?? 0))
                        .font(.title2.weight(.semibold))
                    Text("Se muestra el escaneo completo: puedes ampliar el área o recuperar lo que se había recortado. El OCR se hará al guardar.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
            }
            .padding(22)

            Divider()

            HStack(spacing: 8) {
                Text("Proporción:")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("Proporción", selection: $preset) {
                    ForEach(CropPreset.allCases) { value in
                        Text(value.displayName).tag(value)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: 170)
                .onChange(of: preset) { value in
                    applyPreset(value)
                }

                Button("Página completa") {
                    preset = .free
                    cropRect = PDFService.fullCrop
                }

                Spacer()

                Text("\(Int(round(cropRect.width * 100)))% × \(Int(round(cropRect.height * 100)))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 10)

            Divider()

            ZStack {
                Color(nsColor: .underPageBackgroundColor)

                if isLoading {
                    ProgressView("Preparando la vista previa…")
                } else if let image {
                    GeometryReader { geometry in
                        let frame = imageFrame(for: image, in: geometry.size)
                        ZStack(alignment: .topLeading) {
                            Image(nsImage: image)
                                .resizable()
                                .frame(width: frame.width, height: frame.height)
                                .position(x: frame.midX, y: frame.midY)

                            cropOverlay(imageFrame: frame, viewSize: geometry.size)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    EmptyStateView(
                        icon: "photo",
                        title: L10n.t("No se pudo cargar la página"),
                        message: L10n.t("Cierra esta ventana y vuelve a intentarlo.")
                    )
                }
            }
            .padding(18)

            Divider()

            HStack {
                Text("El recorte se aplica desde el escaneo completo. El original queda disponible para Restablecer.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancelar") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Aplicar recorte") {
                    model.applyCrop(pageID: pageID, normalizedRect: cropRect)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(image == nil)
            }
            .padding(18)
        }
        .frame(minWidth: 900, minHeight: 680)
        .task {
            await loadImage()
        }
    }

    @ViewBuilder
    private func cropOverlay(imageFrame: CGRect, viewSize: CGSize) -> some View {
        let cropFrame = frame(for: cropRect, in: imageFrame)

        Path { path in
            path.addRect(CGRect(origin: .zero, size: viewSize))
            path.addRect(cropFrame)
        }
        .fill(Color.black.opacity(0.42), style: FillStyle(eoFill: true))

        Rectangle()
            .path(in: cropFrame)
            .stroke(Color.accentColor, lineWidth: 2)
            .allowsHitTesting(false)

        Rectangle()
            .fill(Color.white.opacity(0.001))
            .frame(width: max(1, cropFrame.width), height: max(1, cropFrame.height))
            .position(x: cropFrame.midX, y: cropFrame.midY)
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        if dragStartRect == nil { dragStartRect = cropRect }
                        guard let start = dragStartRect else { return }
                        let dx = value.translation.width / imageFrame.width
                        let dy = value.translation.height / imageFrame.height
                        var rect = start
                        rect.origin.x = clamp(start.minX + dx, 0, 1 - start.width)
                        rect.origin.y = clamp(start.minY + dy, 0, 1 - start.height)
                        cropRect = rect
                    }
                    .onEnded { _ in dragStartRect = nil }
            )

        ForEach(CropCorner.allCases) { corner in
            Circle()
                .fill(Color.white)
                .overlay(Circle().stroke(Color.accentColor, lineWidth: 2))
                .frame(width: 15, height: 15)
                .shadow(radius: 2)
                .position(point(for: corner, in: cropFrame))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if dragStartRect == nil { dragStartRect = cropRect }
                            guard let start = dragStartRect else { return }
                            let dx = value.translation.width / imageFrame.width
                            let dy = value.translation.height / imageFrame.height
                            cropRect = resized(start, corner: corner, dx: dx, dy: dy)
                        }
                        .onEnded { _ in dragStartRect = nil }
                )
        }
    }

    private func loadImage() async {
        isLoading = true
        defer { isLoading = false }
        guard let page = session.pages.first(where: { $0.id == pageID }),
              let url = session.sourceURL(page) ?? session.pageURL(page) else {
            return
        }
        let rotation = page.sourceImage == nil ? 0 : page.rotation
        let cgImage = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            guard let preview = PDFService.previewImage(at: url, maxPixelWidth: 1800) else {
                return nil
            }
            return rotation == 0 ? preview : PDFService.rotate(preview, degrees: rotation)
        }.value
        if let cgImage {
            image = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
            preset = .free
            cropRect = page.sourceImage == nil
                ? PDFService.fullCrop
                : (page.cropNormalized ?? PDFService.fullCrop)
        }
    }

    private func applyPreset(_ value: CropPreset, for image: NSImage? = nil) {
        guard let image = image ?? self.image else { return }
        if value == .full {
            cropRect = CGRect(x: 0, y: 0, width: 1, height: 1)
            return
        }
        guard let aspect = value.aspect else { return }
        let imageAspect = image.size.width / max(image.size.height, 1)
        var height: CGFloat = 0.90
        var width = height * aspect * (1.0 / imageAspect)
        if width > 0.94 {
            width = 0.94
            height = width / (aspect * (1.0 / imageAspect))
        }
        width = clamp(width, minSize, 1)
        height = clamp(height, minSize, 1)
        cropRect = CGRect(
            x: (1 - width) / 2,
            y: (1 - height) / 2,
            width: width,
            height: height
        )
    }

    private func applyPreset(_ value: CropPreset) {
        applyPreset(value, for: image)
    }

    private func resized(_ start: CGRect, corner: CropCorner, dx: CGFloat, dy: CGFloat) -> CGRect {
        var rect = start
        switch corner {
        case .topLeft:
            let x = clamp(start.minX + dx, 0, start.maxX - minSize)
            let y = clamp(start.minY + dy, 0, start.maxY - minSize)
            rect = CGRect(x: x, y: y, width: start.maxX - x, height: start.maxY - y)
        case .topRight:
            let x = clamp(start.maxX + dx, start.minX + minSize, 1)
            let y = clamp(start.minY + dy, 0, start.maxY - minSize)
            rect = CGRect(x: start.minX, y: y, width: x - start.minX, height: start.maxY - y)
        case .bottomLeft:
            let x = clamp(start.minX + dx, 0, start.maxX - minSize)
            let y = clamp(start.maxY + dy, start.minY + minSize, 1)
            rect = CGRect(x: x, y: start.minY, width: start.maxX - x, height: y - start.minY)
        case .bottomRight:
            let x = clamp(start.maxX + dx, start.minX + minSize, 1)
            let y = clamp(start.maxY + dy, start.minY + minSize, 1)
            rect = CGRect(x: start.minX, y: start.minY, width: x - start.minX, height: y - start.minY)
        }
        return rect
    }

    private func imageFrame(for image: NSImage, in size: CGSize) -> CGRect {
        let available = CGSize(width: max(60, size.width - 40), height: max(60, size.height - 40))
        let scale = min(available.width / image.size.width, available.height / image.size.height)
        let width = image.size.width * scale
        let height = image.size.height * scale
        return CGRect(
            x: (size.width - width) / 2,
            y: (size.height - height) / 2,
            width: width,
            height: height
        )
    }

    private func frame(for normalized: CGRect, in imageFrame: CGRect) -> CGRect {
        CGRect(
            x: imageFrame.minX + normalized.minX * imageFrame.width,
            y: imageFrame.minY + normalized.minY * imageFrame.height,
            width: normalized.width * imageFrame.width,
            height: normalized.height * imageFrame.height
        )
    }

    private func point(for corner: CropCorner, in rect: CGRect) -> CGPoint {
        switch corner {
        case .topLeft: return CGPoint(x: rect.minX, y: rect.minY)
        case .topRight: return CGPoint(x: rect.maxX, y: rect.minY)
        case .bottomLeft: return CGPoint(x: rect.minX, y: rect.maxY)
        case .bottomRight: return CGPoint(x: rect.maxX, y: rect.maxY)
        }
    }

    private func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        min(max(value, lower), upper)
    }
}

private enum CropPreset: String, CaseIterable, Identifiable {
    case a4Vertical = "A4 vertical"
    case a4Horizontal = "A4 horizontal"
    case a5 = "A5"
    case photo = "Foto 10×15"
    case receipt = "Recibo"
    case square = "1:1"
    case fourThree = "4:3"
    case full = "Página completa"
    case free = "Libre"

    var id: String { rawValue }

    var displayName: String { L10n.t(rawValue) }

    var aspect: CGFloat? {
        switch self {
        case .a4Vertical: return 210.0 / 297.0
        case .a4Horizontal: return 297.0 / 210.0
        case .a5: return 148.0 / 210.0
        case .photo: return 10.0 / 15.0
        case .receipt: return 0.42
        case .square: return 1
        case .fourThree: return 4.0 / 3.0
        case .full, .free: return nil
        }
    }
}

private enum CropCorner: CaseIterable, Identifiable {
    case topLeft, topRight, bottomLeft, bottomRight
    var id: String { "\(self)" }
}
