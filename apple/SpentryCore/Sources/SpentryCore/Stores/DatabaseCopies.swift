import Foundation

func migrationSnapshotName(appliedCount: Int) -> String {
  "spentry-v\(appliedCount).db"
}

func exportCopyName(now: EpochMs) -> String {
  "spentry-\(maldivesToday(now)).db"
}

/// Kept beside spentry.db, in the folder excluded from iCloud and computer backups.
public func snapshotDatabase(_ db: SQLiteConnection, name: String, in directory: URL) throws {
  _ = try copyDatabase(db, name: name, in: directory)
}

/// A copy of the database to hand to the share sheet; delete it with `deleteDatabaseCopy` once sharing ends, however it ends.
public func copyDatabaseForExport(_ db: SQLiteConnection, in directory: URL, now: EpochMs) throws -> URL {
  try copyDatabase(db, name: exportCopyName(now: now), in: directory)
}

func inProgressCopyName(_ name: String) -> String {
  ".\(name).partial"
}

// Backs up under a temporary name and renames it into place, so a copy that exists under its real name is always whole.
private func copyDatabase(_ db: SQLiteConnection, name: String, in directory: URL) throws -> URL {
  let copy = directory.appending(path: name, directoryHint: .notDirectory)
  guard copy.standardizedFileURL.path(percentEncoded: false) != URL(filePath: db.path).standardizedFileURL.path(percentEncoded: false) else {
    throw SpentryError("A copy can't replace the database it copies.")
  }
  let inProgress = directory.appending(path: inProgressCopyName(name), directoryHint: .notDirectory)
  try removeDatabaseFiles(at: inProgress)
  do {
    try db.backup(to: inProgress.path(percentEncoded: false))
    // A journal or WAL left beside an older copy would be replayed onto the new one when it's opened.
    try removeFiles(sidecarPaths(of: copy))
    try replaceFile(at: copy, with: inProgress)
  } catch {
    try? removeDatabaseFiles(at: inProgress)
    throw error
  }
  return copy
}

private let sidecarSuffixes = ["-journal", "-wal", "-shm"]

private func removeDatabaseFiles(at url: URL) throws {
  try removeFiles([url.path(percentEncoded: false)] + sidecarPaths(of: url))
}

private func sidecarPaths(of url: URL) -> [String] {
  sidecarSuffixes.map { url.path(percentEncoded: false) + $0 }
}

private func removeFiles(_ paths: [String]) throws {
  for path in paths where FileManager.default.fileExists(atPath: path) {
    try FileManager.default.removeItem(atPath: path)
  }
}

private func replaceFile(at destination: URL, with source: URL) throws {
  guard rename(source.path(percentEncoded: false), destination.path(percentEncoded: false)) == 0 else {
    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
  }
}

/// expo-sqlite's `deleteDatabaseAsync`: the file, then whichever of its -journal, -wal and -shm files exist.
public func deleteDatabaseCopy(name: String, in directory: URL) throws {
  let path = directory.appending(path: name, directoryHint: .notDirectory).path(percentEncoded: false)
  let fileManager = FileManager.default
  guard fileManager.fileExists(atPath: path) else { throw SpentryError("Database \(path) not found") }
  do {
    try fileManager.removeItem(atPath: path)
  } catch {
    throw SpentryError("Unable to delete the database file for \(path) database")
  }
  for suffix in sidecarSuffixes where fileManager.fileExists(atPath: path + suffix) {
    // expo-sqlite ignores a sidecar it can't remove too.
    try? fileManager.removeItem(atPath: path + suffix)
  }
}
