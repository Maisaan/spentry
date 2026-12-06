import Foundation
import Synchronization

/// The settings file Expo's `expo-sqlite/kv-store` keeps (`Documents/SQLite/ExpoSQLiteStorage`), read and written
/// the way `SQLiteStorage` in expo-sqlite/src/Storage.ts does, so the Expo build still reads it after a rollback.
public final class KeyValueStore: Sendable {
  public let fileURL: URL
  private let connection = Mutex<SQLiteConnection?>(nil)

  public init(fileURL: URL) {
    self.fileURL = fileURL
  }

  public func getItem(_ key: String) throws -> String? {
    try withConnection { try $0.first("SELECT value FROM storage WHERE key = ?;", key)?.optionalString("value") }
  }

  public func setItem(_ key: String, _ value: String) throws {
    try withConnection {
      _ = try $0.run("INSERT INTO storage (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value;", key, value)
    }
  }

  @discardableResult
  public func removeItem(_ key: String) throws -> Bool {
    try withConnection { try $0.run("DELETE FROM storage WHERE key = ?;", key).changes > 0 }
  }

  public func close() {
    connection.withLock { connection in
      connection?.close()
      connection = nil
    }
  }

  // Opened on first use like Expo's getDbSync; a failed open isn't kept, so the next call tries again.
  private func withConnection<T: Sendable>(_ body: (SQLiteConnection) throws -> T) throws -> T {
    try connection.withLock { connection in
      if let open = connection { return try body(open) }
      let opened = try openAndMigrate()
      connection = opened
      return try body(opened)
    }
  }

  private func openAndMigrate() throws -> SQLiteConnection {
    try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    let opened = try SQLiteConnection(path: fileURL.path)
    try opened.write {
      let currentVersion = try opened.first("PRAGMA user_version")?.int("user_version") ?? 0
      // Expo's baseline sits outside the version check, so it also repairs a file left at version 1 without the table.
      try opened.execute("CREATE TABLE IF NOT EXISTS storage (key TEXT PRIMARY KEY NOT NULL, value TEXT);")
      if currentVersion >= Self.databaseVersion { return }
      try opened.execute("PRAGMA user_version = \(Self.databaseVersion)")
    }
    return opened
  }

  private static let databaseVersion = 1
}
