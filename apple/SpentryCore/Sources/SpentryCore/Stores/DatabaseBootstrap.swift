import Foundation

public let databaseFileName = "spentry.db"

/// Never deletes, moves or recreates the database: a failure is thrown for the caller to show and retry.
public func openAppDatabase(in directory: URL) throws -> SQLiteConnection {
  var directory = directory
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  // Bank SMS stay on this device only: no iCloud or computer backups. Covers the WAL sidecars too.
  try directory.excludeFromBackup()

  let db = try SQLiteConnection(path: directory.appendingPathComponent(databaseFileName).path)
  do {
    try migrateDatabase(db) { appliedCount in
      try snapshotDatabase(db, name: migrationSnapshotName(appliedCount: appliedCount), in: directory)
    }
    try reparseUnrecognizedSms(db)
    return db
  } catch {
    db.close()
    throw error
  }
}
