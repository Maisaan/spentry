import Foundation

struct BankSmsInboxEntry: Codable {
  let id: String
  let message: String
  let receivedAtMs: Double
}

enum BankSmsInboxStore {
  static func append(message: String) throws {
    let receivedAtMs = (Date().timeIntervalSince1970 * 1000).rounded()
    let id = "\(Int64(receivedAtMs))-\(UUID().uuidString)"
    let entry = BankSmsInboxEntry(id: id, message: message, receivedAtMs: receivedAtMs)
    try JSONEncoder().encode(entry).write(
      to: try fileURL(for: id),
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    )
  }

  static func entries() throws -> [BankSmsInboxEntry] {
    let entryFiles = try FileManager.default
      .contentsOfDirectory(at: try directory(), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
      .filter { $0.pathExtension == "json" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
    return try entryFiles.map { try JSONDecoder().decode(BankSmsInboxEntry.self, from: Data(contentsOf: $0)) }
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
    var inbox = try FileManager.default
      .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      .appendingPathComponent("BankSmsInbox", isDirectory: true)
    if !FileManager.default.fileExists(atPath: inbox.path) {
      try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
      try inbox.excludeFromBackup()
    }
    return inbox
  }
}
