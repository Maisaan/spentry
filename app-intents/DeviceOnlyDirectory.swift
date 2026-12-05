import Foundation

enum DeviceOnlyDirectory {
  /// A folder under Application Support that stays out of iCloud and computer backups.
  static func url(named name: String) throws -> URL {
    var directory = try FileManager.default
      .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      .appendingPathComponent(name, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    // Set on every call, not only on creation: a folder made by an older build may not be excluded yet.
    try directory.excludeFromBackup()
    return directory
  }
}
