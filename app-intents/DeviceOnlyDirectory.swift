import Foundation

enum DeviceOnlyDirectory {
  /// A folder under Application Support that stays out of iCloud and computer backups.
  static func url(named name: String) throws -> URL {
    var directory = try FileManager.default
      .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      .appendingPathComponent(name, isDirectory: true)
    if !FileManager.default.fileExists(atPath: directory.path) {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try directory.excludeFromBackup()
    }
    return directory
  }
}
