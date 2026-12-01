import AppIntents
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
    try BankSmsInboxStore.append(message: message)
    await PossibleTransferNotifications.cancelIfScanToPay(smsMessage: message)
    await PossibleTransferNotifications.notifyIfPossibleTransfer(smsMessage: message)
    // Carries no SMS data: it only wakes a running JS consumer to drain the inbox.
    await AppIntentDispatcher.shared.dispatch(name: "bankSmsInboxChanged")
    return .result()
  }
}
