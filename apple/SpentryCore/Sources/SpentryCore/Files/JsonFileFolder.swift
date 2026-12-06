import Foundation
import os

/// Starts with the time, so entry files sort oldest first.
public func timestampedEntryId(atMs ms: EpochMs) -> String {
  "\(ms)-\(UUID().uuidString)"
}

/// The current time in whole milliseconds, rounded to nearest like the ids and times these files have always had.
public func roundedNowMs() -> EpochMs {
  EpochMs((Date().timeIntervalSince1970 * 1000).rounded())
}

/// A folder, under Application Support unless told otherwise, kept out of iCloud and computer backups,
/// holding one JSON file per entry.
public struct JsonFileFolder<Entry: Codable>: Sendable {
  public let name: String
  public let parentDirectory: URL

  public init(name: String, in parentDirectory: URL = .applicationSupportDirectory) {
    self.name = name
    self.parentDirectory = parentDirectory
  }

  public func write(_ entry: Entry, id: String, protection: Data.WritingOptions) throws {
    try JSONEncoder().encode(entry).write(to: try fileURL(for: id), options: [.atomic, protection])
  }

  /// A file that can't be decoded is logged and left in place, so it doesn't block the entries after it.
  public func entries() throws -> [Entry] {
    try files().compactMap { file in
      let data = try Data(contentsOf: file)
      do {
        return try JSONDecoder().decode(Entry.self, from: data)
      } catch {
        Logger(subsystem: "com.maisaan.spentry", category: name)
          .error("Skipped unreadable \(file.lastPathComponent, privacy: .public): \(error, privacy: .public)")
        return nil
      }
    }
  }

  public func entry(id: String) throws -> Entry? {
    let file = try fileURL(for: id)
    guard FileManager.default.fileExists(atPath: file.path) else { return nil }
    return try JSONDecoder().decode(Entry.self, from: Data(contentsOf: file))
  }

  public func removeAll() throws {
    for file in try files() { try FileManager.default.removeItem(at: file) }
  }

  public func files() throws -> [URL] {
    try FileManager.default
      .contentsOfDirectory(at: try directory(), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
      .filter { $0.pathExtension == "json" }
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  public func remove(id: String) throws {
    let file = try fileURL(for: id)
    guard FileManager.default.fileExists(atPath: file.path) else { return }
    try FileManager.default.removeItem(at: file)
  }

  private func fileURL(for id: String) throws -> URL {
    try directory().appendingPathComponent(id).appendingPathExtension("json")
  }

  private func directory() throws -> URL {
    var directory = parentDirectory.appendingPathComponent(name, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    // Set on every call, not only on creation: a folder made by an older build or the extension may not be excluded yet.
    try directory.excludeFromBackup()
    return directory
  }
}

extension KeyedDecodingContainer {
  /// Times the Swift side wrote as `Double` milliseconds; JS `new Date(ms)` drops any fraction the same way.
  func decodeEpochMs(forKey key: Key) throws -> EpochMs {
    EpochMs(try decode(Double.self, forKey: key).rounded(.towardZero))
  }

  func decodeEpochMsIfPresent(forKey key: Key) throws -> EpochMs? {
    try decodeIfPresent(Double.self, forKey: key).map { EpochMs($0.rounded(.towardZero)) }
  }
}
