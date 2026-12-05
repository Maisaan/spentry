import CloudKit
import Foundation

/// Holds the invite someone just opened until JS, past the app lock, asks to join or turns it down.
enum HouseholdInvites {
  private static let lock = NSLock()
  private static var pending: CKShare.Metadata?
  static var onReceive: (() -> Void)?

  static func receive(_ metadata: CKShare.Metadata) {
    lock.lock()
    pending = metadata
    lock.unlock()
    onReceive?()
  }

  static func current() -> CKShare.Metadata? {
    lock.lock()
    defer { lock.unlock() }
    return pending
  }

  static func clear() {
    lock.lock()
    pending = nil
    lock.unlock()
  }
}
