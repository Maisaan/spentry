import CloudKit
import Foundation
import Synchronization

/// Holds the invite someone just opened until the app, past the app lock, asks to join or turns it down.
enum HouseholdInvites {
  private static let pending = Mutex<CKShare.Metadata?>(nil)
  static let received = Broadcast<Void>()

  static func receive(_ metadata: CKShare.Metadata) {
    pending.withLock { $0 = metadata }
    received.send(())
  }

  static func current() -> CKShare.Metadata? {
    pending.withLock { $0 }
  }

  static func clear() {
    pending.withLock { $0 = nil }
  }
}
