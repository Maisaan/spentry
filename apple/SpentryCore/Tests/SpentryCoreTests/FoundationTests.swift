import Foundation
import Testing
@testable import SpentryCore

@Suite struct FoundationTests {
  @Test func migratesAFreshDatabaseToTheLatestVersion() throws {
    let db = try SQLiteConnection.inMemory()
    try migrateDatabase(db)
    #expect(try db.first("PRAGMA user_version")?.int("user_version") == migrations.count)
    #expect(migrations.count == 11)
  }

  @Test func refusesASchemaNewerThanTheBuild() throws {
    let db = try SQLiteConnection.inMemory()
    try db.execute("PRAGMA user_version = 12")
    #expect(throws: MigrationError.schemaNewerThanBuild(applied: 12, supported: 11)) { try migrateDatabase(db) }
  }

  @Test func writeRollsBackAndStillNotifies() throws {
    let db = try SQLiteConnection.inMemory()
    try db.execute("CREATE TABLE t (x INTEGER)")
    var notified = 0
    db.onWriteFinished = { notified += 1 }
    struct Boom: Error {}
    #expect(throws: Boom.self) {
      try db.write {
        try db.run("INSERT INTO t VALUES (?)", 1)
        throw Boom()
      }
    }
    try db.write { try db.run("INSERT INTO t VALUES (?)", 2) }
    #expect(notified == 2)
    #expect(try db.rows("SELECT x FROM t").map { $0.int("x") } == [2])
  }

  @Test func decodesRowsByColumnName() throws {
    struct Item: Decodable, Equatable { let id: Int; let name: String; let note: String? }
    let db = try SQLiteConnection.inMemory()
    let items = try db.rows(Item.self, "SELECT 1 AS id, 'a' AS name, NULL AS note")
    #expect(items == [Item(id: 1, name: "a", note: nil)])
  }

  @Test func formatsInstantsLikeToISOString() {
    #expect(isoString(0) == "1970-01-01T00:00:00.000Z")
    #expect(isoString(1_763_733_621_123) == "2025-11-21T14:00:21.123Z")
    #expect(isoString(-1) == "1969-12-31T23:59:59.999Z")
    #expect(utcEpochMs(year: 2026, monthIndex: 12, day: 1) == utcEpochMs(year: 2027, monthIndex: 0, day: 1))
    #expect(utcEpochMs(year: 2026, monthIndex: 0, day: 0) == utcEpochMs(year: 2025, monthIndex: 11, day: 31))
    #expect(utcParts(0).weekday == 4)
  }

  @Test func trimsLikeJavaScript() {
    #expect("\u{FEFF} hi \n".jsTrimmed == "hi")
    #expect("\u{85}hi".jsTrimmed == "\u{85}hi")
    #expect(jsRound(-2.5) == -2)
    #expect(jsRound(2.5) == 3)
  }

  @Test func readsEmptyTextAndBlobsWithoutCrashing() throws {
    let db = try SQLiteConnection.inMemory()
    let row = try #require(try db.first("SELECT '' AS text, x'' AS emptyBlob, x'00ff' AS blob, CAST(x'' AS TEXT) AS castText"))
    #expect(row["text"] == .text(""))
    #expect(row["emptyBlob"] == .blob(Data()))
    #expect(row["blob"] == .blob(Data([0x00, 0xFF])))
    #expect(row["castText"] == .text(""))
  }

  @Test func bindsBlobs() throws {
    let db = try SQLiteConnection.inMemory()
    let row = try #require(try db.first("SELECT ? AS value, typeof(?) AS type", SQLValue.blob(Data([1, 2])), SQLValue.blob(Data())))
    #expect(row["value"] == .blob(Data([1, 2])))
    #expect(row["type"] == .text("blob"))
  }

  @Test func describesSystemErrorsByTheirLocalizedDescription() {
    let error = NSError(domain: "CKErrorDomain", code: 3, userInfo: [NSLocalizedDescriptionKey: "Network unavailable"])
    #expect(describeError(error) == "Network unavailable")
    #expect(describeError(CocoaError(.fileReadNoSuchFile)) == CocoaError(.fileReadNoSuchFile).localizedDescription)
    #expect(describeError(SpentryError("Pick a category.")) == "Pick a category.")
  }
}
