internal import Expo
import CloudKit
import UIKit

/// Expo's scene delegate doesn't pass on household invites, so this one catches them; the config plugin
/// with-cloud-sharing-scene-delegate points Info.plist here.
@objc(CloudSharingSceneDelegate)
class CloudSharingSceneDelegate: ExpoAppSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let metadata = connectionOptions.cloudKitShareMetadata { HouseholdInvites.receive(metadata) }
    Task { await HouseholdSyncEngine.shared.startIfConfigured() }
    // CKSyncEngine fetches on its own when a push says the household changed.
    UIApplication.shared.registerForRemoteNotifications()
  }

  @objc(windowScene:userDidAcceptCloudKitShareWithMetadata:)
  func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
    HouseholdInvites.receive(metadata)
  }
}
