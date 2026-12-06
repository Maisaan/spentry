import Foundation

public let databaseFileName = "spentry.db"
/// Written once, before the native app's first write, so the Expo-era data survives anything the port gets wrong.
public let preNativeSnapshotName = "spentry-before-native.db"

/// `<app data>/Documents/SQLite`, where expo-sqlite kept `spentry.db` and the kv-store file.
public func defaultDatabaseDirectory() throws -> URL {
  try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    .appendingPathComponent("SQLite", isDirectory: true)
}

/// Opens the app's database the way the Expo app's `prepareDatabase` did, plus the one-time pre-native snapshot.
/// Never deletes, moves or recreates the database: a failure is thrown for the caller to show and retry.
public func openAppDatabase(in directory: URL) throws -> SQLiteConnection {
  var directory = directory
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  // Bank SMS stay on this device only: no iCloud or computer backups. Covers the WAL sidecars too.
  try directory.excludeFromBackup()

  let db = try SQLiteConnection(path: directory.appendingPathComponent(databaseFileName).path)
  do {
    try db.execute("PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON;")
    let appliedCount = try db.first("PRAGMA user_version")?.int("user_version") ?? 0
    let preNativeSnapshot = directory.appendingPathComponent(preNativeSnapshotName)
    if appliedCount > 0 && !FileManager.default.fileExists(atPath: preNativeSnapshot.path) {
      try snapshotDatabase(db, name: preNativeSnapshotName, in: directory)
    }
    try migrateDatabase(db) { appliedCount in
      try snapshotDatabase(db, name: "spentry-v\(appliedCount).db", in: directory)
    }
    try reparseUnrecognizedSms(db)
    return db
  } catch {
    db.close()
    throw error
  }
}
