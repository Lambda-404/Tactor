import Foundation
import VPadProtocol

enum ClientIdentity {
    static let keyStore = KeychainIdentityKeyStore(service: "com.tactor.iPadClient", account: "clientIdentity")

    static func current() -> IdentityKey {
        (try? keyStore.loadOrCreateIdentity()) ?? IdentityKey()
    }
}
