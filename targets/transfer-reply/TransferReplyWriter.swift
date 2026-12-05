import Foundation

// Must match TransferReply and TransferReplyStore in modules/transfer-notifications/ios/TransferReplyStore.swift.
enum TransferReplyWriter {
  static let appGroup = "group.com.maisaan.spentry"

  enum Action: String {
    case log
    case dismiss
  }

  static func append(smsMessage: String, action: Action, text: String?) throws {
    let id = "\(Int64((Date().timeIntervalSince1970 * 1000).rounded()))-\(UUID().uuidString)"
    var reply: [String: String] = ["id": id, "smsMessage": smsMessage, "action": action.rawValue]
    reply["text"] = text
    try JSONSerialization.data(withJSONObject: reply).write(
      to: try directory().appendingPathComponent(id).appendingPathExtension("json"),
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    )
  }

  private static func directory() throws -> URL {
    guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else {
      throw CocoaError(.fileNoSuchFile)
    }
    var replies = container.appendingPathComponent("TransferReplies", isDirectory: true)
    try FileManager.default.createDirectory(at: replies, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try replies.setResourceValues(values)
    return replies
  }
}
