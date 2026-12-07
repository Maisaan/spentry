import Foundation
import Testing
@testable import SpentryCore

private struct SettingsFolders {
  let root = FileManager.default.temporaryDirectory.appending(path: "SettingsTests-\(UUID().uuidString)", directoryHint: .isDirectory)
  var applicationSupport: URL { root.appending(path: "Application Support", directoryHint: .isDirectory) }
  var legacyDatabase: URL { root.appending(path: "Documents/SQLite", directoryHint: .isDirectory) }
  var database: URL { applicationSupport.appending(path: "Database", directoryHint: .isDirectory) }
  var settingsFile: URL { applicationSupport.appending(path: SettingsStore.fileName, directoryHint: .notDirectory) }
  var legacyFile: URL { legacyDatabase.appending(path: legacySettingsFileName, directoryHint: .notDirectory) }

  var store: SettingsStore { SettingsStore(fileURL: settingsFile, legacyFolders: [legacyDatabase, database]) }

  func remove() { try? FileManager.default.removeItem(at: root) }

  func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }
}

/// The earlier build's key-value file: a plain SQLite file with one `storage` table at user_version 1.
private func makeLegacySettingsFile(at file: URL, items: [(String, String?)]) throws {
  try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
  let db = try SQLiteConnection(path: file.path(percentEncoded: false))
  defer { db.close() }
  try db.execute("CREATE TABLE storage (key TEXT PRIMARY KEY NOT NULL, value TEXT); PRAGMA user_version = 1;")
  for (key, value) in items {
    try db.run("INSERT INTO storage (key, value) VALUES (?, ?)", key, value)
  }
}

@Suite struct SettingsStoreTests {
  @Test func startsUnsetWhenNothingIsStored() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    #expect(try folders.store.load() == Settings())
    #expect(!folders.exists(folders.settingsFile))
  }

  @Test func savesEachChangeOverTheOthers() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try folders.store.update { $0.requiresFaceId = true }
    try folders.store.update { $0.usdRate = 15.42 }
    try folders.store.update { $0.convertsUsd = true }
    try folders.store.update { $0.isSpendingBreakdownOpen = true }

    #expect(
      try folders.store.load() == Settings(requiresFaceId: true, convertsUsd: true, usdRate: 15.42, isSpendingBreakdownOpen: true)
    )
  }

  @Test func importsTheEarlierBuildsSettingsThenDeletesItsFile() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try makeLegacySettingsFile(
      at: folders.legacyFile,
      items: [
        ("settings.requireFaceId", "true"), ("settings.usdToMvrRate", "15.42"), ("settings.convertsUsd", "true"),
        ("home.categoryBreakdownOpen", "true"),
      ]
    )

    let imported = try folders.store.load()

    #expect(imported == Settings(requiresFaceId: true, convertsUsd: true, usdRate: 15.42, isSpendingBreakdownOpen: true))
    #expect(!folders.exists(folders.legacyFile))
    #expect(try FileManager.default.contentsOfDirectory(atPath: folders.applicationSupport.path(percentEncoded: false)) == [SettingsStore.fileName])
    #expect(try SettingsStore(fileURL: folders.settingsFile).load() == imported)
  }

  @Test func importsFromTheMovedDatabaseFolderToo() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    let movedFile = folders.database.appending(path: legacySettingsFileName, directoryHint: .notDirectory)
    try makeLegacySettingsFile(at: movedFile, items: [("settings.requireFaceId", "true")])

    #expect(try folders.store.load() == Settings(requiresFaceId: true))
    #expect(!folders.exists(movedFile))
  }

  @Test func readsMissingOrNullOrOtherValuesAsOff() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try makeLegacySettingsFile(
      at: folders.legacyFile,
      items: [("settings.requireFaceId", "1"), ("settings.convertsUsd", "TRUE"), ("home.categoryBreakdownOpen", nil)]
    )
    #expect(try folders.store.load() == Settings())
  }

  @Test func anUnsetSwitchFollowsASavedRate() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try makeLegacySettingsFile(at: folders.legacyFile, items: [("settings.usdToMvrRate", "15.42")])
    #expect(try folders.store.load() == Settings(convertsUsd: true, usdRate: 15.42))

    let unreadableRate = SettingsFolders()
    defer { unreadableRate.remove() }
    try makeLegacySettingsFile(at: unreadableRate.legacyFile, items: [("settings.usdToMvrRate", "1e+21")])
    let settings = try unreadableRate.store.load()
    #expect(settings == Settings(convertsUsd: true, usdRate: nil))
    #expect(settings.conversionRates == noConversionRates)
  }

  @Test func importsAFileThatNeverGotItsTable() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try FileManager.default.createDirectory(at: folders.legacyDatabase, withIntermediateDirectories: true)
    let db = try SQLiteConnection(path: folders.legacyFile.path(percentEncoded: false))
    try db.execute("PRAGMA user_version = 1")
    db.close()

    #expect(try folders.store.load() == Settings())
    #expect(!folders.exists(folders.legacyFile))
  }

  @Test func importsOnlyOnceAndDropsALeftoverOldFile() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try makeLegacySettingsFile(at: folders.legacyFile, items: [("settings.requireFaceId", "true")])
    #expect(try folders.store.load() == Settings(requiresFaceId: true))
    try folders.store.update { $0.requiresFaceId = false }

    try makeLegacySettingsFile(at: folders.legacyFile, items: [("settings.requireFaceId", "true")])

    #expect(try folders.store.load() == Settings())
    #expect(!folders.exists(folders.legacyFile))
  }

  @Test func redoesAnImportThatStoppedBeforeItsFileWasInPlace() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try makeLegacySettingsFile(at: folders.legacyFile, items: [("settings.requireFaceId", "true")])
    try FileManager.default.createDirectory(at: folders.applicationSupport, withIntermediateDirectories: true)
    try Data("{\"half".utf8).write(to: folders.applicationSupport.appending(path: ".\(SettingsStore.fileName).importing"))

    #expect(try folders.store.load() == Settings(requiresFaceId: true))
    #expect(try SettingsStore(fileURL: folders.settingsFile).load() == Settings(requiresFaceId: true))
  }

  @Test func anUnreadableOldFileIsLeftAloneAndNothingReadsAsUnset() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try FileManager.default.createDirectory(at: folders.legacyFile, withIntermediateDirectories: true)

    #expect(throws: (any Error).self) { try folders.store.load() }
    #expect(throws: (any Error).self) { try folders.store.update { $0.requiresFaceId = false } }
    #expect(folders.exists(folders.legacyFile))
    #expect(!folders.exists(folders.settingsFile))
  }

  @Test func anUnreadableSettingsFileThrows() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try FileManager.default.createDirectory(at: folders.applicationSupport, withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: folders.settingsFile)

    #expect(throws: (any Error).self) { try folders.store.load() }
  }

  @Test func convertsOnlyWhenSwitchedOnWithARate() {
    #expect(Settings(convertsUsd: true, usdRate: 15.42).conversionRates == ["USD": 15.42])
    #expect(Settings(convertsUsd: false, usdRate: 15.42).conversionRates == noConversionRates)
    #expect(Settings(convertsUsd: true, usdRate: nil).conversionRates == noConversionRates)
  }
}

