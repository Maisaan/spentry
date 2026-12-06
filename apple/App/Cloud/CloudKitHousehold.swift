import CloudKit
import SpentryCore
import UIKit

/// The household's CloudKit side for HouseholdController and Core's sync, as the Expo build's HouseholdSync module offered it.
final class CloudKitHousehold: HouseholdCloud {
  private let presenter: @MainActor @Sendable () -> UIViewController?
  private let sharingDelegate = HouseholdSharingDelegate()

  init(presenter: @escaping @MainActor @Sendable () -> UIViewController?) {
    self.presenter = presenter
  }

  private var engine: HouseholdSyncEngine { .shared }

  func accountStatus() async throws -> CloudAccountStatus {
    try await engine.accountStatus()
  }

  func state() async throws -> HouseholdCloudState? {
    guard let config = try await engine.currentConfig() else { return nil }
    let role: HouseholdRole =
      switch config.role {
      case .owner: .owner
      case .participant: .participant
      }
    return HouseholdCloudState(role: role, myMemberId: config.myMemberId)
  }

  func createHousehold(name: String) async throws -> CreatedHousehold {
    let config = try await engine.createHousehold(name: name)
    return CreatedHousehold(myMemberId: config.myMemberId)
  }

  func presentSharing() async throws {
    let share = try await engine.ownerShare()
    let container = engine.container
    try await MainActor.run {
      guard let presenter = presenter() else { throw SpentryError("Spentry isn't on screen.") }
      let controller = UICloudSharingController(share: share, container: container)
      controller.availablePermissions = [.allowPrivate, .allowReadWrite]
      controller.delegate = sharingDelegate
      presenter.present(controller, animated: true)
    }
  }

  func pendingInvite() async throws -> HouseholdInvite? {
    guard let metadata = HouseholdInvites.current() else { return nil }
    return HouseholdInvite(
      householdName: metadata.share[CKShare.SystemFieldKey.title] as? String ?? "Household",
      ownerName: metadata.ownerIdentity.nameComponents.map { PersonNameComponentsFormatter().string(from: $0) }
    )
  }

  func acceptPendingInvite() async throws -> JoinedHousehold {
    guard let metadata = HouseholdInvites.current() else { throw HouseholdSyncError.noPendingInvite }
    let joined = try await engine.accept(metadata)
    HouseholdInvites.clear()
    return JoinedHousehold(myMemberId: joined.config.myMemberId, householdName: joined.householdName)
  }

  func discardPendingInvite() async throws {
    HouseholdInvites.clear()
  }

  func leaveHousehold() async throws {
    try await engine.leave()
  }

  func enqueue(_ records: [OutgoingRecord]) async throws {
    try await engine.enqueue(
      records.map {
        HouseholdOutboxRecord(
          recordType: $0.recordType.rawValue, recordName: $0.recordName, revision: $0.revision, payload: $0.payload)
      })
  }

  func inbox() async throws -> [CloudInboxEntry] {
    try HouseholdSyncStore.inboxEntries().map(cloudInboxEntry)
  }

  func removeInboxEntries(_ ids: [String]) async throws {
    try HouseholdSyncStore.removeFromInbox(ids: ids)
  }

  func syncNow() async throws {
    try await engine.syncNow()
  }

  func events() -> AsyncStream<HouseholdCloudEvent> {
    let (events, continuation) = AsyncStream<HouseholdCloudEvent>.makeStream()
    let inboxChanges = HouseholdSyncEngine.inboxChanges.stream()
    let invites = HouseholdInvites.received.stream()
    let forwarders = [
      Task { for await _ in inboxChanges { continuation.yield(.onInboxChange) } },
      Task { for await _ in invites { continuation.yield(.onInvite) } },
    ]
    continuation.onTermination = { _ in forwarders.forEach { $0.cancel() } }
    return events
  }
}

private func cloudInboxEntry(_ entry: HouseholdInboxEntry) -> CloudInboxEntry {
  switch entry.kind {
  case .ended:
    return .ended(id: entry.id)
  case .roster:
    let members = (entry.members ?? []).map { RosterMember(memberId: $0.memberId, isHead: $0.isHead, isActive: $0.isActive) }
    return .roster(id: entry.id, members: members)
  case .record:
    // The TS household store applied any record type other than Entry and Member as Settings.
    let recordType = entry.recordType.flatMap(HouseholdRecordType.init(rawValue:)) ?? .Settings
    return .record(id: entry.id, recordType: recordType, recordName: entry.recordName ?? "", payload: entry.payload)
  }
}

@MainActor
final class HouseholdSharingDelegate: NSObject, UICloudSharingControllerDelegate {
  nonisolated override init() {
    super.init()
  }

  func itemTitle(for csc: UICloudSharingController) -> String? {
    csc.share?[CKShare.SystemFieldKey.title] as? String
  }

  func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: any Error) {}

  func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {
    Task { await HouseholdSyncEngine.shared.ownerStoppedSharing() }
  }
}
