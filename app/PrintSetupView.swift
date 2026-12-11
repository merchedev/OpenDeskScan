import SwiftUI
import AppKit

struct PrintSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lastPrinterIP") private var ip = ""

    @StateObject private var service = PrintService()
    @State private var queueName = PrintService.defaultQueueName
    @State private var makeDefault = true
    @State private var isBusy = false
    @State private var statusText = ""
    @State private var errorMessage: String?
    @State private var createdQueue: String?
    @State private var portReachable: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Añadir impresora por IP")
                        .font(.title2.weight(.semibold))
                    Text("Crea una cola de impresión usando el driver hpcups compatible incluido en la app.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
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

            Divider()

            GroupBox("Dirección de la impresora") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("IP")
                            .foregroundStyle(.secondary)
                            .frame(width: 80, alignment: .leading)
                        TextField("192.168.1.100", text: $ip)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 260)
                        Button("Probar conexión") {
                            Task { await testConnection() }
                        }
                        .disabled(isBusy || ip.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    if let portReachable {
                        Label(
                            portReachable
                                ? L10n.t("El puerto de impresión 9100 responde.")
                                : L10n.t("No se puede conectar al puerto 9100. Comprueba que el Mac está en la misma red."),
                            systemImage: portReachable ? "checkmark.circle.fill" : "xmark.circle"
                        )
                        .font(.caption)
                        .foregroundStyle(portReachable ? .green : .orange)
                    }

                    Text("La F4580 no usa AirPrint. Se añadirá como socket/IP en el puerto 9100 con el driver hpcups.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            GroupBox("Cola de impresión") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Nombre")
                            .foregroundStyle(.secondary)
                            .frame(width: 80, alignment: .leading)
                        TextField("Nombre de la cola", text: $queueName)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 360)
                    }

                    let effectiveName = PrintService.sanitizedQueueName(queueName)
                    if effectiveName != queueName {
                        Text(L10n.t("La cola se creará como “%@”. CUPS no permite espacios ni ciertos caracteres.", effectiveName))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Toggle("Usar como impresora predeterminada", isOn: $makeDefault)

                    if let createdQueue {
                        Label(L10n.t("Cola creada: %@", createdQueue), systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.callout)

                        HStack {
                            Button("Imprimir página de prueba") {
                                Task { await printTest(queue: createdQueue) }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(isBusy)

                            Button("Abrir ajustes de impresión") {
                                openPrintSettings()
                            }
                            .buttonStyle(.link)
                        }
                    } else {
                        HStack {
                            Spacer()
                            Button("Añadir impresora al Mac") {
                                Task { await addPrinter() }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(isBusy || ip.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            if isBusy {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(statusText.isEmpty ? "Trabajando…" : statusText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else if !statusText.isEmpty {
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            HStack {
                Text("El Mac y la impresora deben estar en la misma red. Si la IP cambia, vuelve a ejecutar esta ventana.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Cerrar") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(minWidth: 620, minHeight: 560)
    }

    private func testConnection() async {
        let value = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        isBusy = true
        statusText = L10n.t("Comprobando la impresora…")
        errorMessage = nil
        portReachable = nil
        do {
            portReachable = try await service.testPort(ip: value)
            statusText = portReachable == true ? L10n.t("Impresora accesible.") : ""
            if portReachable == false {
                errorMessage = L10n.t("La IP no responde en el puerto 9100. Comprueba la red y que la impresora esté encendida.")
            }
        } catch {
            errorMessage = error.localizedDescription
            statusText = ""
        }
        isBusy = false
    }

    private func addPrinter() async {
        let value = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        isBusy = true
        statusText = L10n.t("Creando la cola de impresión…")
        errorMessage = nil
        do {
            let name = try await service.addPrinter(ip: value, name: queueName, makeDefault: makeDefault)
            createdQueue = name
            queueName = name
            statusText = L10n.t("Impresora añadida al Mac.")
            portReachable = true
        } catch {
            errorMessage = error.localizedDescription
            statusText = ""
        }
        isBusy = false
    }

    private func printTest(queue: String) async {
        isBusy = true
        statusText = L10n.t("Enviando la página de prueba…")
        errorMessage = nil
        do {
            try await service.printTest(queue: queue)
            statusText = L10n.t("Página de prueba enviada. Comprueba la impresora.")
        } catch {
            errorMessage = error.localizedDescription
            statusText = ""
        }
        isBusy = false
    }

    private func openPrintSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Print-Scan-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
