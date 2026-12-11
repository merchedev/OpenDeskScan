import SwiftUI
import AppKit

@main
struct OpenDeskScanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        Window("OpenDeskScan", id: "main") {
            RootView()
                .environmentObject(model)
                .frame(minWidth: 1040, minHeight: 680)
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1240, height: 820)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Nuevo documento") {
                    model.requestNewDocument()
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(model.session == nil || model.activeSheet != nil)
            }

            CommandGroup(replacing: .saveItem) {
                Button("Guardar documento…") {
                    model.requestSave()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(model.session == nil || (model.session?.pageCount ?? 0) == 0 || model.activeSheet != nil)
            }

            CommandGroup(replacing: .undoRedo) {
                Button("Deshacer") {
                    model.undo()
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!model.canUndo)

                Button("Rehacer") {
                    model.redo()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!model.canRedo)
            }

            CommandMenu("Impresora") {
                Button("Configurar impresora WiFi…") {
                    model.openPrinterSetup()
                }

                Button("Añadir impresora por IP…") {
                    model.openPrintSetup()
                }

                Divider()

                Button("Abrir ajustes de impresión…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Print-Scan-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }

            CommandMenu("Escáner") {
                Button("Conexión del escáner…") {
                    model.openScannerSetup()
                }
            }

            CommandMenu("Documento") {
                Button("Escanear página") {
                    model.requestScanPage()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(model.activeSheet != nil || model.session == nil || model.session?.isScanning == true || model.session?.canAddPages == false)

                Button("Escanear página con opciones…") {
                    model.requestScanPageWithOptions()
                }
                .disabled(model.activeSheet != nil || model.session == nil || model.session?.isScanning == true || model.session?.canAddPages == false)

                Button("Escanear y dividir…") {
                    model.requestSplitScan()
                }
                .keyboardShortcut("e", modifiers: [.command, .option])
                .disabled(model.activeSheet != nil || model.session?.isScanning == true || model.session?.canAddPages == false)

                Button("Insertar página después de la actual") {
                    if let id = model.session?.selectedPageID {
                        model.requestScanPage(insertAfter: id)
                    }
                }
                .disabled(model.activeSheet != nil || model.session == nil || model.session?.isScanning == true || model.session?.canAddPages == false)

                Button("Insertar página con opciones…") {
                    if let id = model.session?.selectedPageID {
                        model.requestScanPageWithOptions(insertAfter: id)
                    }
                }
                .disabled(model.activeSheet != nil || model.session == nil || model.session?.isScanning == true || model.session?.canAddPages == false)

                Divider()

                Button("Reemplazar página…") {
                    if let id = model.session?.selectedPageID {
                        model.replacePage(id)
                    }
                }
                .disabled(model.activeSheet != nil || model.session?.selectedPage == nil || model.session?.isScanning == true)

                Button("Rotar 90° a la izquierda") {
                    model.rotateSelected(degrees: -90)
                }
                .keyboardShortcut("[", modifiers: [.command, .option])
                .disabled(model.activeSheet != nil || model.session?.selectedPage == nil || model.session?.isScanning == true)

                Button("Rotar 90° a la derecha") {
                    model.rotateSelected(degrees: 90)
                }
                .keyboardShortcut("]", modifiers: [.command, .option])
                .disabled(model.activeSheet != nil || model.session?.selectedPage == nil || model.session?.isScanning == true)

                Button("Recortar página…") {
                    if let id = model.session?.selectedPageID {
                        model.activeSheet = .crop(id)
                    }
                }
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(model.activeSheet != nil || model.session?.selectedPage == nil || model.session?.isScanning == true)

                Divider()

                Button("Mover página arriba") {
                    model.moveSelected(by: -1)
                }
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
                .disabled(model.activeSheet != nil || model.session?.selectedPage == nil || model.session?.isScanning == true)

                Button("Mover página abajo") {
                    model.moveSelected(by: 1)
                }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
                .disabled(model.activeSheet != nil || model.session?.selectedPage == nil || model.session?.isScanning == true)

                Button("Restablecer página") {
                    model.resetSelectedPage()
                }
                .disabled(model.activeSheet != nil || model.session?.selectedPage?.isEdited != true || model.session?.isScanning == true)

                Divider()

                Button("Eliminar página") {
                    model.deleteSelectedPage()
                }
                .keyboardShortcut(.delete, modifiers: [])
                .disabled(model.activeSheet != nil || model.session?.selectedPage == nil || model.session?.isScanning == true)

                Divider()

                Button("Ver PDF final") {
                    model.requestFinalPreview()
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(model.activeSheet != nil || model.session == nil || (model.session?.pageCount ?? 0) == 0 || model.session?.isBatch == true)

                Button("Cerrar documento") {
                    model.closeDocument()
                }
                .disabled(model.activeSheet != nil || model.session == nil)
            }

            CommandGroup(after: .appInfo) {
                Divider()
                Button("Abrir carpeta de escaneos") {
                    model.openScansFolder()
                }
                Button("Cambiar carpeta de escaneos…") {
                    model.chooseScanFolder()
                }
            }
        }
    }
}
