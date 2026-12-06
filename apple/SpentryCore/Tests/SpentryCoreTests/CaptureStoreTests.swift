import Foundation
import Testing
@testable import SpentryCore

private func purchaseSms(_ merchant: String, _ time: String) -> String {
  "Transaction from 2207 on 03/12/26 at \(time) for MVR300.00 at \(merchant) was processed. Reference No:x, Approval Code:y."
}
private let RECEIVED_AT = parseInstant("2026-12-03T05:00:30Z")!
private let LOG_START = parseInstant("2026-12-03T00:00:00Z")!

@Suite struct CaptureStoreTests {
  let db: SQLiteConnection

  init() throws {
    db = try SQLiteConnection.inMemory()
    try migrateDatabase(db)
  }

  @Test("tells how each purchase since the log began was logged, newest first") func tellsHowLogged() throws {
    try ingestSms(db, purchaseSms("STOCKMAN", "10:00:21"), RECEIVED_AT)
    _ = try logPastedSms(db, purchaseSms("FOODCO", "11:15:00"), parseInstant("2026-12-03T09:00:00Z")!)
    try ingestSms(
      db,
      purchaseSms("TOO EARLY", "10:00:00").replacingOccurrences(of: "03/12/26", with: "02/12/26"),
      parseInstant("2026-12-02T05:00:10Z")!
    )

    #expect(
      try listSmsPurchasesSince(db, LOG_START) == [
        SmsPurchase(merchant: "FOODCO", occurredAt: "2026-12-03T11:15:00+05:00", receivedAt: "2026-12-03T09:00:00.000Z", loggedBy: .pasted),
        SmsPurchase(merchant: "STOCKMAN", occurredAt: "2026-12-03T10:00:21+05:00", receivedAt: "2026-12-03T05:00:30.000Z", loggedBy: .automation),
      ]
    )
  }

  @Test("marks a purchase logged from its payment password") func marksPasswordPurchase() throws {
    try ingestSms(
      db,
      "Your One Time Password is 340421 for transaction MVR 1312.46 at STELCO. It will expire after 03/12/2026 10:35:25 MVT. Do not share your OTP",
      RECEIVED_AT
    )
    let password = try listUnrecognizedSms(db)[0]
    #expect(password.cardPassword != nil)
    try logMissedPurchase(db, password.id)

    let purchases = try listSmsPurchasesSince(db, LOG_START)
    #expect(purchases.map(\.merchant) == ["STELCO"])
    #expect(purchases.map(\.loggedBy) == [.password])
  }
}
