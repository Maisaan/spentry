import Testing
@testable import SpentryCore

private actor FakeCloud: HouseholdSyncCloud {
  private let cloudState: HouseholdCloudState?
  var outbox: [OutgoingRecord] = []
  var entries: [CloudInboxEntry] = []
  private var failsNextEnqueue = false

  init(state: HouseholdCloudState? = nil) {
    cloudState = state
  }

  func setEntries(_ entries: [CloudInboxEntry]) {
    self.entries = entries
  }

  func failNextEnqueue() {
    failsNextEnqueue = true
  }

  func state() async throws -> HouseholdCloudState? {
    cloudState
  }

  func enqueue(_ records: [OutgoingRecord]) async throws {
    if failsNextEnqueue {
      failsNextEnqueue = false
      throw SpentryError("disk full")
    }
    outbox.append(contentsOf: records)
  }

  func inbox() async throws -> [CloudInboxEntry] {
    entries
  }

  func removeInboxEntries(_ ids: [String]) async throws {
    entries.removeAll { ids.contains($0.id) }
  }
}

private struct UnreadableCloud: HouseholdSyncCloud {
  func state() async throws -> HouseholdCloudState? { throw SpentryError("The household settings couldn't be read.") }
  func enqueue(_ records: [OutgoingRecord]) async throws {}
  func inbox() async throws -> [CloudInboxEntry] { [] }
  func removeInboxEntries(_ ids: [String]) async throws {}
}

private let bothJoined = CloudInboxEntry.roster(id: "1", members: [
  RosterMember(memberId: "a", isHead: true, isActive: true),
  RosterMember(memberId: "b", isHead: false, isActive: true),
])

private func makeDatabase() throws -> Database {
  let connection = try SQLiteConnection.inMemory()
  try migrateDatabase(connection)
  try startHousehold(connection, name: "Home", myMemberId: "a", isHead: true, myDisplayName: "Aisha")
  return Database(connection: connection)
}

@Suite("household sync") struct SyncTests {
  @Test("hands new entries to the cloud once, and again if handing them over failed")
  func handsEntriesOverOnce() async throws {
    let db = try makeDatabase()
    let cloud = FakeCloud()
    await cloud.setEntries([bothJoined])
    try await drainHouseholdInbox(db, cloud)
    try await db.run {
      try addCashTransaction(
        $0, CashEntry(merchant: "Groceries", currency: "MVR", amountMinor: 60000, category: .groceries, occurredAt: nowMs())
      )
    }

    await cloud.failNextEnqueue()
    do {
      try await pushHousehold(db, cloud)
      Issue.record("Expected pushing to fail")
    } catch {
      #expect(describeError(error).contains("disk full"))
    }
    try await pushHousehold(db, cloud)
    try await pushHousehold(db, cloud)

    #expect(await cloud.outbox.map(\.recordType) == [.Entry, .Member, .Settings])
    #expect(await cloud.entries == [])
  }

  @Test("ends the household when the cloud says so, and keeps what came after for the next one")
  func endsWhenCloudSaysSo() async throws {
    let db = try makeDatabase()
    let cloud = FakeCloud()
    await cloud.setEntries([
      bothJoined,
      .ended(id: "2"),
      .record(id: "3", recordType: .Entry, recordName: "Entry-x", payload: nil),
    ])
    try await drainHouseholdInbox(db, cloud)

    #expect(try await db.run { try getHousehold($0) } == nil)
    #expect(try await db.run { try listHouseholdEntries($0) } == [])
    #expect(await cloud.entries.map(\.id) == ["3"])

    try await db.run { try startHousehold($0, name: "Next", myMemberId: "a", isHead: false, myDisplayName: "Aisha") }
    try await drainHouseholdInbox(db, cloud)
    #expect(await cloud.entries == [])
  }

  @Test("follows the cloud when the two disagree")
  func followsTheCloud() async throws {
    let db = try makeDatabase()
    try await alignWithCloud(db, FakeCloud(state: nil))
    #expect(try await db.run { try getHousehold($0) } == nil)

    try await alignWithCloud(db, FakeCloud(state: HouseholdCloudState(role: .participant, myMemberId: "b")))
    let household = try #require(try await db.run { try getHousehold($0) })
    #expect(household.myMemberId == "b")
    #expect(household.isHead == false)
  }

  @Test("keeps the household when the cloud's state can't be read")
  func keepsTheHouseholdWhenTheCloudStateIsUnreadable() async throws {
    let db = try makeDatabase()
    await #expect(throws: SpentryError("The household settings couldn't be read.")) {
      try await alignWithCloud(db, UnreadableCloud())
    }
    #expect(try await db.run { try getHousehold($0) }?.myMemberId == "a")
  }
}
