import CloudKit
import SwiftUI
import UIKit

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

    for context in connectionOptions.urlContexts { router.open(context.url) }
    if let metadata = connectionOptions.cloudKitShareMetadata { HouseholdInvites.receive(metadata) }
    Task { await HouseholdSyncEngine.shared.startIfConfigured() }
    // CKSyncEngine fetches on its own when a push says the household changed.
    UIApplication.shared.registerForRemoteNotifications()
  }

  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    for context in URLContexts { router.open(context.url) }
  }

  func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
    HouseholdInvites.receive(cloudKitShareMetadata)
  }
}