@Suite struct LegacyDatabaseFolderTests {
  @Test func movesTheFolderWithRowsStillInTheWal() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    let source = folders.root.appending(path: "source", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
    let live = try SQLiteConnection(path: source.appending(path: databaseFileName).path(percentEncoded: false))
    try migrateDatabase(live)
    try live.execute("PRAGMA wal_autocheckpoint = 0")
    try ingestSms(live, "Your OTP is 123456", 0)
    // Copied while open, the WAL still holds the row that the main file lacks.
    try FileManager.default.createDirectory(at: folders.legacyDatabase.deletingLastPathComponent(), withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: source, to: folders.legacyDatabase)
    live.close()
    let wal = folders.legacyDatabase.appending(path: databaseFileName + "-wal").path(percentEncoded: false)
    #expect(try (FileManager.default.attributesOfItem(atPath: wal)[.size] as? Int ?? 0) > 0)

    try moveLegacyDatabaseFolder(from: folders.legacyDatabase, to: folders.database)

    #expect(!folders.exists(folders.legacyDatabase))
    let db = try openAppDatabase(in: folders.database)
    defer { db.close() }
    #expect(try db.rows("SELECT body FROM sms_messages").map { $0.string("body") } == ["Your OTP is 123456"])
  }

  @Test func refusesWhenBothFoldersExistAndTouchesNeither() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    for folder in [folders.legacyDatabase, folders.database] {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try Data(folder.lastPathComponent.utf8).write(to: folder.appending(path: databaseFileName))
    }
    try Data("old".utf8).write(to: folders.legacyDatabase.appending(path: "spentry-before-native.db"))

    #expect(throws: SpentryError.self) { try moveLegacyDatabaseFolder(from: folders.legacyDatabase, to: folders.database) }

    #expect(try Data(contentsOf: folders.legacyDatabase.appending(path: databaseFileName)) == Data("SQLite".utf8))
    #expect(try Data(contentsOf: folders.database.appending(path: databaseFileName)) == Data("Database".utf8))
    #expect(folders.exists(folders.legacyDatabase.appending(path: "spentry-before-native.db")))
  }

  @Test func deletesThePreNativeSnapshotAndDoesNothingOnTheNextRun() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try FileManager.default.createDirectory(at: folders.legacyDatabase, withIntermediateDirectories: true)
    for name in [databaseFileName, "spentry-v10.db", "spentry-before-native.db", "spentry-before-native.db-journal"] {
      try Data(name.utf8).write(to: folders.legacyDatabase.appending(path: name))
    }

    try moveLegacyDatabaseFolder(from: folders.legacyDatabase, to: folders.database)
    try moveLegacyDatabaseFolder(from: folders.legacyDatabase, to: folders.database)

    #expect(try FileManager.default.contentsOfDirectory(atPath: folders.database.path(percentEncoded: false)).sorted() == ["spentry-v10.db", databaseFileName])
    #expect(try Data(contentsOf: folders.database.appending(path: databaseFileName)) == Data(databaseFileName.utf8))
  }

  @Test func leavesAFreshInstallAlone() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try moveLegacyDatabaseFolder(from: folders.legacyDatabase, to: folders.database)
    #expect(!folders.exists(folders.database))
  }
}
