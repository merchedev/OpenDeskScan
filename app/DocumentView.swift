import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct DocumentView: View {
    @ObservedObject var session: DocumentSession
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            HSplitView {
                PageSidebar(session: session)
                    .frame(minWidth: 210, idealWidth: 235, maxWidth: 280)
                PageCanvas(session: session)
                    .frame(minWidth: 480)
                PageInspector(session: session)
                    .frame(minWidth: 260, idealWidth: 285, maxWidth: 320)
            }
            StatusBarView(session: session)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    Button("Escanear una página al final") {
                        model.requestScanPage()
                    }
                    Button("Escanear y dividir…") {
                        model.requestSplitScan()
                    }
                } label: {
                    Label("Escanear", systemImage: "scanner")
                } primaryAction: {
                    model.requestScanPage()
                }
                .help("Escanear una página con tamaño automático")
                .disabled(session.isScanning || !session.canAddPages)

                Menu {
                    Button("Escanear al final con opciones…") {
                        model.requestScanPageWithOptions()
                    }
                    Button("Insertar después con opciones…") {
                        if let id = session.selectedPageID {
                            model.requestScanPageWithOptions(insertAfter: id)
                        }
                    }
                    .disabled(session.selectedPage == nil)
                } label: {
                    Label("Opciones de escaneo", systemImage: "slider.horizontal.3")
                }
                .help("Elegir tamaño o recorte para la próxima página")
                .disabled(session.isScanning || !session.canAddPages)

                Menu {
                    Button("Insertar página después de la actual") {
                        if let id = session.selectedPageID {
                            model.requestScanPage(insertAfter: id)
                        }
                    }
                    .disabled(session.selectedPage == nil || session.isScanning || !session.canAddPages)

                    Divider()

                    Button("Reemplazar página…") {
                        if let id = session.selectedPageID {
                            model.replacePage(id)
                        }
                    }
                    .disabled(session.selectedPage == nil || session.isScanning)

                    Button("Recortar página…") {
                        if let id = session.selectedPageID {
                            model.activeSheet = .crop(id)
                        }
                    }
                    .disabled(session.selectedPage == nil || session.isScanning)

                    Menu("Cambiar tamaño de esta página") {
                        ForEach(PaperSize.allCases) { size in
                            Button(size.displayName) {
                                if let id = session.selectedPageID {
                                    model.changePaperSize(pageID: id, paper: size)
                                }
                            }
                        }
                    }
                    .disabled(session.selectedPage == nil || session.isScanning)

                    Menu("Rotar") {
                        Button("90° a la izquierda") {
                            model.rotateSelected(degrees: -90)
                        }
                        Button("90° a la derecha") {
                            model.rotateSelected(degrees: 90)
                        }
                        Button("180°") {
                            model.rotateSelected(degrees: 180)
                        }
                    }
                    .disabled(session.selectedPage == nil || session.isScanning)

                    Button("Restablecer página") {
                        model.resetSelectedPage()
                    }
                    .disabled(session.selectedPage?.isEdited != true || session.isScanning)

                    Divider()

                    Button("Eliminar página", role: .destructive) {
                        model.deleteSelectedPage()
                    }
                    .disabled(session.selectedPage == nil || session.isScanning)
                } label: {
                    Label("Página", systemImage: "doc.on.doc")
                }

                Button {
                    model.undo()
                } label: {
                    Label("Deshacer", systemImage: "arrow.uturn.backward")
                }
                .disabled(!session.canUndo || session.isScanning)

                Button {
                    model.redo()
                } label: {
                    Label("Rehacer", systemImage: "arrow.uturn.forward")
                }
                .disabled(!session.canRedo || session.isScanning)

                Button {
                    model.requestFinalPreview()
                } label: {
                    Label("Vista final", systemImage: "eye")
                }
                .help("Ver el PDF final")
                .disabled(session.pageCount == 0 || session.isScanning || session.isBatch)

                Button {
                    model.requestSave()
                } label: {
                    Label(session.isBatch ? L10n.t("Guardar todo") : L10n.t("Guardar"), systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.borderedProminent)
                .disabled(session.pageCount == 0 || session.isScanning)
            }
        }
        .navigationTitle(session.navigationTitle)
    }
}

