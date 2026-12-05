internal import ExpoModulesCore
import CloudKit
import UIKit

struct OutgoingHouseholdRecord: Record {
  @Field var recordType: String = ""
  @Field var recordName: String = ""
  @Field var revision: Int = 0
  @Field var payload: String?
}

final class HouseholdSyncModule: Module {
  private let sharingDelegate = HouseholdSharingDelegate()

  public func definition() -> ExpoModulesCore.ModuleDefinition {
    Name("HouseholdSync")

    Events("onInboxChange", "onInvite")

    OnCreate { [weak self] in
      HouseholdSyncEngine.onInboxChange = { self?.sendEvent("onInboxChange") }
      HouseholdInvites.onReceive = { self?.sendEvent("onInvite") }
    }

    AsyncFunction("accountStatus") { () async throws -> String in
      try await HouseholdSyncEngine.shared.accountStatus()
    }

    AsyncFunction("state") { () async -> [String: Any]? in
      guard let config = await HouseholdSyncEngine.shared.currentConfig() else { return nil }
      return ["role": config.role.rawValue, "myMemberId": config.myMemberId]
    }

    AsyncFunction("createHousehold") { (name: String) async throws -> [String: Any] in
      let config = try await HouseholdSyncEngine.shared.createHousehold(name: name)
      return ["myMemberId": config.myMemberId]
    }

    AsyncFunction("presentSharing") { () async throws in
      let share = try await HouseholdSyncEngine.shared.ownerShare()
      let container = HouseholdSyncEngine.shared.container
      try await MainActor.run {
        guard let presenter = self.appContext?.utilities?.currentViewController() else {
          throw Exception(name: "NoScreen", description: "Spentry isn't on screen.")
        }
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowPrivate, .allowReadWrite]
        controller.delegate = self.sharingDelegate
        presenter.present(controller, animated: true)
      }
    }

    AsyncFunction("pendingInvite") { () -> [String: Any]? in
      guard let metadata = HouseholdInvites.current() else { return nil }
      var invite: [String: Any] = ["householdName": metadata.share[CKShare.SystemFieldKey.title] as? String ?? "Household"]
      if let owner = metadata.ownerIdentity.nameComponents {
        invite["ownerName"] = PersonNameComponentsFormatter().string(from: owner)
      }
      return invite
    }

    AsyncFunction("acceptPendingInvite") { () async throws -> [String: Any] in
      guard let metadata = HouseholdInvites.current() else {
        throw Exception(name: "NoInvite", description: HouseholdSyncError.noPendingInvite.localizedDescription)
      }
      let joined = try await HouseholdSyncEngine.shared.accept(metadata)
      HouseholdInvites.clear()
      return ["myMemberId": joined.config.myMemberId, "householdName": joined.householdName]
    }

    AsyncFunction("discardPendingInvite") {
      HouseholdInvites.clear()
    }

    AsyncFunction("leaveHousehold") { () async throws in
      try await HouseholdSyncEngine.shared.leave()
    }

    AsyncFunction("enqueue") { (records: [OutgoingHouseholdRecord]) async throws in
      try await HouseholdSyncEngine.shared.enqueue(
        records.map {
          HouseholdOutboxRecord(
            recordType: $0.recordType, recordName: $0.recordName, revision: $0.revision, payload: $0.payload)
        })
    }

    AsyncFunction("inbox") { () throws -> [[String: Any]] in
      try HouseholdSyncStore.inboxEntries().map { entry in
        var item: [String: Any] = ["id": entry.id, "kind": entry.kind.rawValue]
        if let recordType = entry.recordType { item["recordType"] = recordType }
        if let recordName = entry.recordName { item["recordName"] = recordName }
        if let payload = entry.payload { item["payload"] = payload }
        if let members = entry.members {
          item["members"] = members.map { ["memberId": $0.memberId, "isHead": $0.isHead, "isActive": $0.isActive] }
        }
        return item
      }
    }

    AsyncFunction("removeInboxEntries") { (ids: [String]) throws in
      try HouseholdSyncStore.removeFromInbox(ids: ids)
    }

    AsyncFunction("syncNow") { () async throws in
      try await HouseholdSyncEngine.shared.syncNow()
    }
  }
}

final class HouseholdSharingDelegate: NSObject, UICloudSharingControllerDelegate {
  func itemTitle(for csc: UICloudSharingController) -> String? {
    csc.share?[CKShare.SystemFieldKey.title] as? String
  }

  func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) {}

  func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {
    Task { await HouseholdSyncEngine.shared.ownerStoppedSharing() }
  }
}
