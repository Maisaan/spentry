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
  static func append(_ reply: TransferReply) throws {
    try JSONEncoder().encode(reply).write(
      to: try fileURL(for: reply.id),
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    )
  }

  static func entries() throws -> [TransferReply] {
    let replyFiles = try FileManager.default
      .contentsOfDirectory(at: try directory(), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
      .filter { $0.pathExtension == "json" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
    return try replyFiles.map { try JSONDecoder().decode(TransferReply.self, from: Data(contentsOf: $0)) }
  }

  static func remove(id: String) throws {
    let file = try fileURL(for: id)
    guard FileManager.default.fileExists(atPath: file.path) else { return }
    try FileManager.default.removeItem(at: file)
  }

  private static func fileURL(for id: String) throws -> URL {
    try directory().appendingPathComponent(id).appendingPathExtension("json")
  }

  private static func directory() throws -> URL {
    var replies = try FileManager.default
      .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      .appendingPathComponent("TransferReplies", isDirectory: true)
    if !FileManager.default.fileExists(atPath: replies.path) {
      try FileManager.default.createDirectory(at: replies, withIntermediateDirectories: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try replies.setResourceValues(values)
    }
    return replies
  }
}
