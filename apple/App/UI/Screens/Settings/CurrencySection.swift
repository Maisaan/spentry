import SpentryCore
import SwiftUI

struct CurrencySection: View {
  @State private var rateText: String

  init() {
    _rateText = State(initialValue: ConversionSettings.shared.usdRate.map(formatConversionRate) ?? "")
  }

  private var isInvalid: Bool {
    rateText.trimmingCharacters(in: .whitespacesAndNewlines) != "" && parseConversionRate(rateText) == nil
  }

  var body: some View {
    SettingsSection(title: "Currency", footer: isInvalid ? "Enter a number like 15.42." : nil, isFooterError: true) {
      SettingsRow("Convert USD to \(homeCurrency)", icon: .dollarCircle, iconColor: .green) {
        Toggle(
          "Convert USD to \(homeCurrency)",
          isOn: Binding(
            get: { ConversionSettings.shared.convertsUsd },
            set: { converts in saveSetting { try ConversionSettings.shared.setConvertsUsd(converts) } }
          )
        )
        .labelsHidden()
      }
      if ConversionSettings.shared.convertsUsd {
        SettingsRow("1 USD", icon: .arrowSwapHorizontal, iconColor: .teal, value: homeCurrency) {
          FormTextField(text: Binding(get: { rateText }, set: changeRate), placeholder: "Not set")
            .keyboardType(.decimalPad)
            .appFont(size: 17)
            .foregroundStyle(Colors.label)
            .multilineTextAlignment(.trailing)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("\(homeCurrency) per US dollar")
        }
      }
    }
  }

  private func changeRate(_ text: String) {
    rateText = text
    if text.trimmingCharacters(in: .whitespacesAndNewlines) == "" {
      saveSetting { try ConversionSettings.shared.setUsdRate(nil) }
    } else if let rate = parseConversionRate(text) {
      saveSetting { try ConversionSettings.shared.setUsdRate(rate) }
    }
  }
}

@MainActor
func saveSetting(_ write: () throws -> Void) {
  do {
    try write()
  } catch {
    showAlert("Couldn’t save the setting", error.localizedDescription)
  }
}
