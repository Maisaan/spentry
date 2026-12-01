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
  private static let bmlCardPurchaseSms = try! NSRegularExpression(pattern: #"^Transaction from \d{4} on "#)

  // Scan to pay texts the same password, then the card purchase SMS within seconds.
  // Must match SCAN_TO_PAY_WINDOW_MS in src/sms/possible-transfer.ts.
  private static let scanToPayWindow: TimeInterval = 12

  public static func notifyIfPossibleTransfer(smsMessage: String) async {
    let message = smsMessage.trimmingCharacters(in: .whitespacesAndNewlines)
    guard matches(possibleTransferSms, message) else { return }

    registerCategory()
    let content = UNMutableNotificationContent()
    content.title = "Possible BML transfer"
    content.body = "Press and hold to log it: name, amount"
    content.categoryIdentifier = categoryIdentifier
    content.userInfo = [smsMessageKey: message]
    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: scanToPayWindow, repeats: false)
    let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
    try? await UNUserNotificationCenter.current().add(request)
  }

  public static func cancelIfScanToPay(smsMessage: String) async {
    guard matches(bmlCardPurchaseSms, smsMessage.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
    let center = UNUserNotificationCenter.current()
    let waitingTransferIds = await center.pendingNotificationRequests()
      .filter { $0.content.categoryIdentifier == categoryIdentifier }
      .map(\.identifier)
    center.removePendingNotificationRequests(withIdentifiers: waitingTransferIds)
  }

  private static func matches(_ pattern: NSRegularExpression, _ message: String) -> Bool {
    pattern.firstMatch(in: message, range: NSRange(message.startIndex..., in: message)) != nil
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
