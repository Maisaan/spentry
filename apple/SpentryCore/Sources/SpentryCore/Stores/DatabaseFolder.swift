import Foundation

private let preNativeSnapshotName = "spentry-before-native.db"

/// Moves the earlier build's database folder into place with one rename, so the database and its WAL move together.
/// Idempotent; when both folders exist it throws and touches neither.
public func moveLegacyDatabaseFolder(from legacyFolder: URL, to databaseFolder: URL) throws {
  let fileManager = FileManager.default
  if fileManager.fileExists(atPath: legacyFolder.path(percentEncoded: false)) {
    if fileManager.fileExists(atPath: databaseFolder.path(percentEncoded: false)) {
      throw SpentryError("Both \(legacyFolder.path(percentEncoded: false)) and \(databaseFolder.path(percentEncoded: false)) exist, so neither was touched.")
    }
    try fileManager.createDirectory(at: databaseFolder.deletingLastPathComponent(), withIntermediateDirectories: true)
    try fileManager.moveItem(at: legacyFolder, to: databaseFolder)
  }
  try removeDatabaseFiles(at: databaseFolder.appending(path: preNativeSnapshotName, directoryHint: .notDirectory))
}
