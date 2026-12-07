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
    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.hasPrefix("spentry-v") } == [])
    db.close()
  }

  @Test func olderSchemaIsSnapshottedAtItsVersionBeforeMigrating() throws {
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let olderDb = try SQLiteConnection(path: directory.appendingPathComponent(databaseFileName).path)
    try migrateDatabase(olderDb, migrations: Array(migrations.prefix(4)))
    olderDb.close()

    let db = try openAppDatabase(in: directory)
    #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("spentry-v4.db").path))
    #expect(try db.first("PRAGMA user_version")?.int("user_version") == migrations.count)
    db.close()
  }
}
