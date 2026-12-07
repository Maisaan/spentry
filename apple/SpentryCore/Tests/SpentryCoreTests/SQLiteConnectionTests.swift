import Foundation
import Testing
@testable import SpentryCore

@Suite struct SQLiteConnectionTests {
  @Test func readsTextPastAnEmbeddedNul() throws {
    let db = try SQLiteConnection.inMemory()
    #expect(try db.first("SELECT ? AS text", "before\u{0}after")?.string("text") == "before\u{0}after")
  }

  @Test func readsAnEmptyBlobAsEmptyData() throws {
    let db = try SQLiteConnection.inMemory()
    #expect(try db.first("SELECT zeroblob(0) AS blob")?["blob"] == .blob(Data()))
  }
}