// MARK: - Sidebar de páginas

private struct PageSidebar: View {
    @ObservedObject var session: DocumentSession
    @EnvironmentObject private var model: AppModel
    @State private var draggingID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(session.isBatch ? L10n.t("Documentos") : L10n.t("Páginas"))
                    .font(.headline)
                Text(session.isBatch ? "\(session.documentCount)" : "\(session.pageCount)")
                    .foregroundStyle(.secondary)
                if session.isBatch {
                    Text(L10n.t("· %lld páginas", session.pageCount))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    model.requestScanPage()
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("Escanear página al final")
                .disabled(session.isScanning || !session.canAddPages)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        if session.isBatch {
                            ForEach(Array(session.parts.enumerated()), id: \.element.id) { partIndex, part in
                                if !part.pages.isEmpty {
                                    DocumentGroupHeader(
                                        group: part.group,
                                        title: part.title,
                                        pageCount: part.pageCount,
                                        color: DocumentGroupPalette.color(partIndex),
                                        session: session,
                                        model: model
                                    )
                                    ForEach(Array(part.pages.enumerated()), id: \.element.id) { localIndex, page in
                                        let globalIndex = session.pages.firstIndex(where: { $0.id == page.id }) ?? 0
                                        PageRow(
                                            page: page,
                                            index: globalIndex,
                                            localIndex: localIndex,
                                            isSelected: session.selectedPageID == page.id,
                                            url: session.pageURL(page),
                                            onSelect: { session.selectPage(page.id) },
                                            draggingID: $draggingID,
                                            session: session,
                                            groupID: part.group?.id,
                                            groupColor: DocumentGroupPalette.color(partIndex),
                                            isFirstInGroup: localIndex == 0,
                                            isLastInGroup: localIndex == part.pages.count - 1
                                        )
                                        .id(page.id)
                                    }
                                }
                            }
                        } else {
                            ForEach(Array(session.pages.enumerated()), id: \.element.id) { index, page in
                                PageRow(
                                    page: page,
                                    index: index,
                                    localIndex: index,
                                    isSelected: session.selectedPageID == page.id,
                                    url: session.pageURL(page),
                                    onSelect: { session.selectPage(page.id) },
                                    draggingID: $draggingID,
                                    session: session,
                                    groupID: nil,
                                    groupColor: nil,
                                    isFirstInGroup: index == 0,
                                    isLastInGroup: index == session.pageCount - 1
                                )
                                .id(page.id)
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                }
                .onChange(of: session.selectedPageID) { id in
                    guard let id else { return }
                    withAnimation(.easeInOut(duration: 0.18)) {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }

            Divider()

            VStack(spacing: 8) {
                Button {
                    if let id = session.selectedPageID {
                        model.requestScanPage(insertAfter: id)
                    }
                } label: {
                    Label("Insertar después", systemImage: "text.insert")
                        .frame(maxWidth: .infinity)
                }
                .disabled(session.selectedPage == nil || session.isScanning || !session.canAddPages)

                Button("Insertar con opciones…") {
                    if let id = session.selectedPageID {
                        model.requestScanPageWithOptions(insertAfter: id)
                    }
                }
                .buttonStyle(.link)
                .font(.caption)
                .disabled(session.selectedPage == nil || session.isScanning || !session.canAddPages)

                Divider()
                    .padding(.vertical, 2)

                Button {
                    model.requestScanPage()
                } label: {
                    Label("Añadir al final", systemImage: "plus.rectangle.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .disabled(session.isScanning || !session.canAddPages)

                Button("Añadir con opciones…") {
                    model.requestScanPageWithOptions()
                }
                .buttonStyle(.link)
                .font(.caption)
                .disabled(session.isScanning || !session.canAddPages)

                Button(session.isBatch ? L10n.t("Añadir páginas y dividir…") : L10n.t("Escanear y dividir…")) {
                    model.requestSplitScan()
                }
                .buttonStyle(.link)
                .font(.caption)
                .disabled(session.isScanning || !session.canAddPages)
            }
            .controlSize(.small)
            .padding(10)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
    }
}

private struct DocumentGroupHeader: View {
    var group: ScanGroup?
    var title: String
    var pageCount: Int
    var color: Color
    var session: DocumentSession
    var model: AppModel

    var body: some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 7, height: 16)
            Text(title)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
            Text(pageCount == 1 ? L10n.t("1 página") : L10n.t("%lld páginas", pageCount))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            if let group {
                Menu {
                    Button("Renombrar…") {
                        rename(group)
                    }
                    Divider()
                    Button("Eliminar documento…", role: .destructive) {
                        delete(group)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
        .padding(.bottom, 1)
    }

    @MainActor
    private func rename(_ group: ScanGroup) {
        let alert = NSAlert()
        alert.messageText = L10n.t("Renombrar documento")
        alert.informativeText = L10n.t("Este nombre se usará para el archivo al guardar el lote.")
        alert.addButton(withTitle: L10n.t("Guardar"))
        alert.addButton(withTitle: L10n.t("Cancelar"))
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        field.stringValue = group.title
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        session.renameGroup(group.id, title: field.stringValue)
    }

    @MainActor
    private func delete(_ group: ScanGroup) {
        guard model.confirm(
            title: L10n.t("Eliminar documento"),
            message: L10n.t("Se eliminarán sus %lld páginas del lote. Podrás deshacerlo mientras el borrador esté abierto.", pageCount),
            confirmTitle: L10n.t("Eliminar")
        ) else { return }
        session.deleteGroup(group.id)
    }
}

private struct PageRow: View {
    var page: ScanPage
    var index: Int
    var localIndex: Int
    var isSelected: Bool
    var url: URL?
    var onSelect: () -> Void
    @Binding var draggingID: UUID?
    @ObservedObject var session: DocumentSession
    var groupID: UUID?
    var groupColor: Color?
    var isFirstInGroup: Bool
    var isLastInGroup: Bool

    private var accent: Color { groupColor ?? .accentColor }

    var body: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .topLeading) {
                PageThumbnailImage(url: url, size: CGSize(width: 78, height: 102))
                Text("\(localIndex + 1)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(accent, in: Capsule())
                    .padding(4)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.t("Página %lld", localIndex + 1))
                    .font(.callout.weight(.medium))
                Text(page.displayPaperShortName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if page.isEdited {
                    Text("Editada")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
                if page.ocrState == .failed {
                    Text("OCR fallido")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "line.3.horizontal")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? accent.opacity(0.16) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isSelected ? accent.opacity(0.55) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .onDrag {
            draggingID = page.id
            return NSItemProvider(object: page.id.uuidString as NSString)
        }
        .onDrop(
            of: [UTType.text],
            delegate: PageDropDelegate(
                targetIndex: index,
                draggingID: $draggingID,
                session: session,
                allowedGroupID: groupID
            )
        )
        .contextMenu {
            Button("Mover al principio") {
                session.movePage(page.id, to: 0)
            }
            .disabled(isFirstInGroup)
            Button("Mover arriba") {
                session.movePage(page.id, to: index - 1)
            }
            .disabled(isFirstInGroup)
            Button("Mover abajo") {
                session.movePage(page.id, to: index + 1)
            }
            .disabled(isLastInGroup)
            Button("Mover al final") {
                session.movePage(page.id, to: session.pageCount - 1)
            }
            .disabled(isLastInGroup)
            Divider()
            Button("Reemplazar…") {
                AppModel.shared.replacePage(page.id)
            }
            Button("Recortar…") {
                AppModel.shared.activeSheet = .crop(page.id)
            }
            Menu("Cambiar tamaño") {
                ForEach(PaperSize.allCases) { size in
                    Button(size.displayName) {
                        AppModel.shared.changePaperSize(pageID: page.id, paper: size)
                    }
                }
            }
            Divider()
            Button("Eliminar…", role: .destructive) {
                AppModel.shared.deletePage(page.id)
            }
        }
    }
}

private struct PageDropDelegate: DropDelegate {
    var targetIndex: Int
    @Binding var draggingID: UUID?
    var session: DocumentSession
    var allowedGroupID: UUID?

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard let id = draggingID else { return false }
        if let allowedGroupID,
           let page = session.pages.first(where: { $0.id == id }),
           page.groupID != allowedGroupID {
            draggingID = nil
            return false
        }
        session.movePage(id, to: targetIndex)
        draggingID = nil
        return true
    }
}

// MARK: - Lienzo

private struct PageCanvas: View {
    @ObservedObject var session: DocumentSession
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)

            if let page = session.selectedPage, let url = session.pageURL(page) {
                PDFKitView(url: url)
                    .padding(18)
            } else {
                EmptyStateView(
                    icon: "doc.viewfinder",
                    title: L10n.t("Todavía no hay páginas"),
                    message: L10n.t("Pulsa Escanear para añadir la primera hoja.")
                )
            }

            if session.isScanning {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text(session.scanProgress ?? "Procesando la página…")
                        .font(.callout.weight(.medium))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 280)
                }
                .padding(24)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                .shadow(radius: 16, y: 6)
            }

            if session.pageCount == 0 {
                VStack {
                    Spacer()
                    Button {
                        model.requestScanPage()
                    } label: {
                        Label("Escanear primera página", systemImage: "scanner")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.bottom, 34)
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if let page = session.selectedPage {
                HStack(spacing: 8) {
                    Text(session.currentLocationTitle)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(page.displayPaperShortName)
                    if page.isEdited {
                        Text("Editada")
                            .foregroundStyle(.orange)
                    }
                }
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.regularMaterial, in: Capsule())
                .padding(16)
            }
        }
    }
}

// MARK: - Inspector

private struct PageInspector: View {
    @ObservedObject var session: DocumentSession
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let page = session.selectedPage {
                    pageHeader(page)
                    pageInfo(page)
                    Divider()
                    pageActions(page)
                } else {
                    documentInfo
                }
            }
            .padding(16)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    private func pageHeader(_ page: ScanPage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(session.currentLocationTitle)
                    .font(.title3.weight(.semibold))
                Spacer()
                if page.isEdited {
                    Text("Editada")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }
            Text(session.isBatch
                ? L10n.t("%lld documentos · %lld páginas en el lote", session.documentCount, session.pageCount)
                : L10n.t("%lld páginas en el documento", session.pageCount))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func pageInfo(_ page: ScanPage) -> some View {
        VStack(spacing: 8) {
            InfoRow(label: L10n.t("Papel"), value: page.displayPaperName)
            InfoRow(label: L10n.t("Resolución"), value: L10n.t("%lld ppp", page.dpi))
            InfoRow(label: L10n.t("Formato"), value: session.profile.format.displayName)
            InfoRow(label: L10n.t("OCR"), value: ocrText(page.ocrState))
            if let url = session.pageURL(page), let size = PDFService.pageSize(of: url) {
                InfoRow(label: L10n.t("Tamaño"), value: dimensions(size))
            }
            InfoRow(label: L10n.t("Peso"), value: ByteCountFormatter.string(fromByteCount: session.fileSize(of: page), countStyle: .file))
        }
    }

    private func pageActions(_ page: ScanPage) -> some View {
        VStack(spacing: 9) {
            Button {
                model.replacePage(page.id)
            } label: {
                Label("Reemplazar página", systemImage: "arrow.triangle.2.circlepath")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(session.isScanning)

            Menu {
                ForEach(PaperSize.allCases) { size in
                    Button(size.displayName) {
                        model.changePaperSize(pageID: page.id, paper: size)
                    }
                }
            } label: {
                Label("Cambiar tamaño", systemImage: "aspectratio")
                    .frame(maxWidth: .infinity)
            }
            .disabled(session.isScanning)

            Button {
                model.activeSheet = .crop(page.id)
            } label: {
                Label("Recortar página", systemImage: "crop")
                    .frame(maxWidth: .infinity)
            }
            .disabled(session.isScanning)

            HStack(spacing: 8) {
                Button {
                    model.rotateSelected(degrees: -90)
                } label: {
                    Label("Izquierda", systemImage: "rotate.left")
                        .frame(maxWidth: .infinity)
                }
                Button {
                    model.rotateSelected(degrees: 90)
                } label: {
                    Label("Derecha", systemImage: "rotate.right")
                        .frame(maxWidth: .infinity)
                }
            }
            .disabled(session.isScanning)

            if page.isEdited {
                Button {
                    model.resetSelectedPage()
                } label: {
                    Label("Restablecer página", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .disabled(session.isScanning)
            }

            HStack(spacing: 8) {
                Button {
                    model.moveSelected(by: -1)
                } label: {
                    Label("Subir", systemImage: "arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .disabled((session.currentPageInPart ?? 1) <= 1)

                Button {
                    model.moveSelected(by: 1)
                } label: {
                    Label("Bajar", systemImage: "arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .disabled((session.currentPageInPart ?? 1) >= (session.currentPart?.pageCount ?? 1))
            }

            Divider()

            if session.isBatch {
                Button {
                    model.requestSave()
                } label: {
                    Label("Guardar todo", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(session.pageCount == 0 || session.isScanning)
            }

            Button(role: .destructive) {
                model.deleteSelectedPage()
            } label: {
                Label("Eliminar página", systemImage: "trash")
                    .frame(maxWidth: .infinity)
            }
            .disabled(session.isScanning)
        }
        .controlSize(.regular)
    }

    private var documentInfo: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(session.isBatch ? L10n.t("Lote") : L10n.t("Documento"))
                .font(.title3.weight(.semibold))
            ProfileBadge(profile: session.profile)
            if session.isBatch {
                InfoRow(label: L10n.t("Documentos"), value: "\(session.documentCount)")
            }
            InfoRow(label: L10n.t("Páginas"), value: "\(session.pageCount)")
            InfoRow(label: L10n.t("Tamaño"), value: ByteCountFormatter.string(fromByteCount: session.draftSize, countStyle: .file))
            InfoRow(label: L10n.t("Creado"), value: session.document.createdAt.formatted(date: .abbreviated, time: .shortened))

            Divider()

            Button {
                model.requestFinalPreview()
            } label: {
                Label("Ver PDF final", systemImage: "eye")
                    .frame(maxWidth: .infinity)
            }
            .disabled(session.pageCount == 0 || session.isBatch)

            Button {
                model.requestSave()
            } label: {
                Label(session.isBatch ? L10n.t("Guardar todo") : L10n.t("Guardar documento"), systemImage: "square.and.arrow.down")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(session.pageCount == 0)

            Text(L10n.t("Los cambios se guardan automáticamente como borrador. Nada se escribe en la carpeta de escaneos hasta que pulses Guardar."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ocrText(_ state: OCRState) -> String {
        guard session.profile.format.usesOCR else { return L10n.t("No") }
        switch state {
        case .none, .pending: return L10n.t("Al guardar")
        case .done: return L10n.t("Sí (se rehará al guardar)")
        case .failed: return L10n.t("Falló; se reintentará al guardar")
        }
    }

    private func dimensions(_ size: CGSize) -> String {
        let width = Int(round(size.width * 25.4 / 72.0))
        let height = Int(round(size.height * 25.4 / 72.0))
        return L10n.t("%lld × %lld mm", width, height)
    }
}
