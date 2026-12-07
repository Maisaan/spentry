import Foundation

/// On disk `action` is "log" or "dismiss", and `text` is there only for "log".
public struct TransferReplyEntry: Codable, Equatable, Sendable {
  public enum Action: Equatable, Sendable {
    case log(text: String)
    case dismiss
  }

  public var id: String
  public let smsMessage: String
  public let action: Action

  public init(id: String = timestampedEntryId(atMs: nowMs()), smsMessage: String, action: Action) {
    self.id = id
    self.smsMessage = smsMessage
    self.action = action
  }

  private enum CodingKeys: String, CodingKey {
    case id, smsMessage, action, text
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    smsMessage = try container.decode(String.self, forKey: .smsMessage)
    switch try container.decode(String.self, forKey: .action) {
    case "log": action = .log(text: try container.decode(String.self, forKey: .text))
    case "dismiss": action = .dismiss
    case let unknown:
      throw DecodingError.dataCorruptedError(forKey: .action, in: container, debugDescription: "Unknown reply action \(unknown).")
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(smsMessage, forKey: .smsMessage)
    switch action {
    case .log(let text):
      try container.encode("log", forKey: .action)
      try container.encode(text, forKey: .text)
    case .dismiss:
      try container.encode("dismiss", forKey: .action)
    }
  }
}

/// Replies to possible-transfer notifications, written by the app and the transfer-reply notification extension.
public struct TransferReplyStore: Sendable {
  // Must match the app's and the transfer-reply extension's entitlements.
  public static let appGroup = "group.com.maisaan.spentry"
  public static let writingProtection: Data.WritingOptions = .completeFileProtectionUntilFirstUserAuthentication

  private let folder: JsonFileFolder<TransferReplyEntry>?

  public init(
    appGroupContainer: URL? = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: TransferReplyStore.appGroup)
  ) {
    folder = appGroupContainer.map { JsonFileFolder(name: "TransferReplies", in: $0) }
  }

  public func append(_ reply: TransferReplyEntry) throws {
    try replies().write(reply, id: reply.id, protection: Self.writingProtection)
  }

  /// A file that can't be decoded is logged and left in place, so it doesn't block the replies after it.
  public func entries() throws -> [TransferReplyEntry] {
    try replies().entries()
  }

  public func removeEntry(id: String) throws {
    try replies().remove(id: id)
  }

  private func replies() throws -> JsonFileFolder<TransferReplyEntry> {
    guard let folder else { throw SpentryError.missingAppGroupContainer }
    return folder
  }
}

extension SpentryError {
  static let missingAppGroupContainer = SpentryError("Spentry's shared app group folder is missing.")
}
