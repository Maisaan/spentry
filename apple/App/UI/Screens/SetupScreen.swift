import SwiftUI

// Set to an iCloud link of a shared automation once iOS is confirmed to import automations that way.
private let automationShareURL: URL? = nil

private let shortcutsURL = URL(string: "shortcuts://")

private struct SetupStep {
  let title: String
  let detail: String
}

private let steps = [
  SetupStep(title: "New automation", detail: "In Shortcuts, add a “When I receive a message” automation."),
  SetupStep(title: "Pick your banks", detail: "Sender: 455 (BML), IslamicBank (MIB). Turn off Confirm Before Run."),
  SetupStep(title: "Add “Log Bank SMS”", detail: "Set Message to Shortcut Input."),
]

struct SetupScreen: View {
  @Environment(\.openURL) private var openURL

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        if let automationShareURL {
          GlassButton("Add the automation", prominent: true, fullWidth: true, icon: .addCircle) {
            openURL(automationShareURL)
          }
          .padding(.bottom, 28)
        }

        VStack(alignment: .leading, spacing: 22) {
          ForEach(Array(steps.enumerated()), id: \.element.title) { index, step in
            StepRow(number: index + 1, step: step)
          }
        }
        .padding(.bottom, 32)

        GlassButton("Open Shortcuts", prominent: true, fullWidth: true, icon: .exportSquare) {
          if let shortcutsURL { openURL(shortcutsURL) }
        }
        Text("New purchases appear the next time you open Spentry.")
          .appFont(size: 13, lineHeight: 18)
          .foregroundStyle(Colors.secondaryLabel)
          .multilineTextAlignment(.center)
          .frame(maxWidth: .infinity)
          .padding(.top, 12)
      }
      .padding(.horizontal, 20)
      .padding(.top, 16)
      .padding(.bottom, 40)
    }
    .navigationTitle("SMS logging")
    .navigationBarTitleDisplayMode(.large)
  }
}

private struct StepRow: View {
  let number: Int
  let step: SetupStep

  var body: some View {
    HStack(alignment: .top, spacing: 14) {
      Text(String(number))
        .appFont(size: 15, weight: .bold)
        .foregroundStyle(.white)
        .frame(width: 28, height: 28)
        .background(Colors.accent, in: Circle())
      VStack(alignment: .leading, spacing: 0) {
        Text(step.title)
          .appFont(size: 17, weight: .semibold, lineHeight: 28)
          .foregroundStyle(Colors.label)
        Text(step.detail)
          .appFont(size: 15, lineHeight: 21)
          .foregroundStyle(Colors.secondaryLabel)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}
