import Foundation

public enum CloudAccountStatus: String, Sendable, Codable, CaseIterable {
  case available
  case noAccount
  case restricted
  case temporarilyUnavailable
  case couldNotDetermine
}

public enum HouseholdRole: String, Sendable, Codable {
  case owner
  case participant
}

public struct HouseholdCloudState: Equatable, Sendable {
  public var role: HouseholdRole
  public var myMemberId: String

  public init(role: HouseholdRole, myMemberId: String) {
    self.role = role
    self.myMemberId = myMemberId
  }
}

/// A nil payload is a deletion.
public enum CloudInboxEntry: Equatable, Sendable {
  case record(id: String, recordType: HouseholdRecordType, recordName: String, payload: String?)
  case roster(id: String, members: [RosterMember])
  case ended(id: String)

  public var id: String {
    switch self {
    case .record(let id, _, _, _), .roster(let id, _), .ended(let id): id
    }
  }
}

public struct HouseholdInvite: Equatable, Sendable {
  public var householdName: String
  public var ownerName: String?

  public init(householdName: String, ownerName: String?) {
    self.householdName = householdName
    self.ownerName = ownerName
  }
}

public struct CreatedHousehold: Equatable, Sendable {
  public var myMemberId: String

  public init(myMemberId: String) {
    self.myMemberId = myMemberId
  }
}

public struct JoinedHousehold: Equatable, Sendable {
  public var myMemberId: String
  public var householdName: String

  public init(myMemberId: String, householdName: String) {
    self.myMemberId = myMemberId
    self.householdName = householdName
  }
}

public enum HouseholdCloudEvent: String, Sendable {
  case onInboxChange
  case onInvite
}

/// The part of the cloud that sync uses: its outbox, its inbox, and whether this phone is in a household.
public protocol HouseholdSyncCloud: Sendable {
  func state() async throws -> HouseholdCloudState?
  func enqueue(_ records: [OutgoingRecord]) async throws
  func inbox() async throws -> [CloudInboxEntry]
  func removeInboxEntries(_ ids: [String]) async throws
}

/// The CloudKit side of a household, as the Expo build's native HouseholdSync module offered it.
public protocol HouseholdCloud: HouseholdSyncCloud {
  func accountStatus() async throws -> CloudAccountStatus
  func createHousehold(name: String) async throws -> CreatedHousehold
  func presentSharing() async throws
  func pendingInvite() async throws -> HouseholdInvite?
  func acceptPendingInvite() async throws -> JoinedHousehold
  func discardPendingInvite() async throws
  func leaveHousehold() async throws
  func syncNow() async throws
  /// A new stream per call, so every listener hears each event.
  func events() -> AsyncStream<HouseholdCloudEvent>
}
