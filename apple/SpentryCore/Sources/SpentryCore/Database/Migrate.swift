import Foundation

public enum MigrationError: Error, LocalizedError, Equatable {
  case schemaNewerThanBuild(applied: Int, supported: Int)

  public var errorDescription: String? {
    switch self {
    case .schemaNewerThanBuild(let applied, let supported):
      "The database schema (v\(applied)) is newer than this build supports (v\(supported)). Install the latest build."
    }
  }
}

/// `beforeMigrating` runs once, before the first pending migration of a database that already has data.
public func migrateDatabase(
  _ db: SQLiteConnection,
  migrations: [String] = migrations,
  beforeMigrating: ((_ appliedCount: Int) throws -> Void)? = nil
) throws {
  try db.execute("PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON;")
  let appliedCount = try db.first("PRAGMA user_version")?.int("user_version") ?? 0
  if appliedCount > migrations.count {
    throw MigrationError.schemaNewerThanBuild(applied: appliedCount, supported: migrations.count)
  }
  if appliedCount > 0 && appliedCount < migrations.count { try beforeMigrating?(appliedCount) }

  for version in appliedCount..<migrations.count {
    try db.write {
      try db.execute(migrations[version])
      try db.execute("PRAGMA user_version = \(version + 1)")
    }
  }
}
