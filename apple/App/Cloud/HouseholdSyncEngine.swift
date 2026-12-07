import CloudKit
import Foundation
import SpentryCore
import os

enum HouseholdSyncError: LocalizedError {
  case noHousehold
  case alreadyInHousehold
  case notOwner
  case noPendingInvite
  case shareMissing

  var errorDescription: String? {
    switch self {
    case .noHousehold: return "This phone isn't in a household."
    case .alreadyInHousehold: return "Leave your current household first."
    case .notOwner: return "Only the head of the household can invite people."
    case .noPendingInvite: return "That invite is no longer waiting."
    case .shareMissing: return "The household's invite link is missing. Try again in a moment."
    }
  }
}

/// One household at a time: the owner syncs its private database, everyone else the shared one.
actor HouseholdSyncEngine: CKSyncEngineDelegate {
  static let shared = HouseholdSyncEngine()
  static let containerIdentifier = "iCloud.com.maisaan.spentry"
  static let payloadKey = "payload"

  let container = CKContainer(identifier: containerIdentifier)
  private var engine: CKSyncEngine?
  private var config: HouseholdConfig?
  private var sentRevisions: [String: Int] = [:]
  private var lastRoster: [HouseholdRosterMember]?
  private let log = Logger(category: "HouseholdSync")

  /// Throws when the saved household can't be read, so that's never mistaken for having no household.
  func startIfConfigured() throws {
    guard engine == nil, let saved = try HouseholdSyncStore.config() else { return }
    try start(with: saved)
  }

  func currentConfig() throws -> HouseholdConfig? {
    try startIfConfigured()
    return config
  }

  func accountStatus() async throws -> CloudAccountStatus {
    switch try await container.accountStatus() {
    case .available: return .available
    case .noAccount: return .noAccount
    case .restricted: return .restricted
    case .temporarilyUnavailable: return .temporarilyUnavailable
    case .couldNotDetermine: return .couldNotDetermine
    @unknown default: return .couldNotDetermine
    }
  }

  func createHousehold(name: String) async throws -> HouseholdConfig {
    try startIfConfigured()
    guard config == nil else { throw HouseholdSyncError.alreadyInHousehold }
    let myMemberId = try await container.userRecordID().recordName
    let zoneID = CKRecordZone.ID(zoneName: "Household-\(UUID().uuidString)", ownerName: CKCurrentUserDefaultName)
    let database = container.privateCloudDatabase
    _ = try await database.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])
    let share = CKShare(recordZoneID: zoneID)
    share[CKShare.SystemFieldKey.title] = name as CKRecordValue
    share.publicPermission = .none
    _ = try await database.modifyRecords(saving: [share], deleting: [])

    let created = HouseholdConfig(
      role: .owner, zoneName: zoneID.zoneName, zoneOwnerName: zoneID.ownerName, myMemberId: myMemberId)
    try HouseholdSyncStore.clearInbox()
    try HouseholdSyncStore.saveConfig(created)
    try start(with: created)
    return created
  }

  func ownerShare() async throws -> CKShare {
    guard let config else { throw HouseholdSyncError.noHousehold }
    guard config.role == .owner else { throw HouseholdSyncError.notOwner }
    let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: config.zoneID)
    guard let share = try await container.privateCloudDatabase.record(for: shareID) as? CKShare else {
      throw HouseholdSyncError.shareMissing
    }
    return share
  }

  func accept(_ metadata: CKShare.Metadata) async throws -> (config: HouseholdConfig, householdName: String) {
    try startIfConfigured()
    guard config == nil else { throw HouseholdSyncError.alreadyInHousehold }
    let myMemberId = try await container.userRecordID().recordName
    let share = try await container.accept(metadata)
    let zoneID = share.recordID.zoneID
    let joined = HouseholdConfig(
      role: .participant, zoneName: zoneID.zoneName, zoneOwnerName: zoneID.ownerName, myMemberId: myMemberId)
    try HouseholdSyncStore.clearInbox()
    try HouseholdSyncStore.saveConfig(joined)
    try start(with: joined)
    emitRoster(from: share)
    return (joined, share[CKShare.SystemFieldKey.title] as? String ?? "Household")
  }

  /// The owner deletes the household for everyone; anyone else just leaves it.
  func leave() async throws {
    try startIfConfigured()
    guard let config else { return }
    let database = config.role == .owner ? container.privateCloudDatabase : container.sharedCloudDatabase
    do {
      _ = try await database.modifyRecordZones(saving: [], deleting: [config.zoneID])
    } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
      // Already gone, which is what leaving wants.
    }
    try forgetHousehold(notifyApp: false)
  }

  /// When the owner stops sharing from the system sheet, the household ends for everyone.
  func ownerStoppedSharing() async {
    do {
      try await leave()
      try HouseholdSyncStore.addToInbox { HouseholdInboxEntry(id: $0, kind: .ended) }
      CloudKitHousehold.eventBroadcast.send(.inboxChanged)
    } catch {
      log.error("Couldn't end the household after sharing stopped: \(error, privacy: .public)")
    }
  }

  func enqueue(_ records: [HouseholdOutboxRecord]) throws {
    try startIfConfigured()
    guard let engine, let config else { throw HouseholdSyncError.noHousehold }
    for record in records { try HouseholdSyncStore.putInOutbox(record) }
    engine.state.add(pendingRecordZoneChanges: records.map { pendingChange(for: $0, in: config.zoneID) })
  }

  func syncNow() async throws {
    try startIfConfigured()
    guard let engine else { return }
    try await engine.fetchChanges()
    try await engine.sendChanges()
    await refreshRoster()
  }

  // MARK: - CKSyncEngineDelegate

  func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
    guard syncEngine === engine, let config else { return }
    do {
      switch event {
      case .stateUpdate(let update):
        try HouseholdSyncStore.saveState(update.stateSerialization)

      case .accountChange(let change):
        switch change.changeType {
        case .signOut, .switchAccounts: try forgetHousehold(notifyApp: true)
        case .signIn: break
        @unknown default: break
        }

      case .fetchedDatabaseChanges(let changes):
        if changes.deletions.contains(where: { $0.zoneID == config.zoneID }) { try forgetHousehold(notifyApp: true) }

      case .fetchedRecordZoneChanges(let changes):
        try receive(changes, in: config)

      case .sentRecordZoneChanges(let sent):
        try handleSent(sent, config: config, syncEngine: syncEngine)

      default:
        break
      }
    } catch {
      log.error("Household sync event failed: \(error, privacy: .public)")
    }
  }

  func nextRecordZoneChangeBatch(
    _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine
  ) async -> CKSyncEngine.RecordZoneChangeBatch? {
    guard syncEngine === engine else { return nil }
    let pending = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
    return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { recordID in
      await self.recordToSend(recordID, syncEngine: syncEngine)
    }
  }

  // MARK: - Private

  /// Throws, leaving the engine unstarted, when the outbox can't be read: starting without it would lose unsent changes.
  private func start(with config: HouseholdConfig) throws {
    let unsent = try HouseholdSyncStore.outboxRecords()
    self.config = config
    let database = config.role == .owner ? container.privateCloudDatabase : container.sharedCloudDatabase
    let configuration = CKSyncEngine.Configuration(
      database: database, stateSerialization: HouseholdSyncStore.state(), delegate: self)
    let engine = CKSyncEngine(configuration)
    self.engine = engine
    engine.state.add(pendingRecordZoneChanges: unsent.map { pendingChange(for: $0, in: config.zoneID) })
  }

  private func forgetHousehold(notifyApp: Bool) throws {
    engine = nil
    config = nil
    sentRevisions = [:]
    lastRoster = nil
    try HouseholdSyncStore.clearHousehold()
    if notifyApp {
      try HouseholdSyncStore.addToInbox { HouseholdInboxEntry(id: $0, kind: .ended) }
      CloudKitHousehold.eventBroadcast.send(.inboxChanged)
    }
  }

  private func pendingChange(for record: HouseholdOutboxRecord, in zoneID: CKRecordZone.ID)
    -> CKSyncEngine.PendingRecordZoneChange
  {
    let id = CKRecord.ID(recordName: record.recordName, zoneID: zoneID)
    return record.payload == nil ? .deleteRecord(id) : .saveRecord(id)
  }

  private func recordToSend(_ recordID: CKRecord.ID, syncEngine: CKSyncEngine) -> CKRecord? {
    let outgoing: HouseholdOutboxRecord?
    do {
      outgoing = try HouseholdSyncStore.outboxRecord(named: recordID.recordName)
    } catch {
      // Still pending, so the next send tries it again.
      log.error("Couldn't read \(recordID.recordName, privacy: .public) from the outbox: \(error, privacy: .public)")
      return nil
    }
    guard let outgoing, let payload = outgoing.payload else {
      syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
      return nil
    }
    let record = HouseholdSyncStore.record(type: outgoing.recordType, id: recordID)
    record.encryptedValues[Self.payloadKey] = payload as NSString
    sentRevisions[recordID.recordName] = outgoing.revision
    return record
  }

  private func receive(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges, in config: HouseholdConfig) throws {
    var received = false
    for modification in changes.modifications where modification.record.recordID.zoneID == config.zoneID {
      let record = modification.record
      if let share = record as? CKShare {
        emitRoster(from: share)
        continue
      }
      guard HouseholdRecordType(rawValue: record.recordType) != nil else {
        log.error("Skipped a fetched record of unknown type \(record.recordType, privacy: .public)")
        continue
      }
      try HouseholdSyncStore.saveSystemFields(of: record)
      try HouseholdSyncStore.addToInbox {
        HouseholdInboxEntry(
          id: $0, kind: .record, recordType: record.recordType, recordName: record.recordID.recordName,
          payload: record.encryptedValues[Self.payloadKey] as? String)
      }
      received = true
    }
    for deletion in changes.deletions where deletion.recordID.zoneID == config.zoneID {
      guard deletion.recordType != "cloudkit.share" else { continue }
      guard HouseholdRecordType(rawValue: deletion.recordType) != nil else {
        log.error("Skipped a deletion of unknown type \(deletion.recordType, privacy: .public)")
        continue
      }
      try HouseholdSyncStore.forgetSystemFields(recordName: deletion.recordID.recordName)
      try HouseholdSyncStore.addToInbox {
        HouseholdInboxEntry(
          id: $0, kind: .record, recordType: deletion.recordType, recordName: deletion.recordID.recordName,
          payload: nil)
      }
      received = true
    }
    if received { CloudKitHousehold.eventBroadcast.send(.inboxChanged) }
  }

  private func handleSent(
    _ sent: CKSyncEngine.Event.SentRecordZoneChanges, config: HouseholdConfig, syncEngine: CKSyncEngine
  ) throws {
    var retry: [CKSyncEngine.PendingRecordZoneChange] = []
    for record in sent.savedRecords {
      let name = record.recordID.recordName
      try HouseholdSyncStore.saveSystemFields(of: record)
      guard let revision = sentRevisions.removeValue(forKey: name) else { continue }
      try HouseholdSyncStore.removeFromOutbox(recordName: name, ifRevision: revision)
      // A newer revision arrived while this one was in flight.
      if let newer = try HouseholdSyncStore.outboxRecord(named: name) {
        retry.append(pendingChange(for: newer, in: config.zoneID))
      }
    }
    for recordID in sent.deletedRecordIDs {
      try finishDeletion(recordID)
    }
    for failure in sent.failedRecordSaves {
      let recordID = failure.record.recordID
      switch failure.error.code {
      case .serverRecordChanged:
        // Each record has one writer, so a conflict is that writer's other device: this phone's copy wins.
        if let server = failure.error.serverRecord { try HouseholdSyncStore.saveSystemFields(of: server) }
        retry.append(.saveRecord(recordID))
      case .unknownItem:
        try HouseholdSyncStore.forgetSystemFields(recordName: recordID.recordName)
        retry.append(.saveRecord(recordID))
      case .zoneNotFound, .userDeletedZone:
        try forgetHousehold(notifyApp: true)
        return
      default:
        log.error("Couldn't save \(recordID.recordName, privacy: .public): \(failure.error, privacy: .public)")
      }
    }
    for (recordID, error) in sent.failedRecordDeletes {
      if error.code == .unknownItem {
        try finishDeletion(recordID)
      } else {
        log.error("Couldn't delete \(recordID.recordName, privacy: .public): \(error, privacy: .public)")
      }
    }
    if !retry.isEmpty { syncEngine.state.add(pendingRecordZoneChanges: retry) }
  }

  private func finishDeletion(_ recordID: CKRecord.ID) throws {
    let name = recordID.recordName
    try HouseholdSyncStore.forgetSystemFields(recordName: name)
    if let outgoing = try HouseholdSyncStore.outboxRecord(named: name), outgoing.payload == nil {
      try HouseholdSyncStore.removeFromOutbox(recordName: name, ifRevision: outgoing.revision)
    }
  }

  private func refreshRoster() async {
    guard let config else { return }
    let database = config.role == .owner ? container.privateCloudDatabase : container.sharedCloudDatabase
    let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: config.zoneID)
    do {
      if let share = try await database.record(for: shareID) as? CKShare { emitRoster(from: share) }
    } catch {
      log.error("Couldn't read the household members: \(error, privacy: .public)")
    }
  }

  private func emitRoster(from share: CKShare) {
    guard let config else { return }
    let members: [HouseholdRosterMember] = share.participants.compactMap { participant in
      guard let recordName = participant.userIdentity.userRecordID?.recordName else { return nil }
      // Your own participant can carry the placeholder name instead of your real user record id.
      let memberId = recordName == CKCurrentUserDefaultName ? config.myMemberId : recordName
      return HouseholdRosterMember(
        memberId: memberId,
        isHead: participant.role == .owner,
        isActive: participant.role == .owner || participant.acceptanceStatus == .accepted)
    }
    .sorted { $0.memberId < $1.memberId }
    guard members != lastRoster else { return }
    lastRoster = members
    do {
      try HouseholdSyncStore.addToInbox { HouseholdInboxEntry(id: $0, kind: .roster, members: members) }
      CloudKitHousehold.eventBroadcast.send(.inboxChanged)
    } catch {
      log.error("Couldn't save the household members: \(error, privacy: .public)")
    }
  }
}
