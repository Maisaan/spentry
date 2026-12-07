import Foundation

public enum HouseholdRecordType: String, Sendable {
  case Entry
  case Member
  case Settings
}

/// A nil payload is a deletion.
public struct HouseholdRecord: Equatable, Sendable {
  public var recordType: HouseholdRecordType
  public var recordName: String
  public var payload: String?

  public init(recordType: HouseholdRecordType, recordName: String, payload: String?) {
    self.recordType = recordType
    self.recordName = recordName
    self.payload = payload
  }
}

public struct OutgoingRecord: Equatable, Sendable {
  public var recordType: HouseholdRecordType
  public var recordName: String
  public var revision: Int
  public var payload: String?

  public init(recordType: HouseholdRecordType, recordName: String, revision: Int, payload: String?) {
    self.recordType = recordType
    self.recordName = recordName
    self.revision = revision
    self.payload = payload
  }
}

public struct RosterMember: Equatable, Sendable, Codable {
  public var memberId: String
  public var isHead: Bool
  public var isActive: Bool

  public init(memberId: String, isHead: Bool, isActive: Bool) {
    self.memberId = memberId
    self.isHead = isHead
    self.isActive = isActive
  }
}

public enum InboundChange: Equatable, Sendable {
  case record(HouseholdRecord)
  case roster(members: [RosterMember])
}

public struct HouseholdMember: Equatable, Sendable {
  public var memberId: String
  public var displayName: String
  public var isHead: Bool
  public var isActive: Bool

  public init(memberId: String, displayName: String, isHead: Bool, isActive: Bool) {
    self.memberId = memberId
    self.displayName = displayName
    self.isHead = isHead
    self.isActive = isActive
  }
}

public struct Household: Equatable, Sendable {
  public var name: String
  public var myMemberId: String
  public var isHead: Bool
  public var activatedAt: String?
  public var members: [HouseholdMember]
  public var savedRatio: Ratio
  /// What a newly shared expense splits by.
  public var ratio: Ratio

  public init(
    name: String, myMemberId: String, isHead: Bool, activatedAt: String?, members: [HouseholdMember], savedRatio: Ratio,
    ratio: Ratio
  ) {
    self.name = name
    self.myMemberId = myMemberId
    self.isHead = isHead
    self.activatedAt = activatedAt
    self.members = members
    self.savedRatio = savedRatio
    self.ratio = ratio
  }
}

extension Household {
  /// The name a member set for themselves, or `Member` when they haven't.
  public func memberName(_ memberId: String) -> String {
    let displayName = members.first { $0.memberId == memberId }?.displayName ?? ""
    return displayName.isEmpty ? "Member" : displayName
  }

  /// `You` for this phone's member, otherwise their name.
  public func memberLabel(_ memberId: String) -> String {
    memberId == myMemberId ? "You" : memberName(memberId)
  }

  /// The name this phone's member set, empty when they haven't.
  public var myDisplayName: String {
    members.first { $0.memberId == myMemberId }?.displayName ?? ""
  }
}

public struct HouseholdEntry: Equatable, Sendable {
  public var recordName: String
  /// Your own transaction behind this entry, when it's yours.
  public var transactionId: Int?
  public var memberId: String
  public var memberName: String
  public var isMine: Bool
  public var occurredAt: String
  public var kind: TransactionKind
  public var currency: String
  public var amountMinor: Int
  public var title: String
  public var category: String
  public var split: Split?
  /// Set when the payer lent this money; how much has come back so far.
  public var lentRepaidMinor: Int?

  public init(
    recordName: String, transactionId: Int?, memberId: String, memberName: String, isMine: Bool, occurredAt: String,
    kind: TransactionKind, currency: String, amountMinor: Int, title: String, category: String, split: Split?, lentRepaidMinor: Int?
  ) {
    self.recordName = recordName
    self.transactionId = transactionId
    self.memberId = memberId
    self.memberName = memberName
    self.isMine = isMine
    self.occurredAt = occurredAt
    self.kind = kind
    self.currency = currency
    self.amountMinor = amountMinor
    self.title = title
    self.category = category
    self.split = split
    self.lentRepaidMinor = lentRepaidMinor
  }
}

public struct TransactionHouseholdState: Equatable, Sendable {
  public var isVisible: Bool
  public var entry: HouseholdEntry?

  public init(isVisible: Bool, entry: HouseholdEntry?) {
    self.isVisible = isVisible
    self.entry = entry
  }
}
