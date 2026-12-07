import Foundation
import Synchronization
import Testing
@testable import SpentryCore

private let BML_SMS =
  "Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx."
private let MIB_SMS =
  "Your POS PURCHASE from ***7959 for 245.00 MVR at EYDIA, MV on 17.08.26 11:57 was processed successfully. Approval Code: xxx"
private let RECEIVED_AT = instant("2026-11-21T14:00:30Z")
private func recognizeNothing(_: String) -> CardTransaction? { nil }
private let BML_PASSWORD_SMS = "BML Internet Banking: Your One Time Password is 566302. Do not share your OTP."

private func instant(_ text: String) -> EpochMs { parseInstant(text)! }

private func migratedDatabase() throws -> SQLiteConnection {
  let db = try SQLiteConnection.inMemory()
  try migrateDatabase(db)
  return db
}

/// A database at schema version `version`, built by running that many migrations directly.
private func databaseAtVersion(_ version: Int) throws -> SQLiteConnection {
  let db = try SQLiteConnection.inMemory()
  try db.execute("PRAGMA foreign_keys = ON;")
  for migration in migrations.prefix(version) { try db.execute(migration) }
  try db.execute("PRAGMA user_version = \(version);")
  return db
}

// Columns every schema since cash entries has, so migration tests can compare before and after.
private func transactionRows(_ db: SQLiteConnection) throws -> [Row] {
  try db.rows(
    """
    SELECT id, sms_id, kind, bank, card_last4, occurred_at, currency, amount_minor, merchant,
                merchant_country, reference_no, approval_code, category
         FROM transactions ORDER BY id
    """
  )
}

private func merchants(_ transactions: [StoredTransaction]) -> [String] { transactions.map(\.merchant) }

extension StoredTransaction {
  fileprivate var card: Card? {
    if case .card(let card) = kind { card } else { nil }
  }
  fileprivate var kindName: String {
    switch kind {
    case .card: "card"
    case .transfer: "transfer"
    case .cash: "cash"
    }
  }
  fileprivate var isNamedTransfer: Bool? {
    if case .transfer(_, let isNamed) = kind { isNamed } else { nil }
  }
}

private final class WriteOrder: Sendable {
  private let order = Mutex<[String]>([])
  func append(_ entry: String) { order.withLock { $0.append(entry) } }
  var entries: [String] { order.withLock { $0 } }
}

private struct ParserCrashed: Error, LocalizedError {
  var errorDescription: String? { "parser crashed" }
}

@Suite struct SmsStoreTests {
  @Test("stores parsed transactions newest first") func storesNewestFirst() throws {
    let db = try migratedDatabase()
    try ingestSms(db, MIB_SMS, RECEIVED_AT)
    try ingestSms(db, BML_SMS, RECEIVED_AT)

    let transactions = try listTransactions(db)
    #expect(merchants(transactions) == ["STOCKMAN", "EYDIA"])
    #expect(transactions[1].bank == .MIB)
    #expect(transactions[1].amountMinor == 24500)
    #expect(transactions[1].card?.merchantCountry == "MV")
    #expect(transactions[0].kindName == "card")
    #expect(transactions[0].card?.merchantCountry == nil)
  }

  @Test("orders same-minute transactions by arrival, newest first") func sameMinuteOrder() throws {
    let db = try migratedDatabase()
    try ingestSms(db, MIB_SMS, RECEIVED_AT)
    try ingestSms(db, MIB_SMS.replacingOccurrences(of: "EYDIA", with: "SECOND SHOP"), RECEIVED_AT)

    #expect(merchants(try listTransactions(db)) == ["SECOND SHOP", "EYDIA"])
  }

  @Test("ignores the same SMS delivered twice") func ignoresDuplicate() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    try ingestSms(db, "  \(BML_SMS)\n", RECEIVED_AT)

