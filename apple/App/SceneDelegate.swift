import CloudKit
import SwiftUI
import UIKit
import os

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  private let router = Router()
  private var lockWindow: LockWindow?

  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
    guard let windowScene = scene as? UIWindowScene else { return }
    let services = AppServices.shared
    let window = UIWindow(windowScene: windowScene)
    window.rootViewController = UIHostingController(rootView: RootView(services: services, router: router))
    window.makeKeyAndVisible()
    self.window = window
    services.appWindow = window
    lockWindow = LockWindow(windowScene: windowScene, appLock: services.appLock, appWindow: window)

    if let metadata = connectionOptions.cloudKitShareMetadata { HouseholdInvites.receive(metadata) }
    Task {
      do {
        try await HouseholdSyncEngine.shared.startIfConfigured()
      } catch {
        // HouseholdController reads it again when it aligns with the cloud, and shows the problem then.
        Logger(subsystem: "com.maisaan.spentry", category: "HouseholdSync")
          .error("Couldn't read the household settings: \(error, privacy: .public)")
      }
    }
    // CKSyncEngine fetches on its own when a push says the household changed.
    UIApplication.shared.registerForRemoteNotifications()
  }

  func sceneDidBecomeActive(_ scene: UIScene) {
    AppServices.shared.appLock.sceneDidBecomeActive()
  }

  func sceneWillResignActive(_ scene: UIScene) {
    AppServices.shared.appLock.sceneWillResignActive()
  }

  func sceneDidEnterBackground(_ scene: UIScene) {
    AppServices.shared.appLock.sceneDidEnterBackground()
  }

  func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
    HouseholdInvites.receive(cloudKitShareMetadata)
  }
}
