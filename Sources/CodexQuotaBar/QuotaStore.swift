import Foundation

final class QuotaStore {
    private(set) var snapshot: QuotaSnapshot?
    private(set) var latestError: String?

    func applySuccess(_ snapshot: QuotaSnapshot) {
        self.snapshot = snapshot
        latestError = nil
    }

    func applyFailure(_ message: String) {
        latestError = message
    }
}
