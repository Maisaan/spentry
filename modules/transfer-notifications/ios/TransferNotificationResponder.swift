import UserNotifications

final class TransferNotificationResponder: NSObject, UNUserNotificationCenterDelegate {
  static let shared = TransferNotificationResponder()

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    let isOurs = notification.request.content.categoryIdentifier == PossibleTransferNotifications.categoryIdentifier
    completionHandler(isOurs ? [.banner, .list, .sound] : [])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    defer { completionHandler() }
    let userInfo = response.notification.request.content.userInfo
    guard let smsMessage = userInfo[PossibleTransferNotifications.smsMessageKey] as? String else { return }

    switch response.actionIdentifier {
    case PossibleTransferNotifications.logActionIdentifier:
      guard let reply = (response as? UNTextInputNotificationResponse)?.userText else { return }
      try? TransferReplyStore.append(TransferReply(smsMessage: smsMessage, action: .log, text: reply))
    case PossibleTransferNotifications.dismissActionIdentifier:
      try? TransferReplyStore.append(TransferReply(smsMessage: smsMessage, action: .dismiss, text: nil))
    default:
      break
    }
  }
}
