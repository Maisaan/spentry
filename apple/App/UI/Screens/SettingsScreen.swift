import SpentryCore
import SwiftUI

struct SettingsScreen: View {
  @Environment(AppSession.self) private var session
  @Environment(Router.self) private var router
  @State private var lastCapture: DatabaseQuery<String>

  init() {
    let runLog = CaptureRunLog(applicationSupportDirectory: AppServices.shared.directories.applicationSupport)
    _lastCapture = State(initialValue: DatabaseQuery { _ in try lastCaptureTime(runLog.runs(), now: nowMs()) })
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        SettingsSection(title: "SMS logging") {
          SettingsRow("Shortcuts Automation", icon: .sms, iconColor: .green, onPress: { router.push(.setup) })
          SettingsRow(
            "Capture Log", icon: .clipboardText, iconColor: .blue, value: lastCapture.value,
            onPress: { router.push(.captureLog) }
          )
        }
        CurrencySection()
        PrivacySection()
        DataSection()
      }
      .padding(.horizontal, 16)
      .padding(.top, 8)
      .padding(.bottom, 40)
    }
    .scrollDismissesKeyboard(.interactively)
    .navigationTitle("Settings")
    .backButtonTitle("Settings")
    .navigationBarTitleDisplayMode(.large)
    .task { await lastCapture.observe(session.database) }
  }
}

private func lastCaptureTime(_ runs: [CaptureRun], now: EpochMs) -> String {
  guard let lastStartedAt = runs.map(\.startedAt).max() else { return "None yet" }
  let lastRun = maldivesIsoTimestamp(lastStartedAt)
  let time = lastRun.dropFirst(11).prefix(5)
  return "\(dayTitle(String(lastRun.prefix(10)), today: maldivesToday(now))) \(time)"
}
