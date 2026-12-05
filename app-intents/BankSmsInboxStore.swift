import Foundation

struct BankSmsInboxEntry: Codable {
  let id: String
  let message: String
  let receivedAtMs: Double
}

enum BankSmsInboxStore {
  private static let folder = JsonFileFolder<BankSmsInboxEntry>(name: "BankSmsInbox")

  static func append(message: String) throws -> BankSmsInboxEntry {
    let receivedAtMs = (Date().timeIntervalSince1970 * 1000).rounded()
    let entry = BankSmsInboxEntry(
      id: timestampedEntryId(atMs: receivedAtMs),
      message: message,
      receivedAtMs: receivedAtMs
    )
    try folder.write(entry, id: entry.id, protection: .completeFileProtectionUntilFirstUserAuthentication)
    return entry
  }

  static func entries() throws -> [BankSmsInboxEntry] {
    try folder.entries()
  }

  static func remove(id: String) throws {
    try folder.remove(id: id)
  }
}
