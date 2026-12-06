import Foundation
import Testing
@testable import SpentryCore

private let BML_SMS =
  "Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx."
private let MIB_SMS =
  "Your POS PURCHASE from ***7959 for 245.00 MVR at EYDIA, MV on 17.08.26 11:57 was processed successfully. Approval Code: xxx"

private struct DrainFailure: Error, Equatable, LocalizedError {
  let message: String
  var errorDescription: String? { message }
}

private final class FakeInbox: BankSmsInbox {
  private var stored: [BankSmsInboxEntry]
  private var failRemovalOnce = false

  init(_ messages: [String]) {
    stored = messages.enumerated().map { index, message in
      BankSmsInboxEntry(id: "entry-\(index)", message: message, receivedAt: utcEpochMs(year: 2026, monthIndex: 10, day: 21, hour: 14, minute: index))
    }
  }

  var remainingIds: [String] { stored.map(\.id) }

  func failNextRemoval() { failRemovalOnce = true }

  func entries() throws -> [BankSmsInboxEntry] { stored }

  func removeEntry(id: String) throws {
    if failRemovalOnce {
      failRemovalOnce = false
      throw DrainFailure(message: "removal failed")
    }
    stored.removeAll { $0.id == id }
  }
}

@Suite struct DrainBankSmsInboxTests {
  let db: SQLiteConnection

  init() throws {
    db = try SQLiteConnection.inMemory()
    try migrateDatabase(db)
  }

  private func ingest(_ message: String, _ receivedAt: EpochMs) throws {
    try ingestSms(db, message, receivedAt)
  }

  @Test("stores every entry and empties the inbox") func storesEveryEntry() throws {
    let fake = FakeInbox([BML_SMS, MIB_SMS])

    let result = try drainBankSmsInbox(fake, ingest)
    #expect(result.failedCount == 0)
    #expect(result.firstError == nil)
    #expect(try listTransactions(db).count == 2)
    #expect(fake.remainingIds == [])
  }

  @Test("removes blank entries without storing them") func removesBlankEntries() throws {
    let fake = FakeInbox(["   "])

    _ = try drainBankSmsInbox(fake, ingest)

    #expect(fake.remainingIds == [])
    #expect(try db.first("SELECT * FROM sms_messages") == nil)
  }

  @Test("keeps an entry whose ingest failed, reports it, and carries on with the rest") func keepsFailedEntry() throws {
    let fake = FakeInbox([BML_SMS, MIB_SMS])
    let failOnBml = { (message: String, receivedAt: EpochMs) throws in
      if message == BML_SMS { throw DrainFailure(message: "disk full") }
      try ingest(message, receivedAt)
    }

    let result = try drainBankSmsInbox(fake, failOnBml)

    #expect(result.failedCount == 1)
    #expect(result.firstError as? DrainFailure == DrainFailure(message: "disk full"))
    #expect(fake.remainingIds == ["entry-0"])
    #expect(try listTransactions(db).map(sourceOf) == [.MIB])
  }

  @Test("does not duplicate a transaction when removal failed after it was stored") func noDuplicateAfterFailedRemoval() throws {
    let fake = FakeInbox([BML_SMS])
    fake.failNextRemoval()

    #expect(try drainBankSmsInbox(fake, ingest).failedCount == 1)
    #expect(try drainBankSmsInbox(fake, ingest).failedCount == 0)

    #expect(try listTransactions(db).count == 1)
    #expect(fake.remainingIds == [])
  }
}
