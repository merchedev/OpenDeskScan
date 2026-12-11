import Foundation
import Combine

enum ScannerConnection: String, CaseIterable, Identifiable {
    case usb
    case wifi

    var id: String { rawValue }

    var title: String {
        switch self {
        case .usb: return "USB"
        case .wifi: return "WiFi"
        }
    }

    var detail: String {
        switch self {
        case .usb:
            return L10n.t("El cable USB va del Mac a la impresora. Es la conexión más rápida y fiable.")
        case .wifi:
            return L10n.t("El Mac y la impresora deben estar en la misma red local. El escaneo puede tardar algo más que por USB.")
        }
    }

    var systemImage: String {
        switch self {
        case .usb: return "cable.connector"
        case .wifi: return "wifi"
        }
    }
}

@MainActor
final class ScannerSettings: ObservableObject {
    static let shared = ScannerSettings()

    @Published var connection: ScannerConnection {
        didSet { defaults.set(connection.rawValue, forKey: Keys.connection) }
    }

    @Published var ipAddress: String {
        didSet { defaults.set(ipAddress, forKey: Keys.ipAddress) }
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let connection = "scannerConnection"
        static let ipAddress = "scannerIPAddress"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let storedConnection = defaults.string(forKey: Keys.connection) ?? ScannerConnection.usb.rawValue
        connection = ScannerConnection(rawValue: storedConnection) ?? .usb

        let storedIP = defaults.string(forKey: Keys.ipAddress) ?? ""
        let printerIP = defaults.string(forKey: "lastPrinterIP") ?? ""
        ipAddress = storedIP.isEmpty ? printerIP : storedIP
    }

    var trimmedIP: String {
        ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// URI que entiende el backend hpaio de HPLIP para escanear por red.
    /// Solo se construye con una IPv4 válida para no inyectar parámetros
    /// adicionales en el URI de HPLIP.
    var deviceURI: String? {
        guard connection == .wifi, Self.isValidIPv4(trimmedIP) else { return nil }
        return "hpaio:/net/Deskjet_F4500_series?ip=\(trimmedIP)"
    }

    var summary: String {
        switch connection {
        case .usb:
            return "USB"
        case .wifi:
            return trimmedIP.isEmpty ? L10n.t("WiFi sin IP") : L10n.t("WiFi · %@", trimmedIP)
        }
    }

    static func isValidIPv4(_ value: String) -> Bool {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            guard !part.isEmpty,
                  part.count <= 3,
                  let number = Int(part),
                  (0...255).contains(number) else {
                return false
            }
            return part.allSatisfy { $0.isNumber }
        }
    }
}
