import Foundation

struct PairingRollbackSnapshot: Equatable, Sendable {
    var previousProfile: PairedProfile?
    var previousTransportMode: TransportMode
    var previousManualHost: String
}

struct PendingPairingAttempt: Equatable, Sendable {
    var attemptID: UInt64
    var candidate: PairedProfile
    var targetMode: TransportMode
    var targetHost: String
    var rollback: PairingRollbackSnapshot
}

/// Manages candidate pairing attempts and rollback snapshots so failed or
/// cancelled replacement pairings never overwrite an existing trusted Mac,
/// and late callbacks from superseded attempts cannot commit stale state.
struct PairingTransactionController: Equatable, Sendable {
    private(set) var currentAttemptID: UInt64 = 0
    private(set) var pendingAttempt: PendingPairingAttempt?

    mutating func begin(
        candidate: PairedProfile,
        currentProfile: PairedProfile?,
        currentMode: TransportMode,
        currentHost: String
    ) -> PendingPairingAttempt {
        currentAttemptID &+= 1
        let isUSB = candidate.host == "usb"
        let targetMode: TransportMode = isUSB ? .usb : .direct
        let targetHost = isUSB ? "" : candidate.host
        let rollback = PairingRollbackSnapshot(
            previousProfile: currentProfile,
            previousTransportMode: currentMode,
            previousManualHost: currentHost
        )
        let attempt = PendingPairingAttempt(
            attemptID: currentAttemptID,
            candidate: candidate,
            targetMode: targetMode,
            targetHost: targetHost,
            rollback: rollback
        )
        pendingAttempt = attempt
        return attempt
    }

    mutating func beginRegularAttempt() -> UInt64 {
        currentAttemptID &+= 1
        pendingAttempt = nil
        return currentAttemptID
    }

    mutating func invalidateCurrentAttempt() {
        currentAttemptID &+= 1
        pendingAttempt = nil
    }

    func shouldAcceptEvent(attemptID: UInt64) -> Bool {
        attemptID == currentAttemptID
    }

    mutating func commitIfMatching(
        attemptID: UInt64,
        hostIdentityPublicKey: Data?
    ) -> PairedProfile? {
        guard attemptID == currentAttemptID,
              let attempt = pendingAttempt,
              attempt.attemptID == attemptID else {
            return nil
        }
        var finalized = attempt.candidate
        if finalized.hostIdentityPublicKey == nil {
            finalized.hostIdentityPublicKey = hostIdentityPublicKey
        }
        finalized.pairingToken = nil
        pendingAttempt = nil
        return finalized
    }

    mutating func rollbackIfMatching(attemptID: UInt64) -> PairingRollbackSnapshot? {
        guard attemptID == currentAttemptID,
              let attempt = pendingAttempt,
              attempt.attemptID == attemptID else {
            return nil
        }
        pendingAttempt = nil
        return attempt.rollback
    }
}
