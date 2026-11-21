import AppIntents
internal import ExpoAppIntents

struct LogBankSmsIntent: AppIntent {
  static let title: LocalizedStringResource = "Log Bank SMS"
  static let description = IntentDescription(
    "Saves a bank transaction SMS to Spentry. It's processed the next time you open the app."
  )

  @Parameter(title: "Message")
  var message: String

  @MainActor
  func perform() async throws -> some IntentResult {
    await AppIntentDispatcher.shared.dispatch(
      name: "logBankSms",
      params: ["message": .string(message)]
    )
    return .result()
  }
}
