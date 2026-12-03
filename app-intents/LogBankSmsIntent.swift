import AppIntents
import UIKit
internal import ExpoAppIntents
internal import TransferNotifications

struct LogBankSmsIntent: AppIntent {
  static let title: LocalizedStringResource = "Log Bank SMS"
  static let description = IntentDescription(
    "Saves a bank transaction SMS to Spentry. It's processed the next time you open the app."
  )

  @Parameter(title: "Message")
  var message: String

  static var parameterSummary: some ParameterSummary {
    Summary("Log bank SMS \(\.$message)")
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    var run = CaptureRunLog.begin(
      message: message,
      deviceWasLocked: !UIApplication.shared.isProtectedDataAvailable
    )
    do {
      run.inboxReceivedAtMs = try BankSmsInboxStore.append(message: message).receivedAtMs
      run.outcome = .stored
    } catch {
      run.outcome = .failed
      run.failure = error.localizedDescription
      CaptureRunLog.save(run)
      throw error
    }
    CaptureRunLog.save(run)

    await PossibleTransferNotifications.cancelIfScanToPay(smsMessage: message)
    await PossibleTransferNotifications.notifyIfPossibleTransfer(smsMessage: message)
    // Carries no SMS data: it only wakes a running JS consumer to drain the inbox.
    await AppIntentDispatcher.shared.dispatch(name: "bankSmsInboxChanged")

    run.outcome = .completed
    CaptureRunLog.save(run)
    return .result()
  }
}
