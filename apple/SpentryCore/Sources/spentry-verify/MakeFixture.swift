import Foundation
import SpentryCore

/// Writes a schema-v11 database holding every kind of data the app stores, made only through the Swift stores,
/// then copies it out with the backup API like the app's export does.
func makeFixture(at path: String, workDir: URL?) throws {
  guard !FileManager.default.fileExists(atPath: path) else { throw SpentryError("\(path) already exists.") }
  let work = try WorkFolder(parent: workDir)
  defer { work.remove() }
  let db = try SQLiteConnection(path: try work.folder("fixture").appendingPathComponent(databaseFileName).path)
  defer { db.close() }
  try migrateDatabase(db)
  try populateFixture(db)
  try db.backup(to: path)
}

private func at(_ text: String) throws -> EpochMs {
  guard let instant = parseInstant(text) else { throw SpentryError("Bad fixture time \(text).") }
  return instant
}

private func transactionId(_ db: SQLiteConnection, merchant: String) throws -> Int {
  guard let row = try db.first("SELECT id FROM transactions WHERE merchant = ? ORDER BY id DESC LIMIT 1", merchant) else {
    throw SpentryError("The fixture has no transaction for \(merchant).")
  }
  return row.int("id")
}

private func smsId(_ db: SQLiteConnection, _ body: String) throws -> Int {
  guard let id = try findSmsIdByBody(db, body) else { throw SpentryError("The fixture lost the SMS “\(body)”.") }
  return id
}

private func expect(_ condition: Bool, _ message: String) throws {
  if !condition { throw SpentryError("Fixture step failed: \(message)") }
}

private func card(_ day: String, _ time: String, _ amount: String, _ merchant: String, _ reference: String) -> String {
  "Transaction from 2207 on \(day) at \(time) for \(amount) at \(merchant) was processed. Reference No:\(reference), Approval Code:\(reference)a."
}

private func mibCard(_ amount: String, _ merchant: String, _ when: String) -> String {
  "Your POS PURCHASE from ***7959 for \(amount) MVR at \(merchant), MV on \(when) was processed successfully. Approval Code: xxx"
}

private func cash(_ db: SQLiteConnection, _ merchant: String, _ currency: String, _ amountMinor: Int, _ category: CategoryId, _ when: String) throws {
  try addCashTransaction(
    db, CashEntry(merchant: merchant, currency: currency, amountMinor: amountMinor, category: category, occurredAt: try at(when))
  )
}

private func entryPayload(_ fields: String) -> String {
  #"{"v":1,"memberId":"b","# + fields + "}"
}

