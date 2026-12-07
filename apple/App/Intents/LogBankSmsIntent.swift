import AppIntents

// The type name, module `spentry` and parameter name are the intent's identity: existing Shortcuts automations
// find it by them, so none of them may change.
struct LogBankSmsIntent: AppIntent {
  static let title: LocalizedStringResource = "Log Bank SMS"
  static let description = IntentDescription("Saves a bank transaction SMS to Spentry.")

  @Parameter(title: "Message")
  var message: String

  static var parameterSummary: some ParameterSummary {
    Summary("Log bank SMS \(\.$message)")
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    try await BankSmsCapture.current.log(message)
    return .result()
  }
}
