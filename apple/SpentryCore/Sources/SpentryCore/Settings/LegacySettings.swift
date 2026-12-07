import Foundation

let legacySettingsFileName = "ExpoSQLiteStorage"

/// Reads the earlier build's key-value file, opened read-only, into typed settings.
func readLegacySettings(_ file: URL) throws -> Settings {
  let db = try SQLiteConnection(path: file.path(percentEncoded: false), readOnly: true)
  defer { db.close() }
  let hasTable = try db.first("SELECT 1 AS found FROM sqlite_master WHERE type = 'table' AND name = 'storage'") != nil
  let rows = hasTable ? try db.rows("SELECT key, value FROM storage WHERE value IS NOT NULL") : []
  let values = Dictionary(rows.map { ($0.string("key"), $0.string("value")) }, uniquingKeysWith: { first, _ in first })
  let usdRateText = values["settings.usdToMvrRate"]
  return Settings(
    requiresFaceId: values["settings.requireFaceId"] == "true",
    // Before the switch existed, a saved rate meant converting.
    convertsUsd: values["settings.convertsUsd"].map { $0 == "true" } ?? (usdRateText != nil),
    usdRate: usdRateText.flatMap(parseConversionRate),
    isSpendingBreakdownOpen: values["home.categoryBreakdownOpen"] == "true"
  )
}
