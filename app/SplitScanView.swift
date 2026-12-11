import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct SplitScanView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var split: SplitScanModel

    @State private var addMode = false
    @State private var draggingID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if split.phase == .ready {
                destinationBar
                Divider()
                if let hint = split.fallbackHint {
                    fallbackBanner(hint)
                    Divider()
                }
                reviewContent
                    .disabled(split.isApplying)
            } else {
                statusContent
            }

            Divider()
            footer
                .disabled(split.isApplying)
        }
        .frame(minWidth: 1080, minHeight: 720)
        .task {
            await split.start()
        }
        .onExitCommand {
            if addMode {
                addMode = false
            } else {
                close()
            }
        }
        .onChange(of: split.phase) { phase in
            #if ESCANEAR_TESTING
            if phase == .ready,
               ProcessInfo.processInfo.environment["ESCANEAR_AUTOCONFIRM_SPLIT"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    Task { await model.confirmSplitScan() }
                }
            }
            #endif
        }
        .onDeleteCommand {
            guard split.phase == .ready, !split.isApplying else { return }
            if addMode {
                addMode = false
            } else {
                split.deleteSelected()
            }
        }
    }

    // MARK: - Cabecera

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Dividir escaneo")
                    .font(.title2.weight(.semibold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button {
                rescan()
            } label: {
                Label("Volver a escanear", systemImage: "arrow.clockwise")
            }
            .disabled(split.phase == .scanning || split.isApplying)
            .help("Escanear de nuevo toda la superficie")

            Button {
                close()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .disabled(split.isApplying || split.phase == .scanning)
            .help("Cerrar y descartar este escaneo")
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
    }

    private var subtitle: String {
        switch split.phase {
        case .scanning:
            return L10n.t("Escaneando toda la superficie del cristal. Después podrás revisar las áreas.")
        case .failed:
            return L10n.t("No se pudo preparar el escaneo.")
        case .ready:
            if split.regions.isEmpty {
                return L10n.t("No hay áreas. Dibuja una o vuelve a escanear.")
            }
            if split.regions.count == 1 {
                return L10n.t("Revisa el área y elige cómo guardarla.")
            }
            return L10n.t("He encontrado %lld áreas. Revisa los recortes antes de continuar.", split.regions.count)
        }
    }

    // MARK: - Destino

    private var destinationBar: some View {
        HStack(spacing: 14) {
            Text("Guardar como")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Picker("Guardar como", selection: $split.destination) {
                ForEach(split.availableDestinations) { destination in
                    Text(destination.title).tag(destination)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: split.availableDestinations.count > 1 ? 320 : 170)

            VStack(alignment: .leading, spacing: 2) {
                Text(split.destinationExplanation)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if split.profile.format == .png, split.regions.count > 1 {
                    Text("El perfil PNG guarda una imagen por documento.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                } else if split.profile.dpi >= 600 {
                    Text(L10n.t("A %lld ppp, el escaneo completo puede tardar y ocupar bastante espacio.", split.profile.dpi))
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Spacer()
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 11)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
    }

    private func fallbackBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "rectangle.dashed")
                .foregroundStyle(.orange)
            Text(message)
                .font(.callout)
            Spacer()
            if split.selectedRegion != nil {
                Menu {
                    Button("Vertical") {
                        split.splitSelected(axis: .vertical)
                    }
                    Button("Horizontal") {
                        split.splitSelected(axis: .horizontal)
                    }
                } label: {
                    Text("Dividir en 2")
                }
                .fixedSize()

                Button("Dividir en 4") {
                    split.splitAllInFour()
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 9)
        .background(Color.orange.opacity(0.10))
    }

    // MARK: - Contenido

    private var reviewContent: some View {
        HSplitView {
            SplitAreaSidebar(
                split: split,
                addMode: $addMode,
                draggingID: $draggingID
            )
            .frame(minWidth: 230, idealWidth: 248, maxWidth: 290)

            SplitCanvas(
                split: split,
                addMode: $addMode
            )
            .frame(minWidth: 480)

            SplitInspector(split: split)
                .frame(minWidth: 250, idealWidth: 272, maxWidth: 310)
        }
    }

    private var statusContent: some View {
        VStack(spacing: 16) {
            Spacer()
            switch split.phase {
            case .scanning:
                ProgressView()
                    .controlSize(.large)
                Text(split.progress ?? L10n.t("Preparando el escáner…"))
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                Text("Se escanea todo el cristal para no perder ningún ticket ni hoja.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            case .failed(let message):
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 38))
                    .foregroundStyle(.orange)
                Text("No se pudo escanear")
                    .font(.title3.weight(.semibold))
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
                Button {
                    Task { await split.rescan() }
                } label: {
                    Label("Reintentar", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
            case .ready:
                EmptyView()
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Pie

    private var footer: some View {
        HStack(spacing: 14) {
            if split.isApplying {
                ProgressView()
                    .controlSize(.small)
                Text(split.applyProgress ?? L10n.t("Preparando las páginas…"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text(split.summaryText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button("Cancelar") {
                close()
            }
            .disabled(split.phase == .scanning || split.isApplying)

            Button {
                Task { await model.confirmSplitScan() }
            } label: {
                Text(split.confirmButtonTitle)
                    .frame(minWidth: 130)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(!split.canConfirm)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
    }

    // MARK: - Acciones

    private func close() {
        guard !split.isApplying else { return }
        if split.didEdit {
            let discard = model.confirm(
                title: L10n.t("Descartar este escaneo"),
                message: L10n.t("Se perderán los ajustes de las áreas. El escaneo todavía no se ha guardado."),
                confirmTitle: L10n.t("Descartar")
            )
            guard discard else { return }
        }
        model.cancelSplitScan()
    }

    private func rescan() {
        guard !split.isApplying else { return }
        if split.didEdit {
            let again = model.confirm(
                title: L10n.t("Volver a escanear"),
                message: L10n.t("Se perderán los ajustes de las áreas y se capturará de nuevo todo el cristal."),
                confirmTitle: L10n.t("Volver a escanear")
            )
            guard again else { return }
        }
        Task { await split.rescan() }
    }
}

// MARK: - Barra lateral

private struct SplitAreaSidebar: View {
    @ObservedObject var split: SplitScanModel
    @Binding var addMode: Bool
    @Binding var draggingID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Áreas")
                    .font(.headline)
                Text("\(split.regions.count)")
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    addMode.toggle()
                } label: {
                    Image(systemName: addMode ? "xmark" : "plus")
                }
                .buttonStyle(.borderless)
                .help(addMode ? "Cancelar la creación de un área" : "Dibujar un área nueva")
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 10)

            if split.regions.isEmpty {
                EmptyStateView(
                    icon: "rectangle.dashed",
                    title: L10n.t("Sin áreas"),
                    message: L10n.t("Dibuja un área sobre el escaneo o vuelve a escanear.")
                )
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 7) {
                            ForEach(Array(split.regions.enumerated()), id: \.element.id) { index, region in
                                SplitAreaRow(
                                    split: split,
                                    region: region,
                                    index: index,
                                    isSelected: split.selectedRegionID == region.id,
                                    draggingID: $draggingID
                                )
                                .id(region.id)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                    }
                    .onChange(of: split.selectedRegionID) { id in
                        guard let id else { return }
                        withAnimation(.easeInOut(duration: 0.16)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
            }

            Divider()

            VStack(spacing: 8) {
                Button {
                    addMode = true
                } label: {
                    Label("Añadir área", systemImage: "plus.rectangle.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .disabled(addMode)

                Text("También puedes dividir un área desde el menú Dividir.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .controlSize(.small)
            .padding(10)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
    }
}

private struct SplitAreaRow: View {
    @ObservedObject var split: SplitScanModel
    var region: SplitRegion
    var index: Int
    var isSelected: Bool
    @Binding var draggingID: UUID?

    private var color: Color { SplitPalette.color(index) }

    var body: some View {
        HStack(spacing: 9) {
            ZStack(alignment: .topLeading) {
                if let image = split.regionImage(region, maxWidth: 90) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 58, height: 74)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                } else {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.secondary.opacity(0.12))
                        .frame(width: 58, height: 74)
                }
                Text("\(index + 1)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(color, in: Capsule())
                    .padding(3)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.t("Área %lld", index + 1))
                    .font(.callout.weight(.medium))
                Text(split.dimensionsText(for: region))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if region.rotation % 360 != 0 {
                    Text(L10n.t("Giro: %lld°", region.rotation % 360))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            VStack(spacing: 2) {
                Button {
                    split.rotateRegion(id: region.id, by: -90)
                } label: {
                    Image(systemName: "rotate.left")
                }
                .buttonStyle(.borderless)
                .help("Girar 90° a la izquierda")
                Button {
                    split.rotateRegion(id: region.id, by: 90)
                } label: {
                    Image(systemName: "rotate.right")
                }
                .buttonStyle(.borderless)
                .help("Girar 90° a la derecha")
            }
            .font(.caption)

            Button {
                split.deleteRegion(id: region.id)
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("Eliminar área")
        }
        .padding(7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? color.opacity(0.16) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isSelected ? color.opacity(0.65) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            split.select(region.id)
        }
        .onDrag {
            draggingID = region.id
            return NSItemProvider(object: region.id.uuidString as NSString)
        }
        .onDrop(
            of: [UTType.text],
            delegate: SplitRegionDropDelegate(
                targetIndex: index,
                draggingID: $draggingID,
                split: split
            )
        )
        .contextMenu {
            Button("Girar 90° a la izquierda") {
                split.rotateRegion(id: region.id, by: -90)
            }
            Button("Girar 90° a la derecha") {
                split.rotateRegion(id: region.id, by: 90)
            }
            Button("Ajustar al contenido") {
                split.select(region.id)
                split.tightenSelected()
            }
            Divider()
            Button("Eliminar área", role: .destructive) {
                split.deleteRegion(id: region.id)
            }
        }
    }
}

private struct SplitRegionDropDelegate: DropDelegate {
    var targetIndex: Int
    @Binding var draggingID: UUID?
    var split: SplitScanModel

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard let id = draggingID,
              let source = split.regions.firstIndex(where: { $0.id == id }) else {
            draggingID = nil
            return false
        }
        split.moveRegion(from: source, to: targetIndex)
        draggingID = nil
        return true
    }
}

// MARK: - Lienzo

private struct SplitCanvas: View {
    @ObservedObject var split: SplitScanModel
    @Binding var addMode: Bool

    @State private var addStart: CGPoint?
    @State private var addCurrent: CGPoint?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color(nsColor: .underPageBackgroundColor)

                if let image = split.previewImage {
                    let frame = imageFrame(for: image, in: geometry.size)

                    Image(nsImage: image)
                        .resizable()
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)

                    dimOverlay(frame: frame)
                    splitToolbar
                        .position(x: frame.midX, y: 22)
                        .zIndex(20)

                    ForEach(Array(split.regions.enumerated()), id: \.element.id) { index, region in
                        SplitRegionBox(
                            split: split,
                            region: region,
                            index: index,
                            imageFrame: frame
                        )
                        .zIndex(split.selectedRegionID == region.id ? 10 : 5)
                    }

                    if addMode {
                        addAreaOverlay(frame: frame)
                            .zIndex(30)
                    }

                    if split.regions.isEmpty {
                        VStack(spacing: 10) {
                            Text("No hay áreas")
                                .font(.headline)
                            Text("Dibuja un área sobre el escaneo.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            Button("Añadir área") {
                                addMode = true
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(18)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }

                    if addMode {
                        VStack {
                            Spacer()
                            Text("Arrastra sobre el escaneo para dibujar un área. Pulsa Esc para cancelar.")
                                .font(.caption)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(.regularMaterial, in: Capsule())
                                .padding(.bottom, 14)
                        }
                        .frame(maxHeight: .infinity)
                        .zIndex(31)
                        .allowsHitTesting(false)
                    }
                } else {
                    ProgressView()
                }
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: addMode) { enabled in
            if !enabled {
                addStart = nil
                addCurrent = nil
            }
        }
    }

    private var splitToolbar: some View {
        HStack(spacing: 10) {
            Button {
                addMode.toggle()
                addStart = nil
                addCurrent = nil
            } label: {
                Label(
                    addMode ? L10n.t("Cancelar área") : L10n.t("Añadir área"),
                    systemImage: addMode ? "xmark" : "plus.rectangle.on.rectangle"
                )
            }
            .disabled(addMode)

            Menu {
                Button("Dividir en 2 vertical") {
                    split.splitSelected(axis: .vertical)
                }
                Button("Dividir en 2 horizontal") {
                    split.splitSelected(axis: .horizontal)
                }
                Divider()
                Button("Dividir el área en 4") {
                    split.splitAllInFour()
                }
                Divider()
                Button("Unir en una sola área") {
                    split.mergeAllIntoOne()
                }
                .disabled(split.regions.count < 2)
            } label: {
                Label("Dividir", systemImage: "rectangle.split.2x1")
            }
            .disabled(split.selectedRegion == nil)

            Menu {
                Button("Girar todo 90° a la izquierda") {
                    split.rotateAll(by: -90)
                }
                Button("Girar todo 90° a la derecha") {
                    split.rotateAll(by: 90)
                }
            } label: {
                Label("Girar todo", systemImage: "rotate.right")
            }
            .disabled(split.regions.isEmpty)

            Button {
                split.sortByPosition()
            } label: {
                Label("Ordenar", systemImage: "arrow.up.arrow.down")
            }
            .help("Ordenar las áreas de izquierda a derecha y de arriba abajo")
            .disabled(split.regions.count < 2)

            Divider()
                .frame(height: 18)

            Button {
                split.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .disabled(!split.canUndo)
            .help("Deshacer")

            Button {
                split.redo()
            } label: {
                Image(systemName: "arrow.uturn.forward")
            }
            .disabled(!split.canRedo)
            .help("Rehacer")
        }
        .font(.callout)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
    }

    private func dimOverlay(frame: CGRect) -> some View {
        Path { path in
            // Un rectángulo muy grande cubre también los márgenes de la vista.
            path.addRect(CGRect(x: -2000, y: -2000, width: 8000, height: 8000))
            for region in split.regions {
                path.addRect(self.frame(for: region.rect, in: frame))
            }
        }
        .fill(Color.black.opacity(0.24), style: FillStyle(eoFill: true))
        .allowsHitTesting(false)
    }

    private func addAreaOverlay(frame: CGRect) -> some View {
        ZStack(alignment: .topLeading) {
            Color.white.opacity(0.001)

            if let start = addStart, let current = addCurrent {
                let rect = viewRect(from: start, to: current)
                Rectangle()
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .background(Color.accentColor.opacity(0.08))
                    .frame(width: max(1, rect.width), height: max(1, rect.height))
                    .position(x: rect.midX, y: rect.midY)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    if addStart == nil {
                        addStart = clampPoint(value.startLocation, in: frame)
                    }
                    addCurrent = clampPoint(value.location, in: frame)
                }
                .onEnded { value in
                    defer {
                        addStart = nil
                        addCurrent = nil
                    }
                    guard let start = addStart else { return }
                    let end = clampPoint(value.location, in: frame)
                    let rect = normalizedRect(from: start, to: end, in: frame)
                    guard rect.width >= 0.02, rect.height >= 0.02 else { return }
                    split.addRegion(rect)
                    addMode = false
                }
        )
    }

    private func imageFrame(for image: NSImage, in size: CGSize) -> CGRect {
        let available = CGSize(width: max(80, size.width - 40), height: max(80, size.height - 96))
        let scale = min(available.width / max(image.size.width, 1), available.height / max(image.size.height, 1))
        let width = image.size.width * scale
        let height = image.size.height * scale
        return CGRect(
            x: (size.width - width) / 2,
            y: (size.height - height) / 2 + 16,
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

    private func clampPoint(_ point: CGPoint, in frame: CGRect) -> CGPoint {
        CGPoint(
            x: min(max(point.x, frame.minX), frame.maxX),
            y: min(max(point.y, frame.minY), frame.maxY)
        )
    }

    private func normalizedRect(from start: CGPoint, to end: CGPoint, in frame: CGRect) -> CGRect {
        let minX = min(start.x, end.x)
        let minY = min(start.y, end.y)
        let width = abs(end.x - start.x)
        let height = abs(end.y - start.y)
        return CGRect(
            x: (minX - frame.minX) / max(frame.width, 1),
            y: (minY - frame.minY) / max(frame.height, 1),
            width: width / max(frame.width, 1),
            height: height / max(frame.height, 1)
        )
    }

    private func viewRect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(
            x: min(start.x, end.x),
            y: min(start.y, end.y),
            width: abs(end.x - start.x),
            height: abs(end.y - start.y)
        )
    }
}

private struct SplitRegionBox: View {
    @ObservedObject var split: SplitScanModel
    var region: SplitRegion
    var index: Int
    var imageFrame: CGRect

    @State private var dragStart: CGRect?
    @State private var resizeStart: CGRect?

    private var isSelected: Bool { split.selectedRegionID == region.id }
    private var color: Color { SplitPalette.color(index) }
    private var regionFrame: CGRect {
        CGRect(
            x: imageFrame.minX + region.rect.minX * imageFrame.width,
            y: imageFrame.minY + region.rect.minY * imageFrame.height,
            width: region.rect.width * imageFrame.width,
            height: region.rect.height * imageFrame.height
        )
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .strokeBorder(color, lineWidth: isSelected ? 2.5 : 1.5)
                .background(Rectangle().fill(Color.white.opacity(0.001)))
                .frame(width: max(1, regionFrame.width), height: max(1, regionFrame.height))
                .position(x: regionFrame.midX, y: regionFrame.midY)
                .contentShape(Rectangle())
                .onTapGesture {
                    split.select(region.id)
                }
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { value in
                            split.select(region.id)
                            if dragStart == nil {
                                dragStart = region.rect
                                split.beginInteractiveEdit()
                            }
                            guard let start = dragStart else { return }
                            let dx = value.translation.width / max(imageFrame.width, 1)
                            let dy = value.translation.height / max(imageFrame.height, 1)
                            let candidate = CGRect(
                                x: start.minX + dx,
                                y: start.minY + dy,
                                width: start.width,
                                height: start.height
                            )
                            split.updateRegionRect(region.id, rect: candidate)
                        }
                        .onEnded { _ in
                            dragStart = nil
                            split.endInteractiveEdit()
                        }
                )

            Text("\(index + 1)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(color, in: Capsule())
                .position(x: regionFrame.minX + 14, y: regionFrame.minY + 12)

            if isSelected {
                ForEach(SplitCorner.allCases) { corner in
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().stroke(color, lineWidth: 2))
                        .frame(width: 14, height: 14)
                        .shadow(radius: 1.5)
                        .position(point(for: corner))
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    if resizeStart == nil {
                                        resizeStart = region.rect
                                        split.beginInteractiveEdit()
                                    }
                                    guard let start = resizeStart else { return }
                                    let dx = value.translation.width / max(imageFrame.width, 1)
                                    let dy = value.translation.height / max(imageFrame.height, 1)
                                    split.updateRegionRect(
                                        region.id,
                                        rect: resized(start, corner: corner, dx: dx, dy: dy)
                                    )
                                }
                                .onEnded { _ in
                                    resizeStart = nil
                                    split.endInteractiveEdit()
                                }
                        )
                }
            }
        }
    }

    private func point(for corner: SplitCorner) -> CGPoint {
        switch corner {
        case .topLeft: return CGPoint(x: regionFrame.minX, y: regionFrame.minY)
        case .topRight: return CGPoint(x: regionFrame.maxX, y: regionFrame.minY)
        case .bottomLeft: return CGPoint(x: regionFrame.minX, y: regionFrame.maxY)
        case .bottomRight: return CGPoint(x: regionFrame.maxX, y: regionFrame.maxY)
        }
    }

    private func resized(_ start: CGRect, corner: SplitCorner, dx: CGFloat, dy: CGFloat) -> CGRect {
        var rect = start
        let minSize: CGFloat = 0.02
        switch corner {
        case .topLeft:
            let x = min(max(start.minX + dx, 0), start.maxX - minSize)
            let y = min(max(start.minY + dy, 0), start.maxY - minSize)
            rect = CGRect(x: x, y: y, width: start.maxX - x, height: start.maxY - y)
        case .topRight:
            let x = min(max(start.maxX + dx, start.minX + minSize), 1)
            let y = min(max(start.minY + dy, 0), start.maxY - minSize)
            rect = CGRect(x: start.minX, y: y, width: x - start.minX, height: start.maxY - y)
        case .bottomLeft:
            let x = min(max(start.minX + dx, 0), start.maxX - minSize)
            let y = min(max(start.maxY + dy, start.minY + minSize), 1)
            rect = CGRect(x: x, y: start.minY, width: start.maxX - x, height: y - start.minY)
        case .bottomRight:
            let x = min(max(start.maxX + dx, start.minX + minSize), 1)
            let y = min(max(start.maxY + dy, start.minY + minSize), 1)
            rect = CGRect(x: start.minX, y: start.minY, width: x - start.minX, height: y - start.minY)
        }
        return rect
    }
}

private enum SplitCorner: CaseIterable, Identifiable {
    case topLeft, topRight, bottomLeft, bottomRight
    var id: String { "\(self)" }
}

// MARK: - Inspector

private struct SplitInspector: View {
    @ObservedObject var split: SplitScanModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let region = split.selectedRegion, let index = split.selectedRegionIndex {
                    Text(L10n.t("Área %lld", index + 1))
                        .font(.title3.weight(.semibold))

                    VStack(spacing: 8) {
                        if let image = split.regionImage(region, maxWidth: 420) {
                            Image(nsImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: .infinity, minHeight: 150, maxHeight: 260)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6))
                                )
                        }
                        Text("Vista previa del resultado")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 8) {
                        InfoRow(label: L10n.t("Tamaño"), value: split.dimensionsText(for: region))
                        InfoRow(label: L10n.t("Rotación"), value: "\(region.rotation % 360)°")
                        InfoRow(label: L10n.t("Posición"), value: L10n.t("%lld de %lld", index + 1, split.regions.count))
                    }

                    Divider()

                    VStack(spacing: 9) {
                        HStack(spacing: 8) {
                            Button {
                                split.rotateRegion(id: region.id, by: -90)
                            } label: {
                                Label("Izquierda", systemImage: "rotate.left")
                                    .frame(maxWidth: .infinity)
                            }
                            Button {
                                split.rotateRegion(id: region.id, by: 90)
                            } label: {
                                Label("Derecha", systemImage: "rotate.right")
                                    .frame(maxWidth: .infinity)
                            }
                        }

                        Button {
                            split.tightenSelected()
                        } label: {
                            Label("Ajustar al contenido", systemImage: "arrow.down.right.and.arrow.up.left")
                                .frame(maxWidth: .infinity)
                        }

                        Button {
                            split.splitSelected(axis: .vertical)
                        } label: {
                            Label("Dividir en 2 vertical", systemImage: "rectangle.split.2x1")
                                .frame(maxWidth: .infinity)
                        }

                        Button(role: .destructive) {
                            split.deleteSelected()
                        } label: {
                            Label("Eliminar área", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .controlSize(.regular)
                } else {
                    EmptyStateView(
                        icon: "cursorarrow.rays",
                        title: L10n.t("Selecciona un área"),
                        message: L10n.t("Haz clic en un área del escaneo o en la lista para revisarla.")
                    )
                }
            }
            .padding(16)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
    }
}

// MARK: - Paleta

private enum SplitPalette {
    static let colors: [Color] = [.blue, .green, .orange, .purple, .pink, .teal, .indigo, .red]

    static func color(_ index: Int) -> Color {
        colors[index % colors.count]
    }
}
