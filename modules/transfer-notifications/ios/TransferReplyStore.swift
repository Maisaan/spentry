import Foundation

struct TransferReply: Codable {
  enum Action: String, Codable {
    case log
    case dismiss
  }

  var id = "\(Int64((Date().timeIntervalSince1970 * 1000).rounded()))-\(UUID().uuidString)"
  let smsMessage: String
  let action: Action
  let text: String?
}

enum TransferReplyStore {
  // Must match app.json ios.entitlements and TransferReplyWriter in targets/transfer-reply, which also writes here.
  private static let appGroup = "group.com.maisaan.spentry"

  static func append(_ reply: TransferReply) throws {
    try JSONEncoder().encode(reply).write(
      to: try sharedDirectory().appendingPathComponent(reply.id).appendingPathExtension("json"),
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    )
  }

  static func entries() throws -> [TransferReply] {
    let replyFiles = try directories()
      .flatMap { try FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) }
      .filter { $0.pathExtension == "json" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
    return try replyFiles.map { try JSONDecoder().decode(TransferReply.self, from: Data(contentsOf: $0)) }
  }

  static func remove(id: String) throws {
    for directory in try directories() {
      let file = directory.appendingPathComponent(id).appendingPathExtension("json")
      if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
    }
  }

  private static func directories() throws -> [URL] {
    let legacy = try legacyDirectory()
    return FileManager.default.fileExists(atPath: legacy.path) ? [try sharedDirectory(), legacy] : [try sharedDirectory()]
  }

  private static func sharedDirectory() throws -> URL {
    guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else {
      throw CocoaError(.fileNoSuchFile)
    }
    var replies = container.appendingPathComponent("TransferReplies", isDirectory: true)
    try FileManager.default.createDirectory(at: replies, withIntermediateDirectories: true)
    // Set on every call: the notification extension may have created the folder without it.
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try replies.setResourceValues(values)
    return replies
  }

  // Replies saved before they moved to the App Group; still read so none are lost.
  private static func legacyDirectory() throws -> URL {
    try FileManager.default
      .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      .appendingPathComponent("TransferReplies", isDirectory: true)
  }
}
