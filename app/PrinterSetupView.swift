import SwiftUI
import AppKit

struct PrinterSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lastPrinterIP") private var lastPrinterIP = ""

    @StateObject private var service = PrinterService()
    @State private var printers: [ConfigurablePrinter] = []
    @State private var selectedURI = ""
    @State private var networks: [WiFiNetworkInfo] = []
    @State private var selectedNetworkID = ""
    @State private var ssid = ""
    @State private var password = ""
    @State private var deviceMAC = ""
    @State private var isBusy = false
    @State private var statusText = ""
    @State private var errorMessage: String?
    @State private var result: WiFiSetupResult?
    @State private var didLoad = false

    private var selectedPrinter: ConfigurablePrinter? {
        printers.first { $0.uri == selectedURI }
    }

    private var selectedNetwork: WiFiNetworkInfo? {
        networks.first { $0.id == selectedNetworkID }
    }

    private var isLikely5GHz: Bool {
        let value = ssid.lowercased()
        return value.contains("5g") || value.contains("5ghz")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Configurar impresora WiFi")
                        .font(.title2.weight(.semibold))
                    Text("La impresora debe estar conectada por USB durante esta configuración. Al terminar, desconecta el USB y añádela en Ajustes del Sistema > Impresoras y escáneres.")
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

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    printerSection
                    networkSection
                    credentialsSection
                    if let result {
                        resultSection(result)
                    }
                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .font(.callout)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 2)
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

            Divider()

            HStack {
                Text("No se guardan contraseñas en la app.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Cerrar") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(minWidth: 620, minHeight: 620)
        .task {
            guard !didLoad else { return }
            didLoad = true
            await loadPrinters()
        }
    }

    private var printerSection: some View {
        GroupBox("Impresora por USB") {
            VStack(alignment: .leading, spacing: 10) {
                if printers.isEmpty {
                    if isBusy {
                        Text("Buscando impresoras HP por USB…")
                            .foregroundStyle(.secondary)
                    } else {
                        Label("No se ha encontrado ninguna impresora HP. Comprueba el cable USB y que esté encendida.", systemImage: "printer")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Picker("Impresora", selection: $selectedURI) {
                        ForEach(printers) { printer in
                            Text(printer.model.isEmpty ? printer.uri : printer.model)
                                .tag(printer.uri)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 480, alignment: .leading)
                    .onChange(of: selectedURI) { _ in
                        networks = []
                        selectedNetworkID = ""
                        deviceMAC = ""
                        result = nil
                        errorMessage = nil
                    }

                    if let printer = selectedPrinter {
                        HStack(spacing: 8) {
                            Image(systemName: printer.supported ? "checkmark.circle.fill" : "xmark.circle")
                                .foregroundStyle(printer.supported ? .green : .orange)
                            Text(printer.supported
                                 ? "Compatible con configuración WiFi por USB."
                                 : "Este modelo no usa el protocolo WiFi por USB de esta herramienta.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(printer.uri)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.tertiary)
                            .textSelection(.enabled)

                        HStack(spacing: 8) {
                            if deviceMAC.isEmpty {
                                Button("Leer MAC de la impresora") {
                                    Task { await readDeviceInfo() }
                                }
                                .buttonStyle(.link)
                                .font(.caption)
                                .disabled(isBusy)
                            } else {
                                Text(L10n.t("MAC WiFi: %@", deviceMAC))
                                    .font(.caption.monospaced())
                                    .textSelection(.enabled)
                                Button("Copiar MAC") {
                                    NSPasteboard.general.clearContents()
                                    NSPasteboard.general.setString(deviceMAC, forType: .string)
                                }
                                .buttonStyle(.link)
                                .font(.caption)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private var networkSection: some View {
        GroupBox("Red WiFi") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Button {
                        Task { await scanNetworks() }
                    } label: {
                        Label("Buscar redes WiFi", systemImage: "wifi")
                    }
                    .disabled(isBusy || selectedPrinter?.supported != true)

                    if !networks.isEmpty {
                        Text(L10n.t("%lld redes encontradas", networks.count))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Picker("Red WiFi", selection: $selectedNetworkID) {
                    Text("Escribir SSID manualmente").tag("")
                    ForEach(networks) { network in
                        Text(network.displayName).tag(network.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 480, alignment: .leading)
                .onChange(of: selectedNetworkID) { id in
                    if let network = networks.first(where: { $0.id == id }) {
                        ssid = network.ssid
                    }
                }

                if let network = selectedNetwork {
                    HStack(spacing: 12) {
                        Text(L10n.t("Seguridad: %@", network.security == "None" ? L10n.t("abierta") : network.security))
                        Text(L10n.t("Canal %lld", network.channel))
                        Text(L10n.t("%lld dBm", network.dbm))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Text("La F4580 solo admite redes de 2,4 GHz. No elijas una red terminada en 5G.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private var credentialsSection: some View {
        GroupBox("Credenciales") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Red")
                        .foregroundStyle(.secondary)
                        .frame(width: 90, alignment: .leading)
                    TextField("Nombre de la red (SSID)", text: $ssid)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 360)
                }

                HStack {
                    Text("Contraseña")
                        .foregroundStyle(.secondary)
                        .frame(width: 90, alignment: .leading)
                    SecureField("Contraseña WiFi", text: $password)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 360)
                        .onSubmit {
                            Task { await connectPrinter() }
                        }
                }

                if isLikely5GHz {
                    Label("Esa red parece de 5 GHz. La F4580 no puede conectarse a 5 GHz.", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                HStack {
                    Spacer()
                    Button {
                        Task { await connectPrinter() }
                    } label: {
                        Label("Conectar impresora", systemImage: "wifi")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isBusy || selectedPrinter?.supported != true || ssid.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private func resultSection(_ result: WiFiSetupResult) -> some View {
        GroupBox("Resultado") {
            VStack(alignment: .leading, spacing: 10) {
                Label(
                    result.connected
                        ? L10n.t("Impresora conectada a %@", result.ssid)
                        : result.associated
                            ? L10n.t("Impresora asociada, pero sin IP válida")
                            : L10n.t("Configuración enviada, esperando conexión"),
                    systemImage: result.connected ? "checkmark.circle.fill" : result.associated ? "exclamationmark.triangle.fill" : "clock"
                )
                .font(.headline)
                .foregroundStyle(result.connected ? .green : .orange)

                if result.connected && !result.ip.isEmpty {
                    HStack {
                        Text(L10n.t("IP: %@", result.ip))
                            .font(.callout.monospaced())
                            .textSelection(.enabled)
                        Button("Copiar IP") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(result.ip, forType: .string)
                        }
                        .buttonStyle(.link)
                    }
                    Text(L10n.t("Desconecta el cable USB. Después añade la impresora en Ajustes del Sistema > Impresoras y escáneres, normalmente aparecerá por Bonjour o podrás añadirla con la IP %@.", result.ip))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if result.associated {
                    if !result.ip.isEmpty {
                        Text(L10n.t("IP asignada: %@ · modo %@", result.ip, result.addressMode))
                            .font(.callout.monospaced())
                            .textSelection(.enabled)
                    }
                    Text(L10n.t("La impresora se ha asociado a la red, pero no ha recibido una IP DHCP válida. Revisa el DHCP y el aislamiento de clientes de la red de 2,4 GHz."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Para usarla desde este Mac, el Mac y la impresora deben estar en la misma red. Si la impresora está en otra WiFi, conéctate a esa WiFi desde el Mac o cambia la impresora a la red del Mac.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(L10n.t("La impresora aún no ha obtenido una IP. Espera un minuto, pulsa el botón Scan del panel dos segundos para imprimir el informe de red y comprueba el estado."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack {
                    Button("Comprobar de nuevo") {
                        Task { await checkStatus() }
                    }
                    .buttonStyle(.link)
                    .disabled(isBusy)

                    Button("Abrir ajustes de impresión") {
                        openPrintSettings()
                    }
                    .buttonStyle(.link)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(4)
        }
    }

    private func loadPrinters() async {
        isBusy = true
        statusText = L10n.t("Buscando impresoras HP por USB…")
        errorMessage = nil
        do {
            let detected = try await service.listPrinters()
            printers = detected
            if let preferred = detected.first(where: { $0.supported }) ?? detected.first {
                selectedURI = preferred.uri
            }
            if detected.isEmpty {
                errorMessage = L10n.t("No se encontró ninguna impresora HP por USB. Comprueba el cable y vuelve a abrir esta ventana.")
            } else if !detected.contains(where: { $0.supported }) {
                errorMessage = L10n.t("La impresora detectada no usa el protocolo WiFi por USB de esta herramienta.")
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isBusy = false
        statusText = ""
    }

    private func readDeviceInfo() async {
        guard let printer = selectedPrinter, printer.supported else { return }
        isBusy = true
        statusText = L10n.t("Leyendo la MAC de la impresora…")
        errorMessage = nil
        do {
            let current = try await service.status(deviceURI: printer.uri)
            deviceMAC = current.mac
            if !current.ip.isEmpty { lastPrinterIP = current.ip }
            statusText = current.mac.isEmpty
                ? L10n.t("No se ha podido leer la MAC.")
                : L10n.t("MAC WiFi: %@", current.mac)
        } catch {
            errorMessage = error.localizedDescription
            statusText = ""
        }
        isBusy = false
    }

    private func scanNetworks() async {
        guard let printer = selectedPrinter, printer.supported else { return }
        isBusy = true
        statusText = L10n.t("Escaneando redes WiFi. Puede tardar unos segundos…")
        errorMessage = nil
        result = nil
        do {
            let scan = try await service.scanNetworks(deviceURI: printer.uri)
            networks = scan.networks
            deviceMAC = scan.mac
            selectedNetworkID = ""
            statusText = networks.isEmpty ? L10n.t("No se encontraron redes.") : L10n.t("Redes encontradas. Elige una o escribe el SSID.")
        } catch {
            errorMessage = error.localizedDescription
            statusText = ""
        }
        isBusy = false
    }

    private func connectPrinter() async {
        guard let printer = selectedPrinter, printer.supported else { return }
        let trimmedSSID = ssid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSSID.isEmpty, !password.isEmpty else { return }

        isBusy = true
        statusText = L10n.t("Enviando la configuración a la impresora…")
        errorMessage = nil
        result = nil
        do {
            let setup = try await service.connect(deviceURI: printer.uri, ssid: trimmedSSID, password: password)
            result = setup
            if !setup.mac.isEmpty { deviceMAC = setup.mac }
            if !setup.ip.isEmpty { lastPrinterIP = setup.ip }
            password = ""
            statusText = setup.connected
                ? L10n.t("Configuración completada. La impresora ya tiene una IP.")
                : setup.associated
                    ? L10n.t("La impresora se asoció, pero no tiene una IP DHCP válida.")
                    : L10n.t("Configuración enviada. Esperando a que la impresora obtenga una IP.")
        } catch {
            errorMessage = error.localizedDescription
            statusText = ""
        }
        isBusy = false
    }

    private func checkStatus() async {
        guard let printer = selectedPrinter, printer.supported else { return }
        isBusy = true
        statusText = L10n.t("Comprobando la conexión WiFi…")
        errorMessage = nil
        do {
            let current = try await service.status(deviceURI: printer.uri)
            result = current
            if !current.mac.isEmpty { deviceMAC = current.mac }
            if !current.ip.isEmpty { lastPrinterIP = current.ip }
            statusText = current.connected
                ? L10n.t("La impresora tiene IP %@.", current.ip)
                : current.associated
                    ? L10n.t("La impresora está asociada, pero sin IP DHCP válida.")
                    : L10n.t("La impresora todavía no tiene una IP.")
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
