import CloudKit
import Foundation
import SpentryCore
import Synchronization

struct HouseholdConfig: Codable {
  enum Role: String, Codable {
    case owner
    case participant
  }

  let role: Role
  let zoneName: String
  let zoneOwnerName: String
  let myMemberId: String

  var zoneID: CKRecordZone.ID { CKRecordZone.ID(zoneName: zoneName, ownerName: zoneOwnerName) }
}

/// A record the household store handed over; a nil payload deletes it.
struct HouseholdOutboxRecord: Codable {
  let recordType: String
  let recordName: String
  let revision: Int
  let payload: String?
}

struct HouseholdRosterMember: Codable, Equatable {
  let memberId: String
  let isHead: Bool
  let isActive: Bool
}

struct HouseholdInboxEntry: Codable {
  enum Kind: String, Codable {
    case record
    case roster
    case ended
  }

  let id: String
  let kind: Kind
  var recordType: String?
  var recordName: String?
  var payload: String?
  var members: [HouseholdRosterMember]?
}

private struct SystemFields: Codable {
  let archive: Data
}

/// Everything sync keeps on disk, so a crash or relaunch never loses a change in either direction.
enum HouseholdSyncStore {
  private static let protection = Data.WritingOptions.completeFileProtectionUntilFirstUserAuthentication
  private static let settings = JsonFileFolder<HouseholdConfig>(name: "HouseholdSync")
  private static let engineState = JsonFileFolder<CKSyncEngine.State.Serialization>(name: "HouseholdSyncState")
  private static let outbox = JsonFileFolder<HouseholdOutboxRecord>(name: "HouseholdOutbox")
  private static let inbox = JsonFileFolder<HouseholdInboxEntry>(name: "HouseholdInbox")
  private static let systemFields = JsonFileFolder<SystemFields>(name: "HouseholdSystemFields")
  private static let lastSequence = Mutex<Int64>(0)

  static func config() throws -> HouseholdConfig? {
    try settings.entry(id: "config")
  }

  static func saveConfig(_ config: HouseholdConfig) throws {
    try settings.write(config, id: "config", protection: protection)
  }

  static func state() -> CKSyncEngine.State.Serialization? {
    try? engineState.entry(id: "state")
  }

  static func saveState(_ state: CKSyncEngine.State.Serialization) throws {
    try engineState.write(state, id: "state", protection: protection)
  }

  static func outboxRecord(named recordName: String) throws -> HouseholdOutboxRecord? {
    try outbox.entry(id: recordName)
  }

  static func outboxRecords() throws -> [HouseholdOutboxRecord] {
    try outbox.entries()
  }

  static func putInOutbox(_ record: HouseholdOutboxRecord) throws {
    if let existing = try outbox.entry(id: record.recordName), existing.revision > record.revision { return }
    try outbox.write(record, id: record.recordName, protection: protection)
  }

  static func removeFromOutbox(recordName: String, ifRevision revision: Int) throws {
    guard let existing = try outbox.entry(id: recordName), existing.revision == revision else { return }
    try outbox.remove(id: recordName)
  }

  static func inboxEntries() throws -> [HouseholdInboxEntry] {
    try inbox.entries()
  }

  static func addToInbox(_ make: (String) -> HouseholdInboxEntry) throws {
    let entry = make(nextInboxId())
    try inbox.write(entry, id: entry.id, protection: protection)
  }

  static func removeFromInbox(ids: [String]) throws {
    for id in ids { try inbox.remove(id: id) }
  }

  static func record(type: String, id: CKRecord.ID) -> CKRecord {
    guard let saved = try? systemFields.entry(id: id.recordName),
      let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: saved.archive)
    else { return CKRecord(recordType: type, recordID: id) }
    unarchiver.requiresSecureCoding = true
    defer { unarchiver.finishDecoding() }
    return CKRecord(coder: unarchiver) ?? CKRecord(recordType: type, recordID: id)
  }

  static func saveSystemFields(of record: CKRecord) throws {
    let archiver = NSKeyedArchiver(requiringSecureCoding: true)
    record.encodeSystemFields(with: archiver)
    archiver.finishEncoding()
    try systemFields.write(SystemFields(archive: archiver.encodedData), id: record.recordID.recordName, protection: protection)
  }

  static func forgetSystemFields(recordName: String) throws {
    try systemFields.remove(id: recordName)
  }

  /// Leaves the inbox alone, so the household store still hears that the household ended.
  static func clearHousehold() throws {
    try settings.removeAll()
    try engineState.removeAll()
    try outbox.removeAll()
    try systemFields.removeAll()
  }

  static func clearInbox() throws {
    try inbox.removeAll()
  }

  // Entries are applied in file-name order, so ids must sort in the order changes arrived.
  private static func nextInboxId() -> String {
    lastSequence.withLock { lastSequence in
      let nowMicros = Int64(Date().timeIntervalSince1970 * 1_000_000)
      lastSequence = max(lastSequence + 1, nowMicros)
      return String(format: "%019lld", lastSequence)
    }
  }
}
