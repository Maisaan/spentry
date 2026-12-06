import Foundation
import Testing
@testable import SpentryCore

@Suite struct DatabaseBootstrapTests {
  private func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("bootstrap-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  @Test func freshInstallMigratesWithoutSnapshots() throws {
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let db = try openAppDatabase(in: directory)
    #expect(try db.first("PRAGMA user_version")?.int("user_version") == migrations.count)
    #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent(preNativeSnapshotName).path))
    db.close()
  }

  @Test func existingDatabaseIsSnapshottedOnceBeforeTheFirstNativeOpen() throws {
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let expoDb = try SQLiteConnection(path: directory.appendingPathComponent(databaseFileName).path)
    try migrateDatabase(expoDb)
    try expoDb.run("INSERT INTO sms_messages (body, received_at) VALUES (?, ?)", "hello", "2026-12-01T10:00:00.000Z")
    expoDb.close()

    let db = try openAppDatabase(in: directory)
    let snapshot = try SQLiteConnection(path: directory.appendingPathComponent(preNativeSnapshotName).path)
    #expect(try snapshot.rows("SELECT body FROM sms_messages").map { $0.string("body") } == ["hello"])
    snapshot.close()
    try db.run("DELETE FROM sms_messages")
    db.close()

    let reopened = try openAppDatabase(in: directory)
    let unchanged = try SQLiteConnection(path: directory.appendingPathComponent(preNativeSnapshotName).path)
    #expect(try unchanged.rows("SELECT body FROM sms_messages").map { $0.string("body") } == ["hello"])
    unchanged.close()
    reopened.close()
  }

  @Test func olderSchemaIsSnapshottedAtItsVersionBeforeMigrating() throws {
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let expoDb = try SQLiteConnection(path: directory.appendingPathComponent(databaseFileName).path)
    try migrateDatabase(expoDb, migrations: Array(migrations.prefix(4)))
    expoDb.close()

    let db = try openAppDatabase(in: directory)
    #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("spentry-v4.db").path))
    #expect(try db.first("PRAGMA user_version")?.int("user_version") == migrations.count)
    db.close()
  }
}
