import Foundation

extension URL {
  mutating func excludeFromBackup() throws {
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try setResourceValues(values)
  }
}
