import SpentryCore
import UserNotifications

/// Shows possible-transfer notifications while Spentry is open and saves the replies sent from them.
@MainActor
final class TransferNotificationResponder: NSObject, UNUserNotificationCenterDelegate {
  private let replies: TransferReplyStore

  init(replies: TransferReplyStore) {
    self.replies = replies
  }

  /// iOS only hands over a notification reply that launched the app if the delegate is set before launch ends.
  func install() {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    PossibleTransferNotifications.registerCategory()
    center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    let isOurs = notification.request.content.categoryIdentifier == PossibleTransferNotifications.categoryIdentifier
    return isOurs ? [.banner, .list, .sound] : []
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
    let userInfo = response.notification.request.content.userInfo
    guard let smsMessage = userInfo[PossibleTransferNotifications.smsMessageKey] as? String else { return }

    switch response.actionIdentifier {
    case PossibleTransferNotifications.logActionIdentifier:
      guard let reply = (response as? UNTextInputNotificationResponse)?.userText else { return }
      await save(TransferReplyEntry(smsMessage: smsMessage, action: .log, text: reply))
    case PossibleTransferNotifications.dismissActionIdentifier:
      await save(TransferReplyEntry(smsMessage: smsMessage, action: .dismiss, text: nil))
    default:
      break
    }
  }

  private func save(_ reply: TransferReplyEntry) async {
    do {
      try replies.append(reply)
    } catch {
      let content = UNMutableNotificationContent()
      content.title = "Couldn’t save your reply"
      content.body = "Open Spentry to log it from Review."
      try? await UNUserNotificationCenter.current().add(
        UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
      )
    }
  }
}