    #expect(try listTransactions(db).count == 1)
  }

  @Test("rolls back the raw SMS when storing its transaction fails") func rollsBackOnParserFailure() throws {
    let db = try migratedDatabase()
    let failingParse: SmsParser = { _ in throw ParserCrashed() }
    expectError(containing: "parser crashed") { try ingestSms(db, BML_SMS, RECEIVED_AT, failingParse) }

    let overview = try loadTransactionsOverview(db)
    #expect(overview.transactions.isEmpty)
    #expect(overview.unreadableSmsCount == 0)
  }

  @Test("keeps unrecognized SMS and parses them once a parser supports them") func reparsesLater() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT, recognizeNothing)
    #expect(try loadTransactionsOverview(db).unreadableSmsCount == 1)

    try reparseUnrecognizedSms(db)

    #expect(try loadTransactionsOverview(db).unreadableSmsCount == 0)
    #expect(try listTransactions(db).count == 1)
  }

  @Test("reparses idempotently") func reparsesIdempotently() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT, recognizeNothing)
    try reparseUnrecognizedSms(db)
    try reparseUnrecognizedSms(db)

    #expect(try listTransactions(db).count == 1)
  }

  @Test("lists and deletes unrecognized SMS but never recognized ones") func deletesOnlyUnrecognized() throws {
    let db = try migratedDatabase()
    try ingestSms(db, "Your OTP is 123456", RECEIVED_AT)
    try ingestSms(db, BML_SMS, RECEIVED_AT)

    let otp = try listUnrecognizedSms(db)[0]
    #expect(otp.body == "Your OTP is 123456")

    try deleteUnrecognizedSms(db, otp.id)
    let recognizedSmsId = try db.first("SELECT sms_id AS id FROM transactions")!.int("id")
    try deleteUnrecognizedSms(db, recognizedSmsId)

    #expect(try listUnrecognizedSms(db) == [])
    #expect(try listTransactions(db).count == 1)
  }

  @Test("notifies once per finished write, after the commit") func notifiesAfterCommit() throws {
    let db = try migratedDatabase()
    var seenDuringNotify: [Int] = []
    db.onWriteFinished = { seenDuringNotify.append((try? listTransactions(db).count) ?? -1) }

    try ingestSms(db, BML_SMS, RECEIVED_AT)
    db.onWriteFinished = nil

    #expect(seenDuringNotify == [1])
  }

  @Test("notifies after a write rolls back, so reads that saw it load again") func notifiesAfterRollback() throws {
    let db = try migratedDatabase()
    var notified = 0
    db.onWriteFinished = { notified += 1 }

    expectError(containing: "boom") {
      try db.write { () throws -> Void in
        try db.run("INSERT INTO sms_messages (body, received_at) VALUES ('x', '2026-01-01T00:00:00Z')")
        throw SpentryError("boom")
      }
    }
    db.onWriteFinished = nil

    #expect(notified == 1)
    #expect(try db.rows("SELECT id FROM sms_messages") == [])
  }

  @Test("runs overlapping writes one after another") func serializesWrites() async throws {
    let database = Database(connection: try migratedDatabase())
    let order = WriteOrder()
    var slowWrite: Task<Void, any Error>?
    await withCheckedContinuation { (slowStarted: CheckedContinuation<Void, Never>) in
      slowWrite = Task {
        try await database.run { db in
          try db.write {
            order.append("slow:start")
            slowStarted.resume()
            Thread.sleep(forTimeInterval: 0.01)
            order.append("slow:end")
          }
        }
      }
    }
    let fastWrite = Task {
      try await database.run { db in
        try db.write { order.append("fast") }
      }
    }

    try await slowWrite!.value
    try await fastWrite.value
    #expect(order.entries == ["slow:start", "slow:end", "fast"])
  }

  @Test("keeps writing after an earlier write fails") func writesAfterFailure() throws {
    let db = try migratedDatabase()
    expectError(containing: "boom") { try db.write { () throws -> Void in throw SpentryError("boom") } }

    try ingestSms(db, BML_SMS, RECEIVED_AT)
    #expect(try listTransactions(db).count == 1)
  }

  // MARK: filters

  private static let OCTOBER_BML = BML_SMS.replacingOccurrences(of: "21/11/26", with: "30/10/26").replacingOccurrences(of: "STOCKMAN", with: "CAFE")
  private static let NOVEMBER_MIB = MIB_SMS.replacingOccurrences(of: "17.08.26", with: "17.11.26")

  private func filtersDatabase() throws -> SQLiteConnection {
    let db = try migratedDatabase()
    try ingestSms(db, Self.OCTOBER_BML, RECEIVED_AT)
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    try ingestSms(db, Self.NOVEMBER_MIB, RECEIVED_AT)
    return db
  }

  @Test("lists one month, including its first and last day") func listsOneMonth() throws {
    let db = try filtersDatabase()
    try ingestSms(
      db,
      BML_SMS.replacingOccurrences(of: "21/11/26 at 19:00:21", with: "01/11/26 at 00:00:00").replacingOccurrences(of: "STOCKMAN", with: "FIRST"),
      RECEIVED_AT
    )
    try ingestSms(
      db,
      BML_SMS.replacingOccurrences(of: "21/11/26 at 19:00:21", with: "30/11/26 at 23:59:59").replacingOccurrences(of: "STOCKMAN", with: "LAST"),
      RECEIVED_AT
    )

    let november = try listTransactions(db, TransactionFilter(month: "2026-11"))
    #expect(merchants(november) == ["LAST", "STOCKMAN", "EYDIA", "FIRST"])
  }

  @Test("lists one bank") func listsOneBank() throws {
    let db = try filtersDatabase()
    #expect(merchants(try listTransactions(db, TransactionFilter(source: .MIB))) == ["EYDIA"])
  }

  @Test("searches merchants case-insensitively across months") func searchesCaseInsensitively() throws {
    let db = try filtersDatabase()
    #expect(merchants(try listTransactions(db, TransactionFilter(search: " caf "))) == ["CAFE"])
  }

  @Test("treats LIKE wildcards in a search as literal text") func literalWildcards() throws {
    let db = try filtersDatabase()
    #expect(try listTransactions(db, TransactionFilter(search: "%")) == [])
    #expect(try listTransactions(db, TransactionFilter(search: "_")) == [])
  }

  @Test("reports sources and whether earlier months have transactions") func reportsSources() throws {
    let db = try filtersDatabase()
    let november = try loadTransactionsOverview(db, TransactionFilter(month: "2026-11"))
    #expect(november.sources == [.BML, .MIB])
    #expect(november.hasAnyTransactions == true)
    #expect(november.hasEarlierTransactions == true)
    #expect(try loadTransactionsOverview(db, TransactionFilter(month: "2026-10")).hasEarlierTransactions == false)
  }

  // MARK: detail and edits

  @Test("loads a transaction with its original SMS") func loadsDetail() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    let stored = try listTransactions(db)[0]

    #expect(try getTransactionDetail(db, stored.id) == TransactionDetail(transaction: stored, smsBody: BML_SMS, slipText: nil))
    #expect(try getTransactionDetail(db, stored.id + 1) == nil)
  }

  @Test("edits a transaction but keeps its original SMS") func editsKeepingSms() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    let stored = try listTransactions(db)[0]

    try editTransaction(db, stored.id, TransactionEdit(merchant: "Stockman", currency: "MVR", amountMinor: 32000))

    let detail = try #require(try getTransactionDetail(db, stored.id))
    #expect(detail.merchant == "Stockman")
    #expect(detail.amountMinor == 32000)
    #expect(detail.card?.cardLast4 == "2207")
    #expect(detail.smsBody == BML_SMS)
  }

  // MARK: merchant names

  private static let SECOND_STOCKMAN = BML_SMS.replacingOccurrences(of: "19:00:21", with: "20:00:00").replacingOccurrences(of: "MVR300.00", with: "MVR50.00")

  @Test("renames a merchant on past and future purchases, and finds it by either name") func renamesMerchant() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    let first = try listTransactions(db)[0]

    try editTransaction(db, first.id, TransactionEdit(merchant: "Stockman", currency: "MVR", amountMinor: 30000))
    try ingestSms(db, Self.SECOND_STOCKMAN, RECEIVED_AT)

    let purchases = try listTransactions(db)
    #expect(purchases.map(\.merchant) == ["Stockman", "Stockman"])
    #expect(purchases.map(\.amountMinor) == [5000, 30000])
    #expect(purchases[0].card?.merchantInSms == "STOCKMAN")
    #expect(try listTransactions(db, TransactionFilter(search: "stockm")).count == 2)
    #expect(try listTransactions(db, TransactionFilter(search: "Stockman")).count == 2)
  }

  @Test("changes an amount on one purchase only") func changesOneAmount() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    try ingestSms(db, Self.SECOND_STOCKMAN, RECEIVED_AT)
    let latest = try listTransactions(db)[0]

    try editTransaction(db, latest.id, TransactionEdit(merchant: "STOCKMAN", currency: "MVR", amountMinor: 6000))

    #expect(try listTransactions(db).map(\.amountMinor) == [6000, 30000])
  }

  @Test("goes back to the bank’s name when renamed to it") func renamesBack() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    let purchase = try listTransactions(db)[0]

    try editTransaction(db, purchase.id, TransactionEdit(merchant: "Stockman", currency: "MVR", amountMinor: 30000))
    try editTransaction(db, purchase.id, TransactionEdit(merchant: "STOCKMAN", currency: "MVR", amountMinor: 30000))

    #expect(try db.rows("SELECT * FROM merchant_profiles") == [])
  }

  @Test("renames a transfer on its own") func renamesTransferAlone() throws {
    let db = try migratedDatabase()
    try ingestSms(db, "BML Internet Banking: Your One Time Password is 566302. Do not share your OTP.", RECEIVED_AT)
    try ingestSms(db, "BML Internet Banking: Your One Time Password is 777777. Do not share your OTP.", RECEIVED_AT)
    for otp in try listUnrecognizedSms(db) {
      try logTransfer(db, otp.id, TransferDetails(recipient: "Ali", currency: "MVR", amountMinor: 100))
    }
    let transfer = try listTransactions(db)[0]

    try editTransaction(db, transfer.id, TransactionEdit(merchant: "Ali Mohamed", currency: "MVR", amountMinor: 100))

    #expect(try listTransactions(db).map(\.merchant).sorted() == ["Ali", "Ali Mohamed"])
  }

  // MARK: cash and categories

  @Test("remembers the category of earlier cash spending at the same place, ignoring case") func remembersCashCategory() throws {
    let db = try migratedDatabase()
    try addCashTransaction(db, CashEntry(merchant: "Kafe Rasa", currency: "MVR", amountMinor: 5000, category: .other, occurredAt: instant("2026-11-01T03:00:00Z")))
    try addCashTransaction(db, CashEntry(merchant: "Kafe Rasa", currency: "MVR", amountMinor: 5000, category: .food, occurredAt: instant("2026-11-02T03:00:00Z")))

    #expect(try lastCashCategoryFor(db, " kafe rasa ") == .food)
    #expect(try lastCashCategoryFor(db, "Somewhere new") == nil)
  }

  @Test("lists the currencies already used, most used first") func listsUsedCurrencies() throws {
    let db = try migratedDatabase()
    let occurredAt = instant("2026-11-01T03:00:00Z")
    try addCashTransaction(db, CashEntry(merchant: "Shop", currency: "USD", amountMinor: 100, category: .other, occurredAt: occurredAt))
    try addCashTransaction(db, CashEntry(merchant: "Shop", currency: "MVR", amountMinor: 100, category: .other, occurredAt: occurredAt))
    try addCashTransaction(db, CashEntry(merchant: "Shop", currency: "MVR", amountMinor: 200, category: .other, occurredAt: occurredAt))

    #expect(try listUsedCurrencies(db) == ["MVR", "USD"])
  }

  @Test("adds cash spending with no SMS, filed under Cash") func addsCash() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    try addCashTransaction(
      db,
      CashEntry(merchant: "Fish market", currency: "MVR", amountMinor: 12000, category: .groceries, occurredAt: instant("2026-11-21T03:00:00Z"))
    )

    let cash = try listTransactions(db, TransactionFilter(source: .Cash))
    #expect(cash.count == 1)
    #expect(
      cash == [
        StoredTransaction(
          id: cash.first?.id ?? -1,
          occurredAt: "2026-11-21T08:00:00+05:00",
          currency: "MVR",
          amountMinor: 12000,
          merchant: "Fish market",
          category: .groceries,
          lending: nil,
          isSelfTransfer: false,
          hasSms: false,
          householdVisibility: nil,
          householdRecordName: nil,
          kind: .cash
        )
      ]
    )
    #expect(try getTransactionDetail(db, cash[0].id)?.smsBody == nil)
    #expect(try loadTransactionsOverview(db).sources == [.BML, .Cash])

    try deleteTransaction(db, cash[0].id)
    #expect(try listTransactions(db, TransactionFilter(source: .Cash)) == [])
  }

  @Test("guesses a category from the merchant until one is chosen, then applies it to the merchant") func guessesThenAppliesCategory() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS.replacingOccurrences(of: "STOCKMAN", with: "SUPERMART"), RECEIVED_AT)
    try ingestSms(
      db, BML_SMS.replacingOccurrences(of: "STOCKMAN", with: "SUPERMART").replacingOccurrences(of: "19:00:21", with: "20:00:00"), RECEIVED_AT
    )
    let latest = try listTransactions(db)[0]
    #expect(latest.category == .groceries)

    try setTransactionCategory(db, latest.id, .shopping)

    #expect(try listTransactions(db).map(\.category) == [.shopping, .shopping])
  }

  @Test("sets one category on several transactions at once, by merchant for card purchases") func setsCategoryOnSeveral() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    try ingestSms(db, BML_SMS.replacingOccurrences(of: "19:00:21", with: "20:00:00"), RECEIVED_AT)
    try addCashTransaction(db, CashEntry(merchant: "Taxi", currency: "MVR", amountMinor: 3000, category: .transport, occurredAt: RECEIVED_AT))
    let cash = try listTransactions(db, TransactionFilter(source: .Cash))[0]
    let card = try listTransactions(db, TransactionFilter(source: .BML))[0]

    try setTransactionsCategory(db, [card.id, cash.id], .bills)

    #expect(try listTransactions(db).map(\.category) == [.bills, .bills, .bills])
  }

  @Test("deletes several transactions and their SMS in one go") func deletesSeveral() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    try ingestSms(db, MIB_SMS, RECEIVED_AT)
    let ids = try listTransactions(db).map(\.id)

    try deleteTransactions(db, ids)
    try reparseUnrecognizedSms(db)

    #expect(try listTransactions(db).isEmpty)
    #expect(try db.first("SELECT COUNT(*) AS n FROM sms_messages")?.int("n") == 0)
  }

  @Test("files transfers under Transfers unless told otherwise, one at a time") func filesTransfers() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_PASSWORD_SMS, RECEIVED_AT)
    let otp = try listUnrecognizedSms(db)[0]
    try logTransfer(db, otp.id, TransferDetails(recipient: "Ali", currency: "MVR", amountMinor: 100))
    let transfer = try listTransactions(db)[0]
    #expect(transfer.category == .transfers)

    try setTransactionCategory(db, transfer.id, .food)
    #expect(try listTransactions(db)[0].category == .food)
  }

  @Test("deletes a transaction for good, so reparsing does not bring it back") func deletesForGood() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    let stored = try listTransactions(db)[0]

    try deleteTransaction(db, stored.id)
    try reparseUnrecognizedSms(db)

    let overview = try loadTransactionsOverview(db)
    #expect(overview.transactions.isEmpty)
    #expect(overview.unreadableSmsCount == 0)
  }

  // MARK: scan to pay

  private func secondsAfter(_ seconds: Int64) -> EpochMs { RECEIVED_AT + seconds * 1000 }

  @Test("drops the password SMS when a BML purchase follows within 12 seconds") func dropsScanToPayPassword() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_PASSWORD_SMS, RECEIVED_AT)
    try ingestSms(db, BML_SMS, secondsAfter(12))

    let overview = try loadTransactionsOverview(db)
    #expect(merchants(overview.transactions) == ["STOCKMAN"])
    #expect(overview.possibleTransferCount == 0)
  }

  @Test("keeps the password SMS as a possible transfer when the purchase comes later") func keepsPasswordWhenLate() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_PASSWORD_SMS, RECEIVED_AT)
    try ingestSms(db, BML_SMS, secondsAfter(13))

    #expect(try loadTransactionsOverview(db).possibleTransferCount == 1)
  }

  @Test("keeps the password SMS when the purchase is from another bank") func keepsPasswordOtherBank() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_PASSWORD_SMS, RECEIVED_AT)
    try ingestSms(db, MIB_SMS, secondsAfter(5))

    #expect(try loadTransactionsOverview(db).possibleTransferCount == 1)
  }

  @Test("keeps a transfer already logged from the password SMS") func keepsLoggedTransfer() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_PASSWORD_SMS, RECEIVED_AT)
    let otp = try listUnrecognizedSms(db)[0]
    try logTransfer(db, otp.id, TransferDetails(recipient: "Ali", currency: "MVR", amountMinor: 100))
    try ingestSms(db, BML_SMS, secondsAfter(5))

    #expect(try listTransactions(db).map(\.kindName).sorted() == ["card", "transfer"])
  }

  // MARK: card purchase while the password was valid

  private static let PASSWORD_EXPIRING_19_02 =
    "BML Internet Banking: Your One Time Password is 338447. It will expire after use or after 21/11/2026 19:02:00 MVT. Do not share your OTP."
  private static func bmlSmsAt(_ time: String) -> String {
    "Transaction from 2207 on 21/11/26 at \(time) for MVR860.00 at UPDATE was processed. Reference No:r\(time), Approval Code:a."
  }
  // Logged after the 12-second scan-to-pay window, so the password SMS stays.
  private static let PURCHASE_LOGGED_AT = RECEIVED_AT + 60_000

  private func nearbyPurchaseTime(_ db: SQLiteConnection, _ passwordSms: String, _ purchaseTimes: [String]) throws -> String? {
    try ingestSms(db, passwordSms, RECEIVED_AT)
    for time in purchaseTimes { try ingestSms(db, Self.bmlSmsAt(time), Self.PURCHASE_LOGGED_AT) }
    let transfer = try listSmsToReview(db)[0]
    return transfer.nearbyCardPurchase?.occurredAt
  }

  @Test("links the first BML purchase in the 2 minutes before the stated expiry") func linksFirstPurchase() throws {
    let db = try migratedDatabase()
    try ingestSms(db, MIB_SMS, Self.PURCHASE_LOGGED_AT)
    #expect(try nearbyPurchaseTime(db, Self.PASSWORD_EXPIRING_19_02, ["19:01:30", "19:00:10"]) == "2026-11-21T19:00:10+05:00")
  }

  @Test("ignores purchases before the password was issued or after it expired") func ignoresOutsideValidity() throws {
    let db = try migratedDatabase()
    #expect(try nearbyPurchaseTime(db, Self.PASSWORD_EXPIRING_19_02, ["18:59:59", "19:02:01"]) == nil)
  }

  @Test("counts from when the password was logged if the SMS states no expiry") func countsFromLoggedTime() throws {
    let db = try migratedDatabase()
    #expect(try nearbyPurchaseTime(db, BML_PASSWORD_SMS, ["19:02:30"]) == "2026-11-21T19:02:30+05:00")
  }

  @Test("shows when the password was issued, not when it was logged") func showsIssuedTime() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.PASSWORD_EXPIRING_19_02, RECEIVED_AT)
    let transfer = try listSmsToReview(db)[0]
    #expect(transfer.passwordIssuedAt == "2026-11-21T14:00:00.000Z")
  }

  @Test("dates a logged transfer from the password SMS") func datesTransferFromPassword() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.PASSWORD_EXPIRING_19_02, RECEIVED_AT)
    let otp = try listUnrecognizedSms(db)[0]
    try logTransfer(db, otp.id, TransferDetails(recipient: "Ali", currency: "MVR", amountMinor: 100))

    let transactions = try listTransactions(db)
    #expect(transactions.map(\.kindName) == ["transfer"])
    #expect(transactions.map(\.occurredAt) == ["2026-11-21T19:00:00+05:00"])
  }

  @Test("leaves unreadable SMS unlinked") func leavesUnreadableUnlinked() throws {
    let db = try migratedDatabase()
    try ingestSms(db, "Your OTP is 123456", RECEIVED_AT)
    try ingestSms(db, BML_SMS, RECEIVED_AT)

    let unreadable = try listSmsToReview(db)[0]
    #expect(unreadable.nearbyCardPurchase == nil)
  }

  // MARK: card payment password

  private static let CARD_PASSWORD_SMS =
    "Your One Time Password is 340421 for transaction MVR 1312.46 at STELCO. It will expire after 02/12/2026 10:35:25 MVT. Do not share your OTP"
  private static let PASSWORD_LOGGED_AT = instant("2026-12-02T05:33:29Z")
  private static func stelcoPurchase(_ time: String, _ amount: String = "1312.46") -> String {
    "Transaction from 2207 on 02/12/26 at \(time) for MVR\(amount) at STELCO was processed. Reference No:r, Approval Code:a."
  }
  private func secondsLater(_ seconds: Int64) -> EpochMs { Self.PASSWORD_LOGGED_AT + seconds * 1000 }

  @Test("drops the password when its purchase follows") func dropsPasswordWhenPurchaseFollows() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.CARD_PASSWORD_SMS, Self.PASSWORD_LOGGED_AT)
    try ingestSms(db, Self.stelcoPurchase("10:33:34"), secondsLater(9))

    let overview = try loadTransactionsOverview(db)
    #expect(overview.missedPurchaseCount == 0)
    #expect(overview.unreadableSmsCount == 0)
    #expect(try listUnrecognizedSms(db) == [])
  }

  @Test("drops the password when its purchase was logged first") func dropsPasswordWhenPurchaseFirst() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.stelcoPurchase("10:33:34"), Self.PASSWORD_LOGGED_AT)
    try ingestSms(db, Self.CARD_PASSWORD_SMS, secondsLater(9))

    #expect(try listUnrecognizedSms(db) == [])
  }

  @Test("drops passwords already waiting when the app reparses on launch") func dropsPasswordsOnReparse() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.CARD_PASSWORD_SMS, Self.PASSWORD_LOGGED_AT, recognizeNothing)
    try ingestSms(db, Self.stelcoPurchase("10:33:34"), secondsLater(9), recognizeNothing)

    try reparseUnrecognizedSms(db)

    #expect(try listUnrecognizedSms(db) == [])
  }

  @Test("keeps the password as a possible missed purchase without a matching purchase") func keepsMissedPurchase() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.CARD_PASSWORD_SMS, Self.PASSWORD_LOGGED_AT)
    try ingestSms(db, Self.stelcoPurchase("10:33:34", "1312.47"), secondsLater(9))
    try ingestSms(db, Self.stelcoPurchase("10:35:26"), secondsLater(120))

    let overview = try loadTransactionsOverview(db)
    #expect(overview.missedPurchaseCount == 1)
    #expect(overview.unreadableSmsCount == 0)
    let missed = try listSmsToReview(db)[0]
    #expect(missed.cardPassword == CardPassword(currency: "MVR", amountMinor: 131246, merchant: "STELCO"))
    #expect(missed.passwordIssuedAt == "2026-12-02T05:33:25.000Z")
    #expect(missed.nearbyCardPurchase == nil)
  }

  @Test("logs a missed purchase from the password, dated when it was issued") func logsMissedPurchase() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.CARD_PASSWORD_SMS, Self.PASSWORD_LOGGED_AT)
    let missed = try listUnrecognizedSms(db)[0]

    try logMissedPurchase(db, missed.id)

    #expect(try listUnrecognizedSms(db) == [])
    let purchase = try listTransactions(db)[0]
    #expect(purchase.kindName == "card")
    #expect(purchase.bank == .BML)
    #expect(purchase.occurredAt == "2026-12-02T10:33:25+05:00")
    #expect(purchase.currency == "MVR")
    #expect(purchase.amountMinor == 131246)
    #expect(purchase.merchant == "STELCO")
    #expect(purchase.card?.cardLast4 == nil)
    #expect(purchase.card?.approvalCode == nil)
    #expect(try getTransactionDetail(db, purchase.id)?.smsBody == Self.CARD_PASSWORD_SMS)
  }

  @Test("completes a purchase logged from its password when the purchase SMS comes late, keeping its lending") func completesLatePurchase() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.CARD_PASSWORD_SMS, Self.PASSWORD_LOGGED_AT)
    let missed = try listUnrecognizedSms(db)[0]
    try logMissedPurchase(db, missed.id)
    let fromPassword = try listTransactions(db)[0]
    try markAsLent(db, fromPassword.id)

    try ingestSms(db, Self.stelcoPurchase("10:33:34"), secondsLater(600))

    let transactions = try listTransactions(db)
    #expect(transactions.count == 1)
    let purchase = try #require(transactions.first)
    #expect(purchase.id == fromPassword.id)
    #expect(purchase.occurredAt == "2026-12-02T10:33:34+05:00")
    #expect(purchase.card?.cardLast4 == "2207")
    #expect(purchase.card?.approvalCode == "a")
    #expect(purchase.lending?.owedMinor == 131246)
    #expect(try getTransactionDetail(db, purchase.id)?.smsBody == Self.stelcoPurchase("10:33:34"))
    #expect(try listUnrecognizedSms(db) == [])
  }

  @Test("logs a separate purchase of the same amount made after the password expired") func logsSeparatePurchase() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.CARD_PASSWORD_SMS, Self.PASSWORD_LOGGED_AT)
    let missed = try listUnrecognizedSms(db)[0]
    try logMissedPurchase(db, missed.id)

    try ingestSms(db, Self.stelcoPurchase("10:40:00"), secondsLater(600))

    #expect(try listTransactions(db).count == 2)
  }

  @Test("refuses to log a purchase from an SMS that is not a card payment password") func refusesMissedPurchase() throws {
    let db = try migratedDatabase()
    try ingestSms(db, "Your OTP is 123456", Self.PASSWORD_LOGGED_AT)
    let sms = try listUnrecognizedSms(db)[0]

    expectError(containing: "no longer waiting") { try logMissedPurchase(db, sms.id) }
  }

  @Test("matches an MIB purchase stated to the minute") func matchesMibToTheMinute() throws {
    let db = try migratedDatabase()
    let mibPassword = Self.CARD_PASSWORD_SMS.replacingOccurrences(of: "1312.46", with: "245.00").replacingOccurrences(of: "10:35:25", with: "11:58:30")
    try ingestSms(db, mibPassword, Self.PASSWORD_LOGGED_AT)
    try ingestSms(
      db,
      "Your POS PURCHASE from ***7959 for 245.00 MVR at STELCO, MV on 02.12.26 11:56 was processed successfully. Approval Code: x",
      secondsLater(9)
    )

    #expect(try listUnrecognizedSms(db) == [])
  }

  // MARK: pasted SMS

  @Test("logs a pasted purchase") func logsPastedPurchase() throws {
    let db = try migratedDatabase()
    #expect(try logPastedSms(db, "  \(BML_SMS)\n", RECEIVED_AT) == .logged)
    #expect(merchants(try listTransactions(db)) == ["STOCKMAN"])
  }

  @Test("reports a purchase that is already logged") func reportsAlreadyLogged() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)

    #expect(try logPastedSms(db, BML_SMS, RECEIVED_AT) == .alreadyLogged)
    #expect(try listTransactions(db).count == 1)
  }

  @Test("refuses text that is not a purchase without storing it") func refusesPastedNonPurchase() throws {
    let db = try migratedDatabase()
    #expect(try logPastedSms(db, "BML Internet Banking: Your One Time Password is 566302.", RECEIVED_AT) == .unrecognized)
    #expect(try listUnrecognizedSms(db) == [])
  }

  @Test("counts possible transfers apart from unreadable SMS") func countsPossibleTransfers() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_PASSWORD_SMS, RECEIVED_AT)
    try ingestSms(db, "Your OTP is 123456", RECEIVED_AT)

    let overview = try loadTransactionsOverview(db)
    #expect(overview.possibleTransferCount == 1)
    #expect(overview.unreadableSmsCount == 1)
  }

  @Test("refuses to log a transfer against an SMS that is not a one-time password") func refusesTransfer() throws {
    let db = try migratedDatabase()
    try ingestSms(db, "Your OTP is 123456", RECEIVED_AT)
    let sms = try listUnrecognizedSms(db)[0]

    expectError(containing: "no longer waiting") { try logTransfer(db, sms.id, TransferDetails(recipient: "Ali", currency: "MVR", amountMinor: 100)) }
  }

  // MARK: transfer slips

  private static let SLIP = SlipTransferEntry(
    bank: .BML,
    merchant: "Aisha Rasheed",
    currency: "MVR",
    amountMinor: 100,
    isSelfTransfer: false,
    category: .transfers,
    occurredAt: instant("2026-11-21T14:01:00Z"),
    slipText: "To: Aisha Rasheed",
    slip: .init(occurredAt: "2026-11-21T19:01:00+05:00", references: ["TRF1"])
  )
  private static let SLIP_PASSWORD_SMS =
    "BML Internet Banking: Your One Time Password is 338447. It will expire after use or after 21/11/2026 19:02:00 MVT. Do not share your OTP."

  @Test("logs a transfer from a slip without any SMS and keeps the slip text") func logsSlipTransfer() throws {
    let db = try migratedDatabase()
    try logSlipTransfer(db, Self.SLIP)
    let transfer = try listTransactions(db)[0]

    #expect(transfer.kindName == "transfer")
    #expect(transfer.bank == .BML)
    #expect(transfer.merchant == "Aisha Rasheed")
    #expect(transfer.amountMinor == 100)
    #expect(transfer.occurredAt == "2026-11-21T19:01:00+05:00")
    #expect(transfer.category == .transfers)
    let detail = try getTransactionDetail(db, transfer.id)
    #expect(detail?.smsBody == nil)
    #expect(detail?.slipText == "To: Aisha Rasheed")
  }

  @Test("takes over the password SMS waiting to be logged as that transfer") func takesOverPasswordSms() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.SLIP_PASSWORD_SMS, instant("2026-11-21T14:00:10Z"))

    try logSlipTransfer(db, Self.SLIP)

    #expect(try listUnrecognizedSms(db) == [])
    let transfer = try listTransactions(db)[0]
    #expect(try getTransactionDetail(db, transfer.id)?.smsBody == Self.SLIP_PASSWORD_SMS)
  }

  @Test("leaves a password SMS alone when the slip is from outside its two minutes") func leavesPasswordOutsideWindow() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.SLIP_PASSWORD_SMS, instant("2026-11-21T14:00:10Z"))

    var slip = Self.SLIP
    slip.occurredAt = instant("2026-11-21T14:10:00Z")
    slip.slip = .init(occurredAt: "2026-11-21T19:10:00+05:00", references: ["TRF1"])
    try logSlipTransfer(db, slip)

    #expect(try listUnrecognizedSms(db).count == 1)
  }

  @Test("finds a transfer already logged by the same id or by amount and time") func findsTransferLikeSlip() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.SLIP_PASSWORD_SMS, instant("2026-11-21T14:00:10Z"))
    let waiting = try listUnrecognizedSms(db)[0]
    try logTransfer(db, waiting.id, TransferDetails(recipient: "Aisha", currency: "MVR", amountMinor: 100))
    func slip(amountMinor: Int = 100, occurredAt: String) -> TransferToMatch {
      TransferToMatch(bank: .BML, occurredAt: occurredAt, currency: "MVR", amountMinor: amountMinor, references: ["TRF9"])
    }

    #expect(try findTransferLikeSlip(db, slip(occurredAt: "2026-11-21T19:02:30+05:00"))?.merchant == "Aisha")
    #expect(try findTransferLikeSlip(db, slip(occurredAt: "2026-11-21T19:30:00+05:00")) == nil)
    #expect(try findTransferLikeSlip(db, slip(amountMinor: 200, occurredAt: "2026-11-21T19:01:00+05:00")) == nil)

    var later = Self.SLIP
    later.occurredAt = instant("2026-11-25T10:00:00Z")
    later.slip = .init(occurredAt: "2026-11-25T15:00:00+05:00", references: ["TRF9"])
    try logSlipTransfer(db, later)
    #expect(try findTransferLikeSlip(db, slip(amountMinor: 999, occurredAt: "2026-11-01T10:00:00+05:00"))?.merchant == "Aisha Rasheed")
  }

  // MARK: MIB transfer SMS

  private static let TRANSFER_SMS =
    "Fund Transfer from your account 90103***91000 for MVR 1.00 was processed on 04/12/2026 18:08:29. Ref. no. 123-456"
  private static let SMS_AT = instant("2026-12-04T13:08:35Z")
  private static let MIB_SLIP = SlipTransferEntry(
    bank: .MIB,
    merchant: "Hussain Ali",
    currency: "MVR",
    amountMinor: 100,
    isSelfTransfer: false,
    category: .transfers,
    occurredAt: instant("2026-12-04T13:08:00Z"),
    slipText: "To: Hussain Ali",
    slip: .init(occurredAt: "2026-12-04T18:08:00+05:00", references: ["1034567851"])
  )

  @Test("logs the transfer, unnamed until you add who received it") func logsMibTransfer() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.TRANSFER_SMS, Self.SMS_AT)

    let transactions = try listTransactions(db)
    #expect(transactions.count == 1)
    #expect(transactions.first?.kindName == "transfer")
    #expect(transactions.first?.bank == .MIB)
    #expect(transactions.first?.merchant == "MIB transfer")
    #expect(transactions.first?.amountMinor == 100)
    #expect(transactions.first?.category == .transfers)
    #expect(try listUnrecognizedSms(db) == [])
  }

  @Test("names the texted transfer from a slip pasted later, without a second transaction") func namesTextedTransfer() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.TRANSFER_SMS, Self.SMS_AT)
    let match = TransferToMatch(bank: .MIB, occurredAt: "2026-12-04T18:08:00+05:00", currency: "MVR", amountMinor: 100, references: [])
    #expect(try findTransferLikeSlip(db, match) == nil)

    try logSlipTransfer(db, Self.MIB_SLIP)

    let transactions = try listTransactions(db)
    #expect(transactions.count == 1)
    #expect(transactions.first?.merchant == "Hussain Ali")
    #expect(transactions.first?.occurredAt == "2026-12-04T18:08:29+05:00")
    let detail = try getTransactionDetail(db, transactions[0].id)
    #expect(detail?.smsBody == Self.TRANSFER_SMS)
    #expect(detail?.slipText == "To: Hussain Ali")
  }

  @Test("joins an SMS that arrives after its slip was pasted") func joinsLateSms() throws {
    let db = try migratedDatabase()
    try logSlipTransfer(db, Self.MIB_SLIP)

    try ingestSms(db, Self.TRANSFER_SMS, Self.SMS_AT)

    let transactions = try listTransactions(db)
    #expect(transactions.count == 1)
    #expect(transactions.first?.merchant == "Hussain Ali")
    #expect(transactions.first?.occurredAt == "2026-12-04T18:08:29+05:00")
    #expect(try getTransactionDetail(db, transactions[0].id)?.smsBody == Self.TRANSFER_SMS)
  }

  @Test("marks the texted transfer as a self transfer when the slip says so") func marksSelfTransferFromSlip() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.TRANSFER_SMS, Self.SMS_AT)

    var slip = Self.MIB_SLIP
    slip.isSelfTransfer = true
    try logSlipTransfer(db, slip)

    let transactions = try listTransactions(db)
    #expect(transactions.map(\.merchant) == ["Hussain Ali"])
    #expect(transactions.map(\.isSelfTransfer) == [true])
  }

  @Test("keeps the category you gave the texted transfer when a slip names it without picking one") func keepsChosenCategory() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.TRANSFER_SMS, Self.SMS_AT)
    let texted = try listTransactions(db)[0]
    try setTransactionCategory(db, texted.id, .bills)

    var slip = Self.MIB_SLIP
    slip.category = nil
    try logSlipTransfer(db, slip)

    let transactions = try listTransactions(db)
    #expect(transactions.map(\.merchant) == ["Hussain Ali"])
    #expect(transactions.map(\.category) == [.bills])
  }

  @Test("matches the texted transfer by the slip’s time even when the review sheet’s time was changed") func matchesBySlipTime() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.TRANSFER_SMS, Self.SMS_AT)

    var slip = Self.MIB_SLIP
    slip.occurredAt = instant("2026-12-04T13:20:00Z")
    try logSlipTransfer(db, slip)

    let transactions = try listTransactions(db)
    #expect(transactions.count == 1)
    #expect(transactions.first?.merchant == "Hussain Ali")
  }

  @Test("keeps a lending you marked when a slip says the transfer went to your own account") func keepsLendingOverSlip() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.TRANSFER_SMS, Self.SMS_AT)
    let texted = try listTransactions(db)[0]
    try markAsLent(db, texted.id)

    var slip = Self.MIB_SLIP
    slip.isSelfTransfer = true
    try logSlipTransfer(db, slip)

    let transactions = try listTransactions(db)
    #expect(transactions.count == 1)
    #expect(transactions.first?.merchant == "Hussain Ali")
    #expect(transactions.first?.isSelfTransfer == false)
    #expect(transactions.first?.lending?.owedMinor == 100)
  }

  @Test("keeps an unnamed transfer unnamed when only its amount is edited, so a later slip still names it") func keepsUnnamedAfterEdit() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.TRANSFER_SMS, Self.SMS_AT)
    let texted = try listTransactions(db)[0]
    #expect(texted.merchant == "MIB transfer")
    #expect(texted.isNamedTransfer == false)

    try editTransaction(db, texted.id, TransactionEdit(merchant: "", currency: "MVR", amountMinor: 100))
    try logSlipTransfer(db, Self.MIB_SLIP)

    let transactions = try listTransactions(db)
    #expect(transactions.count == 1)
    #expect(transactions.first?.id == texted.id)
    #expect(transactions.first?.merchant == "Hussain Ali")
    #expect(transactions.first?.isNamedTransfer == true)
  }

  @Test("makes a transfer a self transfer, dropping its lending, and back") func togglesSelfTransfer() throws {
    let db = try migratedDatabase()
    try ingestSms(db, Self.TRANSFER_SMS, Self.SMS_AT)
    let transfer = try listTransactions(db)[0]
    try markAsLent(db, transfer.id)

    try setSelfTransfer(db, transfer.id, true)
    var transactions = try listTransactions(db)
    #expect(transactions.count == 1)
    #expect(transactions.first?.isSelfTransfer == true)
    #expect(transactions.first?.lending == nil)

    try setSelfTransfer(db, transfer.id, false)
    transactions = try listTransactions(db)
    #expect(transactions.map(\.isSelfTransfer) == [false])
  }

  @Test("refuses to mark a purchase as a self transfer") func refusesSelfTransferPurchase() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    let purchase = try listTransactions(db)[0]
    expectError(containing: "Only transfers") { try setSelfTransfer(db, purchase.id, true) }
  }

  @Test("logs a pasted transfer SMS") func logsPastedTransfer() throws {
    let db = try migratedDatabase()
    #expect(try logPastedSms(db, Self.TRANSFER_SMS, Self.SMS_AT) == .logged)
  }

  @Test("drops MIB one-time passwords instead of asking you to review them") func dropsMibPasswords() throws {
    let db = try migratedDatabase()
    try ingestSms(db, "Your FaisaMobile OTP is 123456\n\nPlease don’t share it with anybody.", Self.SMS_AT)
    #expect(try listUnrecognizedSms(db) == [])
  }

  // MARK: migrations

  @Test("keeps transactions, lendings and repayments when transfers can come from slips") func migratesFromV7() throws {
    let v7 = try databaseAtVersion(7)
    try v7.run("INSERT INTO sms_messages (id, body, received_at) VALUES (1, ?, ?)", BML_SMS, utcIsoTimestamp(RECEIVED_AT))
    try reparseUnrecognizedSms(v7)
    try addCashTransaction(v7, CashEntry(merchant: "Ali", currency: "MVR", amountMinor: 5000, category: .food, occurredAt: RECEIVED_AT))
    try v7.run("INSERT INTO loans (transaction_id) VALUES (1)")
    try v7.run("INSERT INTO loan_returns (loan_id, returned_at, amount_minor) VALUES (1, '2026-11-23T14:00:00+05:00', 1000)")
    let before = try transactionRows(v7)

    try migrateDatabase(v7)

    #expect(try transactionRows(v7) == before)
    #expect(before.count == 2)
    let transactions = try listTransactions(v7)
    #expect(transactions.count == 2)
    #expect(transactions.first?.isSelfTransfer == false)
    #expect(transactions.last?.lending?.repaidMinor == 1000)
    #expect(try listRepayments(v7, 1).count == 1)
  }

  @Test("runs beforeMigrating once before pending migrations, only for a database that already has data") func runsBeforeMigrating() throws {
    var calls = 0
    let fresh = try SQLiteConnection.inMemory()
    try migrateDatabase(fresh, beforeMigrating: { _ in calls += 1 })
    try migrateDatabase(fresh, beforeMigrating: { _ in calls += 1 })
    #expect(calls == 0)

    let older = try SQLiteConnection.inMemory()
    try older.execute(migrations[0])
    try older.execute("PRAGMA user_version = 1")
    var versionSeen: [Int] = []
    try migrateDatabase(older, beforeMigrating: { _ in
      versionSeen.append(try older.first("PRAGMA user_version")!.int("user_version"))
    })
    #expect(versionSeen == [1])
  }

  @Test("keeps card transactions when upgrading from the first schema") func migratesFromFirstSchema() throws {
    let legacy = try SQLiteConnection.inMemory()
    try legacy.execute(
      """
      CREATE TABLE sms_messages (id INTEGER PRIMARY KEY, body TEXT NOT NULL UNIQUE, received_at TEXT NOT NULL);
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY,
        sms_id INTEGER NOT NULL UNIQUE REFERENCES sms_messages (id) ON DELETE CASCADE,
        bank TEXT NOT NULL, card_last4 TEXT NOT NULL, occurred_at TEXT NOT NULL, currency TEXT NOT NULL,
        amount_minor INTEGER NOT NULL, merchant TEXT NOT NULL, merchant_country TEXT, reference_no TEXT,
        approval_code TEXT NOT NULL
      );
      INSERT INTO sms_messages VALUES (1, 'sms', '2026-11-21T14:00:30.000Z');
      INSERT INTO transactions VALUES (7, 1, 'BML', '2207', '2026-11-21T19:00:21+05:00', 'MVR', 30000, 'STOCKMAN', NULL, 'x', 'y');
      PRAGMA user_version = 1;
      """
    )

    try migrateDatabase(legacy)

    #expect(
      try listTransactions(legacy) == [
        StoredTransaction(
          id: 7,
          occurredAt: "2026-11-21T19:00:21+05:00",
          currency: "MVR",
          amountMinor: 30000,
          merchant: "STOCKMAN",
          category: .other,
          lending: nil,
          isSelfTransfer: false,
          hasSms: true,
          householdVisibility: nil,
          householdRecordName: nil,
          kind: .card(
            StoredTransaction.Card(
              bank: .BML, merchantInSms: "STOCKMAN", merchantCountry: nil, referenceNo: "x", cardLast4: "2207", approvalCode: "y"
            )
          )
        )
      ]
    )
  }

  @Test("keeps lendings and their repayments when card details become optional") func migratesFromV5() throws {
    let v5 = try databaseAtVersion(5)
    try v5.execute(
      """
      INSERT INTO sms_messages VALUES (1, 'sms', '2026-11-21T14:00:30.000Z');
      INSERT INTO transactions VALUES
        (7, 1, 'card', 'BML', '2207', '2026-11-21T19:00:21+05:00', 'MVR', 30000, 'STOCKMAN', NULL, 'x', 'y', 'food'),
        (8, NULL, 'cash', NULL, NULL, '2026-11-22T10:00:00+05:00', 'MVR', 5000, 'Ali', NULL, NULL, NULL, 'other');
      """
    )
    try v5.run("INSERT INTO loans (transaction_id) VALUES (7)")
    try v5.run("INSERT INTO loan_returns (loan_id, returned_at, amount_minor) VALUES (7, '2026-11-23T14:00:00+05:00', 1000)")
    let before = try transactionRows(v5)

    try migrateDatabase(v5)

    #expect(try transactionRows(v5) == before)
    let lent = try listTransactions(v5).first { $0.id == 7 }
    #expect(lent?.category == .food)
    #expect(lent?.lending?.repaidMinor == 1000)
    #expect(try listRepayments(v5, 7).count == 1)
    try deleteTransaction(v5, 7)
    #expect(try v5.first("SELECT COUNT(*) AS n FROM lending_repayments")?.int("n") == 0)
  }

  @Test("keeps every SMS and marks none as pasted when the pasted flag is added") func migratesFromV6() throws {
    let v6 = try databaseAtVersion(6)
    try v6.run("INSERT INTO sms_messages VALUES (1, ?, ?)", BML_SMS, utcIsoTimestamp(RECEIVED_AT))
    try reparseUnrecognizedSms(v6)
    try v6.run("INSERT INTO loans (transaction_id) VALUES (1)")
    let before = try transactionRows(v6)

    try migrateDatabase(v6)

    #expect(try transactionRows(v6) == before)
    let transactions = try listTransactions(v6)
    #expect(transactions.map(\.merchant) == ["STOCKMAN"])
    #expect(transactions.first?.lending?.owedMinor == 30000)
    #expect(
      try v6.rows("SELECT id, body, received_at, was_pasted FROM sms_messages") == [
        Row(names: ["id", "body", "received_at", "was_pasted"], values: [.integer(1), .text(BML_SMS), .text(utcIsoTimestamp(RECEIVED_AT)), .integer(0)])
      ]
    )
  }

  @Test("renames loans to lendings and keeps every lending, repayment and cascade") func migratesFromV9() throws {
    let v9 = try databaseAtVersion(9)
    try v9.run("INSERT INTO sms_messages VALUES (1, ?, ?, 0)", BML_SMS, utcIsoTimestamp(RECEIVED_AT))
    try reparseUnrecognizedSms(v9)
    try addCashTransaction(v9, CashEntry(merchant: "Ali", currency: "MVR", amountMinor: 5000, category: .food, occurredAt: RECEIVED_AT))
    try addCashTransaction(v9, CashEntry(merchant: "Sam", currency: "USD", amountMinor: 2000, category: .other, occurredAt: RECEIVED_AT))
    try v9.execute(
      """
      INSERT INTO loans (transaction_id) VALUES (1), (2), (3);
      INSERT INTO loan_returns (id, loan_id, returned_at, amount_minor) VALUES
        (1, 1, '2026-11-23T14:00:00+05:00', 1000),
        (2, 1, '2026-11-24T14:00:00+05:00', 2000),
        (3, 3, '2026-11-25T14:00:00+05:00', 2000);
      """
    )
    let transactionsBefore = try transactionRows(v9)
    let lendingsBefore = try v9.rows("SELECT transaction_id FROM loans ORDER BY transaction_id")
    let repaymentsBefore = try v9.rows("SELECT id, loan_id AS lending_id, returned_at AS repaid_at, amount_minor FROM loan_returns ORDER BY id")

    try migrateDatabase(v9)

    #expect(try v9.first("PRAGMA user_version")?.int("user_version") == migrations.count)
    #expect(try transactionRows(v9) == transactionsBefore)
    #expect(try v9.rows("SELECT transaction_id FROM lendings ORDER BY transaction_id") == lendingsBefore)
    #expect(try v9.rows("SELECT id, lending_id, repaid_at, amount_minor FROM lending_repayments ORDER BY id") == repaymentsBefore)
    #expect(try v9.rows("SELECT name FROM sqlite_master WHERE name LIKE '%loan%'") == [])
    #expect(try v9.rows("PRAGMA foreign_key_check") == [])
    #expect(try listRepayments(v9, 1).count == 2)
    let fullyRepaid = try listTransactions(v9).first { $0.id == 3 }
    #expect(fullyRepaid?.lending?.repaidMinor == 2000)
    #expect(fullyRepaid?.lending?.owedMinor == 0)

    try deleteTransaction(v9, 1)
    #expect(try v9.rows("SELECT lending_id FROM lending_repayments").map { $0.int("lending_id") } == [3])
    #expect(try v9.rows("SELECT transaction_id FROM lendings ORDER BY transaction_id").map { $0.int("transaction_id") } == [2, 3])
  }

  @Test("adds the household columns and tables without touching existing transactions") func migratesFromV10() throws {
    let v10 = try databaseAtVersion(10)
    try v10.run("INSERT INTO sms_messages VALUES (1, ?, ?, 0)", BML_SMS, utcIsoTimestamp(RECEIVED_AT))
    try reparseUnrecognizedSms(v10)
    try addCashTransaction(v10, CashEntry(merchant: "Ali", currency: "MVR", amountMinor: 5000, category: .food, occurredAt: RECEIVED_AT))
    try v10.execute("INSERT INTO lendings (transaction_id) VALUES (2)")
    let transactionsBefore = try transactionRows(v10)

    try migrateDatabase(v10)

    #expect(try transactionRows(v10) == transactionsBefore)
    let householdColumns = try v10.rows("SELECT household_visibility, household_record_name FROM transactions")
    #expect(householdColumns.count == 2)
    #expect(householdColumns.allSatisfy { $0.values == [.null, .null] })
    #expect(try v10.rows("SELECT transaction_id FROM lendings").map { $0.int("transaction_id") } == [2])
    #expect(
      try v10.rows("SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE 'household%' ORDER BY name").map { $0.string("name") } == [
        "household", "household_entries", "household_members", "household_ratios",
      ]
    )
    #expect(try v10.rows("PRAGMA foreign_key_check") == [])
  }

  @Test("migrates an already migrated database without changes") func migratesTwice() throws {
    let db = try migratedDatabase()
    try ingestSms(db, BML_SMS, RECEIVED_AT)
    try migrateDatabase(db)
    #expect(try listTransactions(db).count == 1)
  }

  @Test("refuses to open a database from a newer build") func refusesNewerSchema() throws {
    let db = try migratedDatabase()
    try db.execute("PRAGMA user_version = 99")
    expectError(containing: "newer than this build supports") { try migrateDatabase(db) }
  }
}
