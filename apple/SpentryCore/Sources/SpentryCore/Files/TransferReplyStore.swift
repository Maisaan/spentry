import Foundation

/// The TS `TransferReplyEntry`: `text` is there for `log` replies and missing for `dismiss`.
public struct TransferReplyEntry: Codable, Equatable, Sendable {
  public enum Action: String, Codable, Sendable {
    case log
    case dismiss
  }

  public var id: String
  public let smsMessage: String
  public let action: Action
  public let text: String?

  public init(id: String = timestampedEntryId(atMs: roundedNowMs()), smsMessage: String, action: Action, text: String?) {
    self.id = id
    self.smsMessage = smsMessage
    self.action = action
    self.text = text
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
    guard let folder else { throw CocoaError(.fileNoSuchFile) }
    return folder
  }
}
