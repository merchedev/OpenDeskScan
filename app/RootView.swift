import SwiftUI
import AppKit

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showedStartupError = false

    var body: some View {
        ZStack {
            if let session = model.session {
                DocumentView(session: session)
                    .id(session.document.id)
            } else {
                StartView()
            }

            if model.isBusy {
                BusyOverlay(message: model.busyMessage)
            }
        }
        .sheet(item: $model.activeSheet) { sheet in
            sheetView(sheet)
                .environmentObject(model)
        }
        .onAppear {
            guard !showedStartupError else { return }
            showedStartupError = true
            if let error = model.startupError {
                model.startupError = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    model.showError(AppError.message(error))
                }
            }
        }
    }

    @ViewBuilder
    private func sheetView(_ sheet: ActiveSheet) -> some View {
        switch sheet {
        case .profileEditor(let context):
            ProfileEditorView(context: context)

        case .scan(let insertAfter):
            if let session = model.session {
                ScanOptionsView(
                    profile: session.profile,
                    insertAfter: insertAfter,
                    startsDocument: false
                )
            } else {
                missingSessionView
            }

        case .scanStart(let profile):
            ScanOptionsView(
                profile: profile,
                insertAfter: nil,
                startsDocument: true
            )

        case .printerSetup:
            PrinterSetupView()

        case .printSetup:
            PrintSetupView()

        case .scannerSetup:
            ScannerSetupView()

        case .crop(let pageID):
            if let session = model.session {
                CropEditorView(session: session, pageID: pageID)
            } else {
                missingSessionView
            }

        case .replace(let pageID):
            if let session = model.session {
                ReplacePageView(session: session, pageID: pageID)
            } else {
                missingSessionView
            }

        case .saveSummary:
            if let session = model.session {
                SaveSummaryView(session: session)
            } else {
                missingSessionView
            }

        case .finalPreview(let url):
            FinalPreviewView(url: url)

        case .saved(let url):
            SavedView(url: url)

        case .savedBatch(let urls):
            SavedBatchView(urls: urls)

        case .splitScan:
            if let split = model.activeSplit {
                SplitScanView(split: split)
            } else {
                missingSessionView
            }
        }
    }

    private var missingSessionView: some View {
        VStack(spacing: 14) {
            Text("El documento ya no está abierto.")
                .font(.headline)
            Button("Cerrar") {
                model.activeSheet = nil
            }
            .keyboardShortcut(.defaultAction)
        }
        .padding(30)
        .frame(width: 360, height: 180)
    }
}
