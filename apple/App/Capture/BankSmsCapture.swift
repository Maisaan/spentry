import Foundation
import SpentryCore
import UIKit

/// What the Log Bank SMS intent does: record the run, save the SMS to the inbox, then let the app take it from there.
@MainActor
final class BankSmsCapture {
  /// Lets a test run the intent against its own folders.
  @TaskLocal static var override: BankSmsCapture?

  static var current: BankSmsCapture { override ?? AppServices.shared.capture }

  private let inbox: BankSmsInboxStore
  private let runLog: CaptureRunLog
  private let afterStoring: @MainActor () -> Void

  init(applicationSupportDirectory: URL, afterStoring: @escaping @MainActor () -> Void) {
    inbox = BankSmsInboxStore(applicationSupportDirectory: applicationSupportDirectory)
    runLog = CaptureRunLog(applicationSupportDirectory: applicationSupportDirectory)
    self.afterStoring = afterStoring
  }

  func log(_ message: String) async throws {
    var run = runLog.begin(message: message, deviceWasLocked: !UIApplication.shared.isProtectedDataAvailable)
    do {
      run.inboxReceivedAt = try inbox.append(message: message).receivedAt
      run.outcome = .stored
    } catch {
      run.outcome = .failed
      run.failure = error.localizedDescription
      runLog.save(run)
      throw error
    }
    runLog.save(run)

    await PossibleTransferNotifications.cancelIfScanToPay(smsMessage: message)
    await PossibleTransferNotifications.notifyIfPossibleTransfer(smsMessage: message)
    afterStoring()

    run.outcome = .completed
    runLog.save(run)
  }
}
