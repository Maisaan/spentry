import Foundation

public struct BankSmsInboxEntry: Codable, Equatable, Sendable {
  public let id: String
  public let message: String
  public let receivedAt: EpochMs

  public init(id: String, message: String, receivedAt: EpochMs) {
    self.id = id
    self.message = message
    self.receivedAt = receivedAt
  }

  private enum CodingKeys: String, CodingKey {
    case id, message
    case receivedAt = "receivedAtMs"
  }
}

public struct BankSmsInboxStore: Sendable {
  public static let writingProtection: Data.WritingOptions = .completeFileProtectionUntilFirstUserAuthentication

  private let folder: JsonFileFolder<BankSmsInboxEntry>

  public init(applicationSupportDirectory: URL = .applicationSupportDirectory) {
    folder = JsonFileFolder(name: "BankSmsInbox", in: applicationSupportDirectory)
  }

  @discardableResult
  public func append(message: String, receivedAt: EpochMs = roundedNowMs()) throws -> BankSmsInboxEntry {
    let entry = BankSmsInboxEntry(id: timestampedEntryId(atMs: receivedAt), message: message, receivedAt: receivedAt)
    try folder.write(entry, id: entry.id, protection: Self.writingProtection)
    return entry
  }

  public func entries() throws -> [BankSmsInboxEntry] {
    try folder.entries()
  }

  public func removeEntry(id: String) throws {
    try folder.remove(id: id)
  }
}
