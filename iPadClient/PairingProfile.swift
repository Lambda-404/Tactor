import Combine
import Foundation
import VPadProtocol

struct PairedProfile: Codable, Equatable, Sendable {
    var version: Int = 2
    var name: String
    var host: String
    var tcpPort: UInt16 = 8889
    var udpPort: UInt16 = 8888
    var hostIdentityPublicKey: Data?
    var pairingToken: Data?
}

enum PairingDecodeResult: Equatable, Sendable {
    case valid(PairedProfile)
    case expired(macName: String?)
    case invalid
}

@MainActor
final class PairingProfileStore: ObservableObject {
    static let shared = PairingProfileStore()

    @Published private(set) var profile: PairedProfile?

    private static let key = "vpad.pairedProfile"

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(PairedProfile.self, from: data) {
            profile = decoded
        }
    }

    func save(_ profile: PairedProfile) {
        self.profile = profile
        if let data = try? JSONEncoder().encode(profile) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    func clear() {
        profile = nil
        UserDefaults.standard.removeObject(forKey: Self.key)
    }

    /// Validates a vpad://pair URL or JSON payload and distinguishes expired codes from invalid ones.
    nonisolated static func decodeResult(_ string: String) -> PairingDecodeResult {
        if let v2 = PairingPayloadV2.decode(from: string) {
            if v2.isExpired {
                let macName = v2.name.trimmingCharacters(in: .whitespacesAndNewlines)
                return .expired(macName: macName.isEmpty ? nil : macName)
            }
            return .valid(PairedProfile(
                version: v2.version,
                name: v2.name,
                host: v2.host,
                tcpPort: v2.tcpPort,
                udpPort: v2.udpPort,
                hostIdentityPublicKey: v2.hostIdentityPublicKey,
                pairingToken: v2.pairingToken
            ))
        }

        if let url = URL(string: string), url.scheme == "vpad",
           let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            var dict: [String: Any] = [:]
            for item in components.queryItems ?? [] {
                if let value = item.value {
                    dict[item.name] = value
                }
            }
            guard let data = try? JSONSerialization.data(withJSONObject: dict),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return .invalid
            }
            if let host = object["host"] as? String,
               let name = object["name"] as? String,
               !host.isEmpty {
                let tcp = UInt16(object["tcp"] as? String ?? "") ?? 8889
                let udp = UInt16(object["udp"] as? String ?? "") ?? 8888
                return .valid(PairedProfile(version: 1, name: name, host: host, tcpPort: tcp, udpPort: udp))
            }
            return .invalid
        }

        guard let data = string.data(using: .utf8),
              let profile = try? JSONDecoder().decode(PairedProfile.self, from: data),
              !profile.host.isEmpty else {
            return .invalid
        }
        return .valid(profile)
    }

    func decodeResult(_ string: String) -> PairingDecodeResult {
        Self.decodeResult(string)
    }

    /// Accepts vpad://pair URL or the Mac's JSON payload.
    func decode(_ string: String) -> PairedProfile? {
        if case .valid(let profile) = Self.decodeResult(string) {
            return profile
        }
        return nil
    }
}
