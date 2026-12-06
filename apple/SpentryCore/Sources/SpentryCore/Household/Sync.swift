import Foundation

/// Turns transactions into entries and hands every changed record to the cloud's outbox.
public func pushHousehold(_ db: Database, _ cloud: some HouseholdSyncCloud) async throws {
  _ = try await db.run { try reconcileHousehold($0) }
  let outgoing = try await db.run { try collectOutgoing($0) }
  if outgoing.isEmpty { return }
  try await cloud.enqueue(outgoing)
  try await db.run { try markHandedOff($0, outgoing) }
}

/// Entries leave the inbox only once applied, so a crash in between replays them, which is harmless.
public func drainHouseholdInbox(_ db: Database, _ cloud: some HouseholdSyncCloud) async throws {
  let entries = try await cloud.inbox()
  if entries.isEmpty { return }
  let endedAt = entries.firstIndex { if case .ended = $0 { true } else { false } }
  // What arrives while joining waits for this phone's household to exist.
  if endedAt == nil, try await db.run({ try getHousehold($0) }) == nil { return }
  let batch = endedAt.map { Array(entries[..<$0]) } ?? entries

  let changes = batch.compactMap(toInboundChange)
  try await db.run { try applyInbound($0, changes) }
  if endedAt != nil { try await db.run { try endHousehold($0) } }
  try await cloud.removeInboxEntries(entries[..<(endedAt.map { $0 + 1 } ?? entries.count)].map(\.id))
  if endedAt != nil { try await drainHouseholdInbox(db, cloud) }
}

/// Brings this phone's household in line with the cloud's, after a crash between the two or a lost account.
public func alignWithCloud(_ db: Database, _ cloud: some HouseholdSyncCloud) async throws {
  async let cloudStateResult = cloud.state()
  async let householdResult = db.run { try getHousehold($0) }
  let (cloudState, household) = try await (cloudStateResult, householdResult)
  if cloudState == nil, household != nil { try await db.run { try endHousehold($0) } }
  if let cloudState, household == nil || household?.myMemberId != cloudState.myMemberId {
    if household != nil { try await db.run { try endHousehold($0) } }
    try await db.run {
      try startHousehold(
        $0, name: "Household", myMemberId: cloudState.myMemberId, isHead: cloudState.role == .owner, myDisplayName: ""
      )
    }
  }
}

private func toInboundChange(_ entry: CloudInboxEntry) -> InboundChange? {
  switch entry {
  case .ended: nil
  case .roster(_, let members): .roster(members: members)
  case .record(_, let recordType, let recordName, let payload):
    .record(HouseholdRecord(recordType: recordType, recordName: recordName, payload: payload))
  }
}
