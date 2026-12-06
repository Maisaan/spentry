import Foundation

extension URL {
  public mutating func excludeFromBackup() throws {
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try setResourceValues(values)
  }
}
