import Foundation

enum TransportMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case automatic
    case usb
    case direct

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: return "Automatic (Wi-Fi / USB)"
        case .usb: return "USB Cable"
        case .direct: return "Direct IP Address"
        }
    }

    var detail: String {
        switch self {
        case .automatic:
            return "Finds your Mac automatically over Wi-Fi (Bonjour) or a plugged-in USB-C cable."
        case .usb:
            return "Connects exclusively over a USB-C cable without needing Wi-Fi or an IP address."
        case .direct:
            return "Connect directly to a Mac using its IP address on Ethernet, Wi-Fi, or hotspot."
        }
    }
}

enum ActiveTransportRoute: String, Equatable, Codable, Sendable {
    case usb
    case wifi
    case wiredEthernet
    case directIP
    case unknown

    var shortLabel: String {
        switch self {
        case .usb: return "USB"
        case .wifi: return "Wi-Fi"
        case .wiredEthernet: return "Ethernet"
        case .directIP: return "IP"
        case .unknown: return "Pending"
        }
    }

    var displayName: String {
        switch self {
        case .usb: return "USB Cable"
        case .wifi: return "Wi-Fi"
        case .wiredEthernet: return "Wired Ethernet"
        case .directIP: return "Direct IP"
        case .unknown: return "Not connected"
        }
    }
}
