import SwiftUI
import AppKit

struct ScannerSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = ScannerSettings.shared

    @State private var isBusy = false
    @State private var statusText = ""
    @State private var errorMessage: String?
    @State private var successMessage: String?

    private var trimmedIP: String {
        settings.ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasValidIP: Bool {
        ScannerSettings.isValidIPv4(trimmedIP)
    }

    private var canTest: Bool {
        switch settings.connection {
        case .usb:
            return true
        case .wifi:
            return hasValidIP
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Conexión del escáner")
                        .font(.title2.weight(.semibold))
                    Text("Elige cómo se comunica la app con el escáner de la F4580. La impresión se configura aparte.")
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

            GroupBox("Conexión") {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Conexión", selection: $settings.connection) {
                        ForEach(ScannerConnection.allCases) { connection in
                            Text(connection.title).tag(connection)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 220)

                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: settings.connection.systemImage)
                            .foregroundStyle(.tint)
                            .frame(width: 18)
                        Text(settings.connection.detail)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if settings.connection == .wifi {
                        Divider()

                        HStack {
                            Text("IP")
                                .foregroundStyle(.secondary)
                                .frame(width: 70, alignment: .leading)
                            TextField("192.168.1.100", text: $settings.ipAddress)
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 220)
                            Button("Usar IP de impresión") {
                                if let ip = UserDefaults.standard.string(forKey: "lastPrinterIP"), !ip.isEmpty {
                                    settings.ipAddress = ip
                                }
                            }
                            .buttonStyle(.link)
                            .font(.caption)
                        }

                        if !trimmedIP.isEmpty && !hasValidIP {
                            Label("La IP no tiene un formato válido.", systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }

                        Text("Puedes consultar la IP en el informe de red de la impresora o en la ventana Añadir impresora por IP.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            GroupBox("Comprobación") {
                VStack(alignment: .leading, spacing: 10) {
                    Text("La prueba escanea una página pequeña en gris a 75 ppp y la descarta. La impresora debe estar encendida.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button {
                            Task { await testConnection() }
                        } label: {
                            Label("Probar escaneo", systemImage: "checkmark.circle")
                        }
                        .disabled(isBusy || !canTest)

                        if isBusy {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }

                    if let successMessage {
                        Label(successMessage, systemImage: "checkmark.circle.fill")
                            .font(.callout)
                            .foregroundStyle(.green)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .font(.callout)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !statusText.isEmpty {
                        Text(statusText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            if settings.connection == .wifi {
                HStack(spacing: 8) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.caption)
                    Text("El escaneo WiFi usa HPLIP y SNMP. Si la red aísla a los clientes o la impresora está en otra WiFi, la prueba fallará aunque la impresión funcione.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            HStack {
                Text("El ajuste se guarda automáticamente.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Cerrar") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(minWidth: 560, minHeight: 480)
    }

    private func testConnection() async {
        isBusy = true
        statusText = L10n.t("Abriendo el escáner y escaneando una prueba…")
        errorMessage = nil
        successMessage = nil
        do {
            let message = try await ScannerService().testConnection(
                connection: settings.connection,
                ipAddress: settings.ipAddress
            )
            successMessage = message
        } catch {
            errorMessage = error.localizedDescription
        }
        statusText = ""
        isBusy = false
    }
}
