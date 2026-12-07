import Foundation
import SpentryCore
import UserNotifications
import os

enum PossibleTransferNotifications {
  static let log = Logger(category: "Notifications")

  static func notifyIfPossibleTransfer(smsMessage: String) async {
    let message = smsMessage.trimmingCharacters(in: .whitespacesAndNewlines)
    guard possibleTransferBank(message) != nil else { return }

    registerCategory()
    let content = UNMutableNotificationContent()
    content.title = "Possible BML transfer"
    content.body = "Pull down to log it"
    content.categoryIdentifier = PossibleTransferNotificationIds.category
    content.userInfo = [PossibleTransferNotificationIds.smsMessageUserInfoKey: message]
    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(scanToPayWindowMs) / 1000, repeats: false)
    let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
    do {
      try await UNUserNotificationCenter.current().add(request)
    } catch {
      log.error("Couldn't schedule the possible-transfer notification: \(error, privacy: .public)")
    }
  }

  static func cancelIfScanToPay(smsMessage: String) async {
    guard smsMessage.trimmingCharacters(in: .whitespacesAndNewlines).starts(with: #/Transaction from [0-9]{4} on /#) else { return }
    let center = UNUserNotificationCenter.current()
    let waitingTransferIds = await center.pendingNotificationRequests()
      .filter { $0.content.categoryIdentifier == PossibleTransferNotificationIds.category }
      .map(\.identifier)
    center.removePendingNotificationRequests(withIdentifiers: waitingTransferIds)
  }

  static func registerCategory() {
    let log = UNTextInputNotificationAction(
      identifier: PossibleTransferNotificationIds.logAction,
      title: "Log transfer",
      options: [],
      textInputButtonTitle: "Save",
      textInputPlaceholder: "Name, amount"
    )
    let dismiss = UNNotificationAction(
      identifier: PossibleTransferNotificationIds.dismissAction,
      title: "Not a transfer",
      options: [.destructive]
    )
    let category = UNNotificationCategory(
      identifier: PossibleTransferNotificationIds.category,
      actions: [log, dismiss],
      intentIdentifiers: []
    )
    UNUserNotificationCenter.current().setNotificationCategories([category])
  }
}
