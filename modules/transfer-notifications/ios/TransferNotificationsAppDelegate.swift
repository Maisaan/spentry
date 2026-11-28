import ExpoModulesCore
import UserNotifications

public class TransferNotificationsAppDelegate: ExpoAppDelegateSubscriber {
  public func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    // iOS only hands over a notification reply that launched the app if the delegate is set before launch ends.
    UNUserNotificationCenter.current().delegate = TransferNotificationResponder.shared
    PossibleTransferNotifications.registerCategory()
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    return true
  }
}
