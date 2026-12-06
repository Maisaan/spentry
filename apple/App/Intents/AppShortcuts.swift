import AppIntents

/// Listing the intent here puts "Log Bank SMS" under Spentry in the Shortcuts app without a search.
/// Every phrase must include \(.applicationName) or the build drops it.
struct AppShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: LogBankSmsIntent(),
      phrases: [
        "Log a bank SMS in \(.applicationName)"
      ],
      shortTitle: "Log Bank SMS",
      systemImageName: "message.badge"
    )
  }
}
