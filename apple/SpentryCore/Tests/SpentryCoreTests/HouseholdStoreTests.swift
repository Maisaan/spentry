import Foundation
import Testing
@testable import SpentryCore

private let bmlSms =
  "Transaction from 2207 on 21/11/26 at 19:00:21 for MVR300.00 at STOCKMAN was processed. Reference No:xxxx, Approval Code:xxx."
private let mibTransferSms =
  "Fund Transfer from your account 90103***91000 for MVR 1.00 was processed on 04/12/2026 18:08:29. Ref. no. 123-456"
private let activatedAt = utcEpochMs(year: 2026, monthIndex: 11, day: 1)
private let bothJoined = InboundChange.roster(members: [
  RosterMember(memberId: "a", isHead: true, isActive: true),
  RosterMember(memberId: "b", isHead: false, isActive: true),
])

private final class Fixture {
  let db: SQLiteConnection
  private var names = 0

  init() throws {
    db = try SQLiteConnection.inMemory()
    try migrateDatabase(db)
  }

  func nextName() -> String {
    names += 1
    return "Entry-\(names)"
  }

  func addCash(_ merchant: String, _ amountMinor: Int) throws -> Int {
    try addCashTransaction(
      db,
      CashEntry(
        merchant: merchant, currency: "MVR", amountMinor: amountMinor, category: .groceries,
        occurredAt: utcEpochMs(year: 2026, monthIndex: 11, day: 2, hour: 10)
      )
    )
    return try db.first("SELECT MAX(id) AS id FROM transactions")!.int("id")
  }

  func startAsHead() throws {
    try startHousehold(db, name: "Home", myMemberId: "a", isHead: true, myDisplayName: "Aisha")
  }
}

@Suite("household store") struct HouseholdStoreTests {
  @Test("keeps everything private until a second person joins, and older history private after")
  func keepsPrivateUntilSecondPersonJoins() throws {
    let f = try Fixture()
    let before = try f.addCash("Old rent", 500000)
    try f.startAsHead()
    #expect(try reconcileHousehold(f.db, newRecordName: f.nextName) == false)

    try applyInbound(f.db, [bothJoined], now: activatedAt)
    let after = try f.addCash("Groceries", 60000)
    try reconcileHousehold(f.db, newRecordName: f.nextName)

    #expect(try getHousehold(f.db)?.activatedAt == isoString(activatedAt))
    #expect(try transactionHouseholdState(f.db, before) == TransactionHouseholdState(isVisible: false, entry: nil))
    let state = try #require(try transactionHouseholdState(f.db, after))
    #expect(state.isVisible)
    let entry = try #require(state.entry)
    #expect(entry.recordName == "Entry-1")
    #expect(entry.title == "Groceries")
    #expect(entry.amountMinor == 60000)
    #expect(entry.memberName == "Aisha")
    #expect(entry.isMine)
    #expect(entry.split == nil)
    #expect(try reconcileHousehold(f.db, newRecordName: f.nextName) == false)
  }

  @Test("keeps an SMS that arrived before the household private, even when it is read later")
  func keepsEarlierSmsPrivate() throws {
    let f = try Fixture()
    try f.startAsHead()
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    try ingestSms(f.db, bmlSms, utcEpochMs(year: 2026, monthIndex: 10, day: 21, hour: 14, second: 30))
    try ingestSms(
      f.db, bmlSms.replacingOccurrences(of: "19:00:21", with: "19:05:00"),
      utcEpochMs(year: 2026, monthIndex: 11, day: 3, hour: 14, second: 30)
    )
    try reconcileHousehold(f.db, newRecordName: f.nextName)

    #expect(try listHouseholdEntries(f.db).map(\.occurredAt) == ["2026-11-21T19:05:00+05:00"])
  }

  @Test func listsEveryEntryWithoutAMonthAndOnlyThatMonthsWithOne() throws {
    let f = try Fixture()
    try f.startAsHead()
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    try ingestSms(
      f.db, bmlSms.replacingOccurrences(of: "21/11/26", with: "03/12/26"), utcEpochMs(year: 2026, monthIndex: 11, day: 3, hour: 14)
    )
    try reconcileHousehold(f.db, newRecordName: f.nextName)

    #expect(try listHouseholdEntries(f.db).map(\.occurredAt) == ["2026-12-03T19:00:21+05:00"])
    #expect(try listHouseholdEntries(f.db, month: "2026-12").map(\.occurredAt) == ["2026-12-03T19:00:21+05:00"])
    #expect(try listHouseholdEntries(f.db, month: "2026-11") == [])
  }

