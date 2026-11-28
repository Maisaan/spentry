import Foundation
import UserNotifications

public enum PossibleTransferNotifications {
  static let categoryIdentifier = "POSSIBLE_TRANSFER"
  static let logActionIdentifier = "LOG_TRANSFER"
  static let dismissActionIdentifier = "NOT_A_TRANSFER"
  static let smsMessageKey = "smsMessage"

  // Must match POSSIBLE_TRANSFER_SMS in src/sms/possible-transfer.ts.
  private static let possibleTransferSms = try! NSRegularExpression(
    pattern: #"^BML Internet Banking: Your One Time Password is \d{4,8}\b"#
  )

  public static func notifyIfPossibleTransfer(smsMessage: String) async {
    let message = smsMessage.trimmingCharacters(in: .whitespacesAndNewlines)
    let wholeMessage = NSRange(message.startIndex..., in: message)
    guard possibleTransferSms.firstMatch(in: message, range: wholeMessage) != nil else { return }

    registerCategory()
    let content = UNMutableNotificationContent()
    content.title = "Possible BML transfer"
    content.body = "Press and hold to log it: name, amount"
    content.categoryIdentifier = categoryIdentifier
    content.userInfo = [smsMessageKey: message]
    let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
    try? await UNUserNotificationCenter.current().add(request)
  }

  static func registerCategory() {
    let log = UNTextInputNotificationAction(
      identifier: logActionIdentifier,
      title: "Log transfer",
      options: [],
      textInputButtonTitle: "Save",
      textInputPlaceholder: "Name, amount"
    )
    let dismiss = UNNotificationAction(
      identifier: dismissActionIdentifier,
      title: "Not a transfer",
      options: [.destructive]
    )
    let category = UNNotificationCategory(
      identifier: categoryIdentifier,
      actions: [log, dismiss],
      intentIdentifiers: []
    )
    UNUserNotificationCenter.current().setNotificationCategories([category])
  }
}