func populateFixture(_ db: SQLiteConnection) throws {
  var recordNumber = 0
  let nextRecordName = { () -> String in
    recordNumber += 1
    return "Entry-fixture-\(recordNumber)"
  }

  // Card purchases from both banks, before the household existed.
  let stockman = card("21/11/26", "19:00:21", "MVR300.00", "STOCKMAN", "s1")
  try ingestSms(db, stockman, try at("2026-11-21T14:00:30Z"))
  try expect(try ingestSms(db, "  \(stockman)\n", try at("2026-11-21T14:00:31Z")).isNew == false, "duplicate SMS is ignored")
  try ingestSms(db, card("06/11/26", "09:36:00", "USD17.99", "Netflix.com               ", "n1"), try at("2026-11-06T04:36:10Z"))
  try ingestSms(db, card("21/11/26", "18:13:28", "MVR1367.00", "SUPERMART", "m1"), try at("2026-11-21T13:13:40Z"))
  try ingestSms(db, mibCard("245.00", "EYDIA", "17.08.26 11:57"), try at("2026-08-17T06:57:20Z"))
  try ingestSms(db, mibCard("245.00", "SECOND SHOP", "17.08.26 11:57"), try at("2026-08-17T06:57:25Z"))
  try ingestSms(db, mibCard("1476.01", "ADK PHARMACY 19", "13.08.25 10:23"), try at("2025-08-13T05:23:30Z"))

  // SMS waiting for review: a possible transfer, one with a late purchase nearby, and unreadable ones.
  try ingestSms(db, "BML Internet Banking: Your One Time Password is 111111. Do not share your OTP.", try at("2026-11-10T05:00:00Z"))
  try ingestSms(
    db, "BML Internet Banking: Your One Time Password is 444444. It will expire after use or after 21/11/2026 19:32:00 MVT. Do not share your OTP.",
    try at("2026-11-21T14:30:10Z")
  )
  try ingestSms(db, card("21/11/26", "19:31:00", "MVR860.00", "UPDATE", "u1"), try at("2026-11-21T14:31:30Z"))
  try ingestSms(db, "Your OTP is 123456", try at("2026-11-12T08:00:00Z"))
  try ingestSms(
    db, "Your REFUND from ***7959 for 100.00 MVR at EYDIA, MV on 18.08.26 10:00 was processed successfully. Approval Code: r",
    try at("2026-08-18T05:00:10Z")
  )
  try expect(try ingestSms(db, "Your FaisaMobile OTP is 654321", try at("2026-11-12T08:01:00Z")).isNew == false, "MIB OTP ignored")
  let promo = "Promo: 20% off at EYDIA this weekend"
  try ingestSms(db, promo, try at("2026-11-13T08:00:00Z"))
  try deleteUnrecognizedSms(db, try smsId(db, promo))

  // A transfer logged from a BML one-time password, lent and fully repaid.
  let transferPassword =
    "BML Internet Banking: Your One Time Password is 222222. It will expire after use or after 22/11/2026 10:02:00 MVT. Do not share your OTP."
  try ingestSms(db, transferPassword, try at("2026-11-22T05:00:30Z"))
  try logTransfer(db, try smsId(db, transferPassword), TransferDetails(recipient: "Ali Mohamed", currency: "MVR", amountMinor: 50000))
  let aliTransfer = try transactionId(db, merchant: "Ali Mohamed")
  try markAsLent(db, aliTransfer)
  try addRepayment(db, aliTransfer, RepaymentEntry(amountMinor: 20000, repaidAt: try at("2026-11-25T06:00:00Z")))
  try addRepayment(db, aliTransfer, RepaymentEntry(amountMinor: 30000, repaidAt: try at("2026-11-28T06:00:00Z")))
  try editTransaction(db, aliTransfer, TransactionEdit(merchant: "Ali M.", currency: "MVR", amountMinor: 50000))

  // Slips: one takes over its waiting password SMS, one is a self transfer with no SMS at all.
  try ingestSms(
    db, "BML Internet Banking: Your One Time Password is 338447. It will expire after use or after 21/11/2026 19:02:00 MVT. Do not share your OTP.",
    try at("2026-11-21T14:00:10Z")
  )
  try logSlipTransfer(
    db,
    SlipTransferEntry(
      bank: .BML, merchant: "Aisha Rasheed", currency: "MVR", amountMinor: 150000, isSelfTransfer: false, category: .transfers,
      occurredAt: try at("2026-11-21T14:01:00Z"), slipText: "To: Aisha Rasheed\nAmount: MVR 1,500.00",
      slip: .init(occurredAt: "2026-11-21T19:01:00+05:00", references: ["TRF1"])
    )
  )
  try logSlipTransfer(
    db,
    SlipTransferEntry(
      bank: .BML, merchant: "Own savings", currency: "MVR", amountMinor: 200000, isSelfTransfer: true, category: nil,
      occurredAt: try at("2026-11-15T04:00:00Z"), slipText: "To: Own savings",
      slip: .init(occurredAt: "2026-11-15T09:00:00+05:00", references: ["TRF77"])
    )
  )

  // Cash, including a lending partly repaid, a merchant in two cases, and a foreign currency with no rate.
  try cash(db, "Fish market", "MVR", 12000, .groceries, "2026-11-20T03:00:00Z")
  try cash(db, "Taxi", "MVR", 2500, .transport, "2026-11-18T10:00:00Z")
  try cash(db, "taxi", "MVR", 3000, .food, "2026-11-19T10:00:00Z")
  try cash(db, "Lunch for Ibrahim", "MVR", 15000, .food, "2026-10-10T07:00:00Z")
  try cash(db, "Électricité", "EUR", 4500, .bills, "2026-11-25T09:00:00Z")
  let lunch = try transactionId(db, merchant: "Lunch for Ibrahim")
  try markAsLent(db, lunch)
  try addRepayment(db, lunch, RepaymentEntry(amountMinor: 5000, repaidAt: try at("2026-10-20T07:00:00Z")))

  // Renames, an edited amount and categories, which card purchases keep per merchant.
  try editTransaction(db, try transactionId(db, merchant: "STOCKMAN"), TransactionEdit(merchant: "Stockman Store", currency: "MVR", amountMinor: 30000))
  try editTransaction(db, try transactionId(db, merchant: "SUPERMART"), TransactionEdit(merchant: "SUPERMART", currency: "MVR", amountMinor: 136000))
  try setTransactionCategory(db, try transactionId(db, merchant: "EYDIA"), .shopping)
  try setTransactionCategory(db, try transactionId(db, merchant: "Fish market"), .food)
  try setTransactionCategory(db, try transactionId(db, merchant: "Netflix.com"), .subscriptions)

  // A household: head here, a second member joins on 1 December, after which new transactions start visible.
  try startHousehold(db, name: "Home", myMemberId: "a", isHead: true, myDisplayName: " Aisha ")
  try applyInbound(
    db,
    [
      .roster(members: [RosterMember(memberId: "a", isHead: true, isActive: true), RosterMember(memberId: "b", isHead: false, isActive: true)]),
      .record(HouseholdRecord(recordType: .Member, recordName: "Member-b", payload: #"{"v":1,"memberId":"b","displayName":"Hassan"}"#)),
    ],
    now: try at("2026-12-01T00:00:00Z")
  )
  try expect(try getHousehold(db)?.activatedAt == "2026-12-01T00:00:00.000Z", "household activated")

  // December: MIB transfers named by slips (one slip pasted before its SMS), a pasted SMS, password purchases.
  let fundTransfer =
    "Fund Transfer from your account 90103***91000 for MVR 1.00 was processed on 04/12/2026 18:08:29. Ref. no. 123-456"
  try ingestSms(db, fundTransfer, try at("2026-12-04T13:08:35Z"))
  try logSlipTransfer(
    db,
    SlipTransferEntry(
      bank: .MIB, merchant: "Hussain Ali", currency: "MVR", amountMinor: 100, isSelfTransfer: false, category: nil,
      occurredAt: try at("2026-12-04T13:08:00Z"), slipText: "To: Hussain Ali",
      slip: .init(occurredAt: "2026-12-04T18:08:00+05:00", references: ["1034567851"])
    )
  )
  try logSlipTransfer(
    db,
    SlipTransferEntry(
      bank: .MIB, merchant: "Mariyam Shifa", currency: "MVR", amountMinor: 125050, isSelfTransfer: false, category: .transfers,
      occurredAt: try at("2026-12-04T13:07:00Z"), slipText: "To: Mariyam Shifa",
      slip: .init(occurredAt: "2026-12-04T18:07:00+05:00", references: ["9999999"])
    )
  )
  try ingestSms(
    db, "Favara Transfer from your account 90403***91000 for MVR 1,250.50 was processed on 04/12/2026 18:07:54. Ref. no. 789-01",
    try at("2026-12-04T13:08:00Z")
  )
  try setTransactionCategory(db, try transactionId(db, merchant: "Hussain Ali"), .bills)
  try setSelfTransfer(db, try transactionId(db, merchant: "Mariyam Shifa"), true)

  let pasted = card("03/12/26", "12:30:00", "MVR85.50", "CAFE LOCAL", "p1")
  try expect(try logPastedSms(db, pasted, try at("2026-12-03T09:00:00Z")) == .logged, "pasted SMS logged")
  try expect(try logPastedSms(db, pasted, try at("2026-12-03T09:00:05Z")) == .alreadyLogged, "pasted SMS already logged")
  try expect(try logPastedSms(db, "hello there", try at("2026-12-03T09:00:06Z")) == .unrecognized, "pasted text unrecognized")

  let stelcoPassword =
    "Your One Time Password is 340421 for transaction MVR 1312.46 at STELCO. It will expire after 02/12/2026 10:35:25 MVT. Do not share your OTP"
  try ingestSms(db, stelcoPassword, try at("2026-12-02T05:33:29Z"))
  try logMissedPurchase(db, try smsId(db, stelcoPassword))
  let pizzaPassword =
    "Your One Time Password is 778899 for transaction MVR 99.00 at PIZZA HUT. It will expire after 03/12/2026 20:02:00 MVT. Do not share your OTP"
  try ingestSms(db, pizzaPassword, try at("2026-12-03T15:00:05Z"))
  try logMissedPurchase(db, try smsId(db, pizzaPassword))
  try ingestSms(db, card("03/12/26", "20:01:10", "MVR99.00", "PIZZA HUT MALE", "z1"), try at("2026-12-03T15:01:20Z"))
  try expect(try findSmsIdByBody(db, pizzaPassword) == nil, "late purchase SMS completes the password purchase")
  try ingestSms(
    db, "Your One Time Password is 123456 for transaction USD 25.00 at AMAZON MKTPLACE. It will expire after 05/12/2026 09:00:00 MVT. Do not share your OTP",
    try at("2026-12-05T03:58:30Z")
  )

  try ingestSms(db, card("05/12/26", "13:15:00", "MVR245.75", "CAFE NOOR", "c1"), try at("2026-12-05T08:15:05Z"))
  try ingestSms(db, mibCard("512.30", "STO MART", "05.12.26 18:40"), try at("2026-12-05T13:40:20Z"))
  try cash(db, "Groceries run", "MVR", 60000, .groceries, "2026-12-02T10:00:00Z")
  try cash(db, "Movie tickets", "MVR", 30000, .other, "2026-12-03T14:00:00Z")

  // Household entries: shared by ratio, a share marked paid, one lent, one hidden again, one tombstoned.
  try reconcileHousehold(db, newRecordName: nextRecordName)
  // Sent once, so hiding or deleting their transactions later leaves deletions to send, not just a removed row.
  try markHandedOff(db, try collectOutgoing(db))
  try setHouseholdVisibility(db, try transactionId(db, merchant: "Fish market"), true)
  try setHouseholdVisibility(db, try transactionId(db, merchant: "CAFE NOOR"), false)
  try saveRatio(db, ["a": 6000, "b": 4000])
  try setShared(db, try transactionId(db, merchant: "Groceries run"), true)
  let stoMart = try transactionId(db, merchant: "STO MART")
  try setShared(db, stoMart, true)
  guard let stoMartRecord = try db.first("SELECT household_record_name AS name FROM transactions WHERE id = ?", stoMart)?.optionalString("name")
  else { throw SpentryError("Fixture step failed: STO MART has no household entry.") }
  try setSharePaid(db, stoMartRecord, "b", true)
  let stelco = try transactionId(db, merchant: "STELCO")
  try markAsLent(db, stelco)
  try addRepayment(db, stelco, RepaymentEntry(amountMinor: 31246, repaidAt: try at("2026-12-04T06:00:00Z")))
  try setMyDisplayName(db, "Aisha R")

  try applyInbound(
    db,
    [
      .roster(members: [
        RosterMember(memberId: "a", isHead: true, isActive: true), RosterMember(memberId: "b", isHead: false, isActive: true),
        RosterMember(memberId: "c", isHead: false, isActive: false),
      ]),
      .record(HouseholdRecord(recordType: .Member, recordName: "Member-b", payload: #"{"v":1,"memberId":"b","displayName":"Hassan Ali"}"#)),
      .record(HouseholdRecord(recordType: .Member, recordName: "Member-c", payload: #"{"v":1,"memberId":"c","displayName":"Former housemate"}"#)),
      .record(HouseholdRecord(
        recordType: .Entry, recordName: "Entry-b-1",
        payload: entryPayload(
          #""occurredAt":"2026-12-03T19:00:00+05:00","kind":"card","currency":"MVR","amountMinor":40000,"title":"Electric bill","category":"bills","split":{"ratio":{"a":6000,"b":4000},"shares":{"a":24000,"b":16000},"paid":[]},"lentRepaidMinor":null"#
        )
      )),
      .record(HouseholdRecord(
        recordType: .Entry, recordName: "Entry-b-2",
        payload: entryPayload(
          #""occurredAt":"2026-11-30T12:00:00+05:00","kind":"cash","currency":"USD","amountMinor":2000,"title":"Snacks","category":"food","split":{"ratio":{"a":5000,"b":5000},"shares":{"a":1000,"b":1000},"paid":["a"]},"lentRepaidMinor":null"#
        )
      )),
      .record(HouseholdRecord(
        recordType: .Entry, recordName: "Entry-b-3",
        payload: entryPayload(
          #""occurredAt":"2026-12-04T09:00:00+05:00","kind":"transfer","currency":"MVR","amountMinor":20000,"title":"Loan to Ali","category":"transfers","split":null,"lentRepaidMinor":5000"#
        )
      )),
      .record(HouseholdRecord(
        recordType: .Entry, recordName: "Entry-b-4",
        payload: entryPayload(
          #""occurredAt":"2026-12-04T10:00:00+05:00","kind":"cash","currency":"MVR","amountMinor":100,"title":"Removed later","category":"other","split":null,"lentRepaidMinor":null"#
        )
      )),
      .record(HouseholdRecord(recordType: .Entry, recordName: "Entry-b-4", payload: nil)),
      .record(HouseholdRecord(recordType: .Settings, recordName: "Settings", payload: #"{"v":1,"name":"Ignored while ours is unsent","ratio":{"a":5000,"b":5000}}"#)),
    ],
    now: try at("2026-12-05T12:00:00Z")
  )
  try reconcileHousehold(db, newRecordName: nextRecordName)
  try deleteTransaction(db, try transactionId(db, merchant: "Movie tickets"))
  try reconcileHousehold(db, newRecordName: nextRecordName)
  try markHandedOff(db, Array(try collectOutgoing(db).filter { $0.payload != nil }.prefix(1)))
  let tombstones = try db.first("SELECT COUNT(*) AS count FROM household_entries WHERE is_deleted = 1")?.int("count") ?? 0
  try expect(tombstones == 2, "the hidden and the deleted transaction's entries wait to be sent as deletions")

  try expect(try listHouseholdEntries(db).count >= 6, "household entries written")
  try expect(try listSmsToReview(db).contains { $0.nearbyCardPurchase != nil }, "a possible transfer with a nearby purchase")
}
