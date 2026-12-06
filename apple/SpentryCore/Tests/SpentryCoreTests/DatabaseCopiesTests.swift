import Foundation
import Testing
@testable import SpentryCore

@Suite struct DatabaseCopiesTests {
  private func temporaryDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(path: "DatabaseCopiesTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }

  @Test func namesCopiesLikeTheExpoBuild() {
    #expect(migrationSnapshotName(appliedCount: 7) == "spentry-v7.db")
    #expect(exportCopyName(now: parseInstant("2026-12-05T19:30:00Z")!) == "spentry-2026-12-06.db")
  }

  @Test func snapshotsWhatIsStillInTheWal() throws {
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let db = try SQLiteConnection(path: directory.appending(path: "spentry.db").path(percentEncoded: false))
    try migrateDatabase(db)
    try ingestSms(db, "Your OTP is 123456", 0)

    try snapshotDatabase(db, name: "spentry-v10.db", in: directory)

    let snapshot = try SQLiteConnection(path: directory.appending(path: "spentry-v10.db").path(percentEncoded: false))
    #expect(try snapshot.rows("SELECT body FROM sms_messages").map { $0.string("body") } == ["Your OTP is 123456"])
    #expect(try snapshot.first("PRAGMA user_version")?.int("user_version") == migrations.count)
  }

  @Test func aFailedSnapshotLeavesNothingUnderItsName() throws {
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let db = try SQLiteConnection.inMemory()
    db.close()

    #expect(throws: SQLiteError.self) { try snapshotDatabase(db, name: preNativeSnapshotName, in: directory) }

    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false)) == [])
  }

  @Test func aSnapshotReplacesACopyLeftHalfWrittenByAnEarlierAttempt() throws {
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let leftover = directory.appending(path: inProgressCopyName(preNativeSnapshotName)).path(percentEncoded: false)
    FileManager.default.createFile(atPath: leftover, contents: Data("half a database".utf8))
    FileManager.default.createFile(atPath: leftover + "-journal", contents: Data("stale journal".utf8))
    let db = try SQLiteConnection.inMemory()
    try migrateDatabase(db)
    try ingestSms(db, "Your OTP is 123456", 0)

    try snapshotDatabase(db, name: preNativeSnapshotName, in: directory)

    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false)) == [preNativeSnapshotName])
    let snapshot = try SQLiteConnection(path: directory.appending(path: preNativeSnapshotName).path(percentEncoded: false))
    #expect(try snapshot.rows("SELECT body FROM sms_messages").map { $0.string("body") } == ["Your OTP is 123456"])
  }

  @Test func aSnapshotDropsTheSidecarsOfTheCopyItReplaces() throws {
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let olderCopy = directory.appending(path: preNativeSnapshotName).path(percentEncoded: false)
    for path in [olderCopy, olderCopy + "-journal", olderCopy + "-wal", olderCopy + "-shm"] {
      FileManager.default.createFile(atPath: path, contents: Data("from an older copy".utf8))
    }
    let db = try SQLiteConnection.inMemory()
    try migrateDatabase(db)
    try ingestSms(db, "Your OTP is 123456", 0)

    try snapshotDatabase(db, name: preNativeSnapshotName, in: directory)

    #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false)) == [preNativeSnapshotName])
    let snapshot = try SQLiteConnection(path: olderCopy)
    #expect(try snapshot.rows("SELECT body FROM sms_messages").map { $0.string("body") } == ["Your OTP is 123456"])
  }

  @Test func deletesACopyWithItsSidecarsAndRefusesAMissingOne() throws {
    let directory = try temporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let db = try SQLiteConnection.inMemory()
    try migrateDatabase(db)
    let copy = try copyDatabaseForExport(db, in: directory, now: 0)
    #expect(copy.lastPathComponent == "spentry-1970-01-01.db")
    for suffix in ["-wal", "-shm", "-journal"] {
      FileManager.default.createFile(atPath: copy.path(percentEncoded: false) + suffix, contents: Data())
    }
    let untouched = directory.appending(path: "spentry.db")
    FileManager.default.createFile(atPath: untouched.path(percentEncoded: false), contents: Data())

    try deleteDatabaseCopy(name: copy.lastPathComponent, in: directory)

    let remaining = try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))
    #expect(remaining == ["spentry.db"])
    let missingPath = copy.path(percentEncoded: false)
    #expect(throws: SpentryError("Database \(missingPath) not found")) { try deleteDatabaseCopy(name: copy.lastPathComponent, in: directory) }
  }
}

@Suite struct CopyOverLiveDatabaseTests {
  @Test func refusesToCopyOverTheDatabaseItCopies() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: "copy-over-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let db = try SQLiteConnection(path: directory.appending(path: databaseFileName).path(percentEncoded: false))
    try db.execute("CREATE TABLE t (x INTEGER)")
    #expect(throws: SpentryError("A copy can't replace the database it copies.")) {
      try snapshotDatabase(db, name: databaseFileName, in: directory)
    }
    db.close()
  }
}
