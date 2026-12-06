import Foundation
import Testing
@testable import SpentryCore

private func temporaryStorageURL() -> URL {
  FileManager.default.temporaryDirectory
    .appendingPathComponent("SpentryCoreTests-\(UUID().uuidString)", isDirectory: true)
    .appendingPathComponent("SQLite", isDirectory: true)
    .appendingPathComponent("ExpoSQLiteStorage")
}

private func removeTemporaryFolder(of fileURL: URL) {
  try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent().deletingLastPathComponent())
}

/// A file as expo-sqlite's SQLiteStorage leaves it: plain sqlite3_open, its baseline table, user_version 1.
private func makeExpoStorageFile(at fileURL: URL, items: [(String, String)]) throws {
  try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
  let db = try SQLiteConnection(path: fileURL.path)
  try db.execute("BEGIN")
  try db.execute("CREATE TABLE IF NOT EXISTS storage (key TEXT PRIMARY KEY NOT NULL, value TEXT);")
  try db.execute("PRAGMA user_version = 1")
  try db.execute("COMMIT")
  for (key, value) in items {
    try db.run("INSERT INTO storage (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value;", key, value)
  }
  db.close()
}

private func rawItems(at fileURL: URL) throws -> [String: String?] {
  let db = try SQLiteConnection(path: fileURL.path)
  defer { db.close() }
  return Dictionary(uniqueKeysWithValues: try db.rows("SELECT key, value FROM storage").map { ($0.string("key"), $0.optionalString("value")) })
}

@Suite struct KeyValueStoreTests {
  @Test func setsUpAFreshFileTheWayExpoDoes() throws {
    let fileURL = temporaryStorageURL()
    defer { removeTemporaryFolder(of: fileURL) }
    let store = KeyValueStore(fileURL: fileURL)
    #expect(try store.getItem("anything") == nil)
    store.close()

    let db = try SQLiteConnection(path: fileURL.path)
    defer { db.close() }
    #expect(try db.first("PRAGMA user_version")?.int("user_version") == 1)
    #expect(try db.first("PRAGMA journal_mode")?.string("journal_mode") == "delete")
    #expect(
      try db.rows("SELECT type, name, sql FROM sqlite_master WHERE name NOT LIKE 'sqlite_autoindex%'").map { [$0.string("type"), $0.string("name"), $0.string("sql")] }
        == [["table", "storage", "CREATE TABLE storage (key TEXT PRIMARY KEY NOT NULL, value TEXT)"]]
    )
  }

  @Test func readsAndWritesAFileExpoMade() throws {
    let fileURL = temporaryStorageURL()
    defer { removeTemporaryFolder(of: fileURL) }
    try makeExpoStorageFile(at: fileURL, items: [("settings.requireFaceId", "true"), ("home.categoryBreakdownOpen", "false")])

    let store = KeyValueStore(fileURL: fileURL)
    #expect(try store.getItem("settings.requireFaceId") == "true")
    #expect(try store.getItem("home.categoryBreakdownOpen") == "false")
    try store.setItem("home.categoryBreakdownOpen", "true")
    try store.setItem("settings.usdToMvrRate", "15.42")
    #expect(try store.removeItem("settings.requireFaceId"))
    #expect(try !store.removeItem("settings.requireFaceId"))
    store.close()

    #expect(try rawItems(at: fileURL) == ["home.categoryBreakdownOpen": "true", "settings.usdToMvrRate": "15.42"])
  }

  @Test func readsANullValueAsUnset() throws {
    let fileURL = temporaryStorageURL()
    defer { removeTemporaryFolder(of: fileURL) }
    try makeExpoStorageFile(at: fileURL, items: [])
    let db = try SQLiteConnection(path: fileURL.path)
    try db.run("INSERT INTO storage (key, value) VALUES ('empty', NULL)")
    db.close()

    #expect(try KeyValueStore(fileURL: fileURL).getItem("empty") == nil)
  }

  @Test func repairsAFileLeftWithoutItsTable() throws {
    let fileURL = temporaryStorageURL()
    defer { removeTemporaryFolder(of: fileURL) }
    try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    let db = try SQLiteConnection(path: fileURL.path)
    try db.execute("PRAGMA user_version = 1")
    db.close()

    let store = KeyValueStore(fileURL: fileURL)
    try store.setItem("settings.convertsUsd", "true")
    #expect(try store.getItem("settings.convertsUsd") == "true")
  }

  @Test func triesToOpenAgainAfterAFailedOpen() throws {
    let fileURL = temporaryStorageURL()
    defer { removeTemporaryFolder(of: fileURL) }
    try FileManager.default.createDirectory(at: fileURL, withIntermediateDirectories: true)
    let store = KeyValueStore(fileURL: fileURL)
    #expect(throws: (any Error).self) { try store.getItem("settings.requireFaceId") }

    try FileManager.default.removeItem(at: fileURL)
    #expect(try store.getItem("settings.requireFaceId") == nil)
  }
}

