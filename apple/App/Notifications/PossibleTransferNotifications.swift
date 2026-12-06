import Foundation
import SpentryCore
import UserNotifications

enum PossibleTransferNotifications {
  // The category, action ids and userInfo key are what iOS keeps for notifications the Expo build delivered,
  // and what the TransferReply extension reads.
  static let categoryIdentifier = "POSSIBLE_TRANSFER"
  static let logActionIdentifier = "LOG_TRANSFER"
  static let dismissActionIdentifier = "NOT_A_TRANSFER"
  static let smsMessageKey = "smsMessage"

  // The pattern is a constant, so a failure here is a programming error.
  private static let bmlCardPurchaseSms = try! NSRegularExpression(pattern: #"^Transaction from [0-9]{4} on "#)

  static func notifyIfPossibleTransfer(smsMessage: String) async {
    let message = smsMessage.trimmingCharacters(in: .whitespacesAndNewlines)
    guard possibleTransferBank(message) != nil else { return }

    registerCategory()
    let content = UNMutableNotificationContent()
    content.title = "Possible BML transfer"
    content.body = "Pull down to log it"
    content.categoryIdentifier = categoryIdentifier
    content.userInfo = [smsMessageKey: message]
    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(scanToPayWindowMs) / 1000, repeats: false)
    let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
    try? await UNUserNotificationCenter.current().add(request)
  }

  static func cancelIfScanToPay(smsMessage: String) async {
    guard bmlCardPurchaseSms.matches(smsMessage.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
    let center = UNUserNotificationCenter.current()
    let waitingTransferIds = await center.pendingNotificationRequests()
      .filter { $0.content.categoryIdentifier == categoryIdentifier }
      .map(\.identifier)
    center.removePendingNotificationRequests(withIdentifiers: waitingTransferIds)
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
