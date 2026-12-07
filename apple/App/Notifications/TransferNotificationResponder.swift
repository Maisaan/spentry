import SpentryCore
import UserNotifications
import os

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
    center.requestAuthorization(options: [.alert, .sound]) { _, error in
      if let error {
        PossibleTransferNotifications.log.error("Couldn't ask to send notifications: \(error, privacy: .public)")
      }
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    let isOurs = notification.request.content.categoryIdentifier == PossibleTransferNotificationIds.category
    return isOurs ? [.banner, .list, .sound] : []
  }

  func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
    let userInfo = response.notification.request.content.userInfo
    guard let smsMessage = userInfo[PossibleTransferNotificationIds.smsMessageUserInfoKey] as? String else { return }

    switch response.actionIdentifier {
    case PossibleTransferNotificationIds.logAction:
      guard let reply = (response as? UNTextInputNotificationResponse)?.userText else { return }
      await save(TransferReplyEntry(smsMessage: smsMessage, action: .log(text: reply)))
    case PossibleTransferNotificationIds.dismissAction:
      await save(TransferReplyEntry(smsMessage: smsMessage, action: .dismiss))
    default:
      break
    }
  }

  private func save(_ reply: TransferReplyEntry) async {
    do {
      try replies.append(reply)
    } catch {
      PossibleTransferNotifications.log.error("Couldn't save the transfer reply: \(error, privacy: .public)")
      let content = UNMutableNotificationContent()
      content.title = "Couldn’t save your reply"
      content.body = "Open Spentry to log it from Review."
      do {
        try await UNUserNotificationCenter.current().add(
          UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        )
      } catch {
        PossibleTransferNotifications.log.error("Couldn't show that the reply wasn't saved: \(error, privacy: .public)")
      }
    }
  }
}
