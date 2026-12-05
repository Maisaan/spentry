import Foundation
import os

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
      to: try fileURL(for: reply.id),
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    )
  }

  /// A file that can't be decoded is logged and left in place, so it doesn't block the replies after it.
  static func entries() throws -> [TransferReply] {
    try FileManager.default
      .contentsOfDirectory(at: try directory(), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
      .filter { $0.pathExtension == "json" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
      .compactMap { file in
        let data = try Data(contentsOf: file)
        do {
          return try JSONDecoder().decode(TransferReply.self, from: data)
        } catch {
          Logger(subsystem: "com.maisaan.spentry", category: "TransferReplies")
            .error("Skipped unreadable \(file.lastPathComponent, privacy: .public): \(error, privacy: .public)")
          return nil
        }
      }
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
}