@Suite struct ConversionRateSettingsTests {
  @Test func storesTheRateAsJSWritesTheNumber() throws {
    let fileURL = temporaryStorageURL()
    defer { removeTemporaryFolder(of: fileURL) }
    let store = KeyValueStore(fileURL: fileURL)

    try setUsdRate(15.42, in: store)
    #expect(try store.getItem("settings.usdToMvrRate") == "15.42")
    #expect(try getUsdRate(in: store) == 15.42)

    try setUsdRate(15, in: store)
    #expect(try store.getItem("settings.usdToMvrRate") == "15")
    #expect(try getUsdRate(in: store) == 15)

    try setUsdRate(nil, in: store)
    #expect(try store.getItem("settings.usdToMvrRate") == nil)
    #expect(try getUsdRate(in: store) == nil)
  }

  @Test func readsNoRateFromTextThatIsNotARate() throws {
    let fileURL = temporaryStorageURL()
    defer { removeTemporaryFolder(of: fileURL) }
    let store = KeyValueStore(fileURL: fileURL)
    try store.setItem("settings.usdToMvrRate", "1e+21")
    #expect(try getUsdRate(in: store) == nil)
  }

  @Test func storesTheSwitchAsTrueOrFalse() throws {
    let fileURL = temporaryStorageURL()
    defer { removeTemporaryFolder(of: fileURL) }
    let store = KeyValueStore(fileURL: fileURL)

    try setConvertsUsd(true, in: store)
    #expect(try store.getItem("settings.convertsUsd") == "true")
    #expect(try convertsUsd(in: store))

    try setConvertsUsd(false, in: store)
    #expect(try store.getItem("settings.convertsUsd") == "false")
    #expect(try !convertsUsd(in: store))
  }

  @Test func anUnsetSwitchFollowsTheSavedRate() throws {
    let fileURL = temporaryStorageURL()
    defer { removeTemporaryFolder(of: fileURL) }
    let store = KeyValueStore(fileURL: fileURL)
    #expect(try !convertsUsd(in: store))
    #expect(try conversionRates(in: store) == noConversionRates)

    try store.setItem("settings.usdToMvrRate", "15.42")
    #expect(try convertsUsd(in: store))
    #expect(try conversionRates(in: store) == ["USD": 15.42])

    // Any saved text counts, even one that doesn't read as a rate.
    #expect(convertsUsd(storedConvertsUsd: nil, storedUsdRate: "abc"))
    #expect(conversionRates(storedUsdRate: "abc", storedConvertsUsd: nil) == noConversionRates)
  }

  @Test func convertsOnlyWhenSwitchedOnAndTheRateReads() {
    #expect(conversionRates(storedUsdRate: "15.42", storedConvertsUsd: "true") == ["USD": 15.42])
    #expect(conversionRates(storedUsdRate: "15.42", storedConvertsUsd: "false") == noConversionRates)
    #expect(conversionRates(storedUsdRate: nil, storedConvertsUsd: "true") == noConversionRates)
    #expect(conversionRates(storedUsdRate: "0", storedConvertsUsd: "true") == noConversionRates)
    #expect(!convertsUsd(storedConvertsUsd: "TRUE", storedUsdRate: "15.42"))
  }
}

@Suite struct FaceIdRequirementTests {
  @Test func isNotRequiredUntilSwitchedOn() throws {
    let fileURL = temporaryStorageURL()
    defer { removeTemporaryFolder(of: fileURL) }
    let store = KeyValueStore(fileURL: fileURL)
    #expect(try !isFaceIdRequired(in: store))

    try setFaceIdRequired(true, in: store)
    #expect(try store.getItem("settings.requireFaceId") == "true")
    #expect(try isFaceIdRequired(in: store))

    try setFaceIdRequired(false, in: store)
    #expect(try store.getItem("settings.requireFaceId") == nil)
    #expect(try !isFaceIdRequired(in: store))
  }

  @Test func countsOnlyTheExactTextTrue() throws {
    let fileURL = temporaryStorageURL()
    defer { removeTemporaryFolder(of: fileURL) }
    let store = KeyValueStore(fileURL: fileURL)
    try store.setItem("settings.requireFaceId", "1")
    #expect(try !isFaceIdRequired(in: store))
  }
}
