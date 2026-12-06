import Foundation
import Testing
@testable import SpentryCore

private let BML_OTP =
  "BML Internet Banking: Your One Time Password is 566302. It will expire after use or after 11/11/2026 10:11:08 MVT. Do not share your OTP."
private let OTP_RECEIVED_AT = parseInstant("2026-11-11T05:06:08Z")!

private final class FakeReplies: TransferReplies {
  var remaining: [TransferReplyEntry]

  init(_ entries: [TransferReplyEntry]) { remaining = entries }

  func entries() throws -> [TransferReplyEntry] { remaining }

  func removeEntry(id: String) throws { remaining.removeAll { $0.id == id } }
}

@Suite struct DrainTransferRepliesTests {
  let db: SQLiteConnection

  init() throws {
    db = try SQLiteConnection.inMemory()
    try migrateDatabase(db)
    try ingestSms(db, BML_OTP, OTP_RECEIVED_AT)
  }

  @Test("logs a transfer from a notification reply, timed when the OTP was issued") func logsTransferFromReply() throws {
    let replies = FakeReplies([TransferReplyEntry(id: "1", smsMessage: " \(BML_OTP)", action: .log, text: "Ali, 500")])

    let result = try drainTransferReplies(db, replies)
    #expect(result.failedCount == 0)
    #expect(result.firstError == nil)

    let transactions = try listTransactions(db)
    #expect(
      transactions == [
        StoredTransaction(
          id: transactions.first?.id ?? -1,
          occurredAt: "2026-11-11T10:09:08+05:00",
          currency: "MVR",
          amountMinor: 50000,
          merchant: "Ali",
          category: .transfers,
          lending: nil,
          isSelfTransfer: false,
          hasSms: true,
          householdVisibility: nil,
          householdRecordName: nil,
          kind: .transfer(bank: .BML, isNamed: true)
        )
      ]
    )
    #expect(try listUnrecognizedSms(db) == [])
    #expect(replies.remaining == [])
  }

  @Test("forgets the OTP when the reply says it was not a transfer") func forgetsDismissedOtp() throws {
    _ = try drainTransferReplies(db, FakeReplies([TransferReplyEntry(id: "1", smsMessage: BML_OTP, action: .dismiss, text: nil)]))

    #expect(try listUnrecognizedSms(db) == [])
    #expect(try listTransactions(db) == [])
  }

  @Test("leaves the OTP in review when the reply cannot be read") func leavesUnreadableReply() throws {
    let replies = FakeReplies([TransferReplyEntry(id: "1", smsMessage: BML_OTP, action: .log, text: "Ali 500")])
    _ = try drainTransferReplies(db, replies)

    let unrecognized = try listUnrecognizedSms(db)
    #expect(unrecognized.map(\.body) == [BML_OTP])
    #expect(unrecognized.map(\.possibleTransferBank) == [.BML])
    #expect(replies.remaining == [])
  }

  @Test("logs a transfer once even if the same reply is delivered twice") func logsOnce() throws {
    let reply = TransferReplyEntry(id: "1", smsMessage: BML_OTP, action: .log, text: "Ali, 500")
    var again = reply
    again.id = "2"
    _ = try drainTransferReplies(db, FakeReplies([reply, again]))

    #expect(try listTransactions(db).count == 1)
  }

  @Test("drops replies whose SMS is gone") func dropsOrphanReplies() throws {
    let replies = FakeReplies([TransferReplyEntry(id: "1", smsMessage: "unknown", action: .log, text: "Ali, 500")])
    _ = try drainTransferReplies(db, replies)

    #expect(replies.remaining == [])
    #expect(try listTransactions(db) == [])
  }
}