  @Test("never shows self transfers, and takes an entry back when it is hidden or deleted")
  func takesEntriesBack() throws {
    let f = try Fixture()
    try f.startAsHead()
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    let groceries = try f.addCash("Groceries", 60000)
    let dinner = try f.addCash("Dinner", 30000)
    try reconcileHousehold(f.db, newRecordName: f.nextName)
    try markHandedOff(f.db, try collectOutgoing(f.db))

    try setHouseholdVisibility(f.db, groceries, false)
    try deleteTransaction(f.db, dinner)
    try reconcileHousehold(f.db, newRecordName: f.nextName)
    let outgoing = try collectOutgoing(f.db)
    #expect(outgoing.filter { $0.recordType == .Entry } == [
      OutgoingRecord(recordType: .Entry, recordName: "Entry-1", revision: 2, payload: nil),
      OutgoingRecord(recordType: .Entry, recordName: "Entry-2", revision: 2, payload: nil),
    ])
    try markHandedOff(f.db, outgoing)
    #expect(try f.db.rows("SELECT record_name FROM household_entries").isEmpty)

    try setHouseholdVisibility(f.db, groceries, true)
    let recordName = try #require(try transactionHouseholdState(f.db, groceries)?.entry?.recordName)
    #expect(recordName.wholeMatch(of: /Entry-[0-9a-f]{32}/) != nil)
  }

  @Test("drops an entry that never left the phone without sending a deletion")
  func dropsUnsentEntry() throws {
    let f = try Fixture()
    try f.startAsHead()
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    let groceries = try f.addCash("Groceries", 60000)
    try reconcileHousehold(f.db, newRecordName: f.nextName)
    try setHouseholdVisibility(f.db, groceries, false)

    #expect(try collectOutgoing(f.db).filter { $0.recordType == .Entry } == [])
  }

  @Test("shows transfers by their bank name, but never self transfers")
  func showsTransfersByBankName() throws {
    let f = try Fixture()
    try f.startAsHead()
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    try ingestSms(f.db, mibTransferSms, utcEpochMs(year: 2026, monthIndex: 11, day: 4, hour: 13, minute: 8, second: 35))
    try reconcileHousehold(f.db, newRecordName: f.nextName)
    #expect(try listHouseholdEntries(f.db).map { [$0.title, $0.kind.rawValue] } == [["MIB transfer", "transfer"]])

    try setSelfTransfer(f.db, 1, true)
    try reconcileHousehold(f.db, newRecordName: f.nextName)
    #expect(try listHouseholdEntries(f.db) == [])
  }

  @Test("splits a shared expense by the head’s ratio and keeps that split when the ratio changes")
  func splitsByHeadsRatio() throws {
    let f = try Fixture()
    try f.startAsHead()
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    try saveRatio(f.db, ["a": 6000, "b": 4000])
    let rent = try f.addCash("Rent", 400000)

    try setShared(f.db, rent, true)
    try saveRatio(f.db, ["a": 5000, "b": 5000])
    #expect(
      try transactionHouseholdState(f.db, rent)?.entry?.split
        == Split(ratio: ["a": 6000, "b": 4000], shares: ["a": 240000, "b": 160000], paid: [])
    )

    try editTransaction(f.db, rent, TransactionEdit(merchant: "Rent", currency: "MVR", amountMinor: 400001))
    try reconcileHousehold(f.db, newRecordName: f.nextName)
    #expect(try transactionHouseholdState(f.db, rent)?.entry?.split?.shares == ["a": 240001, "b": 160000])

    let entry = try #require(try transactionHouseholdState(f.db, rent)?.entry)
    try setSharePaid(f.db, entry.recordName, "b", true)
    #expect(try transactionHouseholdState(f.db, rent)?.entry?.split?.paid == ["b"])
  }

  @Test("won’t share money you lent, and drops the split once it is marked lent")
  func wontShareLentMoney() throws {
    let f = try Fixture()
    try f.startAsHead()
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    let loan = try f.addCash("Ali", 10000)
    try setShared(f.db, loan, true)

    try markAsLent(f.db, loan)
    try addRepayment(f.db, loan, RepaymentEntry(amountMinor: 4000, repaidAt: utcEpochMs(year: 2026, monthIndex: 11, day: 3, hour: 10)))
    try reconcileHousehold(f.db, newRecordName: f.nextName)
    let entry = try #require(try transactionHouseholdState(f.db, loan)?.entry)
    #expect(entry.split == nil)
    #expect(entry.lentRepaidMinor == 4000)
    expectError(containing: "lent") { try setShared(f.db, loan, true) }
  }

  @Test("refuses to share before the household can see it")
  func refusesToShareBeforeVisible() throws {
    let f = try Fixture()
    let coffee = try f.addCash("Coffee", 5000)
    expectError(containing: "visible") { try setShared(f.db, coffee, true) }
  }

  @Test("only lets the head change the ratio, and only to one covering everyone")
  func onlyHeadChangesRatio() throws {
    let f = try Fixture()
    try startHousehold(f.db, name: "Home", myMemberId: "b", isHead: false, myDisplayName: "Bilal")
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    expectError(containing: "head") { try saveRatio(f.db, ["a": 5000, "b": 5000]) }

    try endHousehold(f.db)
    try f.startAsHead()
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    expectError(containing: "100%") { try saveRatio(f.db, ["a": 10000]) }
  }

  @Test("sends your member record, the head’s settings and entries once each revision")
  func sendsEachRevisionOnce() throws {
    let f = try Fixture()
    try f.startAsHead()
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    _ = try f.addCash("Groceries", 60000)
    try reconcileHousehold(f.db, newRecordName: f.nextName)

    let outgoing = try collectOutgoing(f.db)
    #expect(outgoing.map { "\($0.recordType.rawValue) \($0.recordName) \($0.revision)" } == [
      "Entry Entry-1 1",
      "Member Member-a 1",
      "Settings Settings 1",
    ])
    #expect(
      outgoing[0].payload
        == #"{"amountMinor":60000,"category":"groceries","currency":"MVR","kind":"cash","lentRepaidMinor":null,"memberId":"a","occurredAt":"2026-12-02T15:00:00+05:00","split":null,"title":"Groceries","v":1}"#
    )
    try markHandedOff(f.db, outgoing)
    #expect(try collectOutgoing(f.db) == [])

    try setMyDisplayName(f.db, " Aish ")
    #expect(try collectOutgoing(f.db) == [
      OutgoingRecord(
        recordType: .Member, recordName: "Member-a", revision: 2, payload: #"{"displayName":"Aish","memberId":"a","v":1}"#
      )
    ])
  }

  @Test("applies what others send, keeps its own copies, and follows the roster")
  func appliesWhatOthersSend() throws {
    let f = try Fixture()
    try startHousehold(f.db, name: "Invite", myMemberId: "b", isHead: false, myDisplayName: "Bilal")
    let remoteEntry =
      #"{"v":1,"memberId":"a","occurredAt":"2026-12-02T15:00:00+05:00","kind":"card","currency":"MVR","amountMinor":60000,"title":"Groceries","category":"groceries","split":{"ratio":{"a":5000,"b":5000},"shares":{"a":30000,"b":30000},"paid":[]},"lentRepaidMinor":null}"#
    try applyInbound(
      f.db,
      [
        .record(HouseholdRecord(recordType: .Settings, recordName: "Settings", payload: #"{"v":1,"name":"Home","ratio":{"a":7000,"b":3000}}"#)),
        .record(HouseholdRecord(recordType: .Member, recordName: "Member-a", payload: #"{"v":1,"memberId":"a","displayName":"Aisha"}"#)),
        .record(HouseholdRecord(recordType: .Member, recordName: "Member-b", payload: #"{"v":1,"memberId":"b","displayName":"Old name"}"#)),
        .record(HouseholdRecord(recordType: .Entry, recordName: "Entry-x", payload: remoteEntry)),
        bothJoined,
      ],
      now: activatedAt
    )

    #expect(
      try getHousehold(f.db)
        == Household(
          name: "Home",
          myMemberId: "b",
          isHead: false,
          activatedAt: isoString(activatedAt),
          members: [
            HouseholdMember(memberId: "a", displayName: "Aisha", isHead: true, isActive: true),
            HouseholdMember(memberId: "b", displayName: "Bilal", isHead: false, isActive: true),
          ],
          savedRatio: ["a": 7000, "b": 3000],
          ratio: ["a": 7000, "b": 3000]
        )
    )
    let entries = try listHouseholdEntries(f.db)
    try #require(entries.count == 1)
    #expect(entries[0].recordName == "Entry-x")
    #expect(entries[0].memberName == "Aisha")
    #expect(entries[0].isMine == false)
    #expect(entries[0].split?.shares == ["a": 30000, "b": 30000])

    try applyInbound(f.db, [
      .record(HouseholdRecord(recordType: .Entry, recordName: "Entry-x", payload: nil)),
      .roster(members: [RosterMember(memberId: "a", isHead: true, isActive: true)]),
    ])
    #expect(try listHouseholdEntries(f.db) == [])
    #expect(try getHousehold(f.db)?.members.map { "\($0.memberId) \($0.isActive)" } == ["a true", "b true"])
  }

  @Test("ignores a record of its own coming back")
  func ignoresOwnRecord() throws {
    let f = try Fixture()
    try f.startAsHead()
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    _ = try f.addCash("Groceries", 60000)
    try reconcileHousehold(f.db, newRecordName: f.nextName)
    try applyInbound(f.db, [.record(HouseholdRecord(recordType: .Entry, recordName: "Entry-1", payload: nil))])
    #expect(try listHouseholdEntries(f.db).count == 1)
  }

  @Test("stops at a record from a newer version instead of skipping it")
  func stopsAtNewerVersion() throws {
    let f = try Fixture()
    try f.startAsHead()
    expectError(containing: "newer version") {
      try applyInbound(f.db, [.record(HouseholdRecord(recordType: .Member, recordName: "Member-b", payload: #"{"v":2}"#))])
    }
  }

  @Test("forgets the household and every visibility choice when it ends")
  func forgetsOnEnd() throws {
    let f = try Fixture()
    try f.startAsHead()
    try applyInbound(f.db, [bothJoined], now: activatedAt)
    let groceries = try f.addCash("Groceries", 60000)
    try reconcileHousehold(f.db, newRecordName: f.nextName)

    try endHousehold(f.db)
    #expect(try getHousehold(f.db) == nil)
    #expect(
      try f.db.rows("SELECT household_visibility, household_record_name FROM transactions WHERE id = ?", groceries).map(\.values)
        == [[.null, .null]]
    )
    #expect(try f.db.rows("SELECT * FROM household_entries").isEmpty)
  }
}
