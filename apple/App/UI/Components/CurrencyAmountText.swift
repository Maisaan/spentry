import SpentryCore
import SwiftUI

/// `MVR 5,376.75`: a small grey currency code before a large amount, as one line of text.
struct CurrencyAmountText: View {
  let currency: String
  let amountMinor: Int
  var amountSize: CGFloat = 32
  var amountKerning: CGFloat = -0.6
  var currencySize: CGFloat = 18
  var amountColor: Color = Colors.label

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let scale = reactNativeFontScale(dynamicTypeSize)
    let currencyText = Text("\(currency) ")
      .font(.system(size: currencySize * scale, weight: .medium))
      .foregroundStyle(Colors.secondaryLabel)
    let amountText = Text(formatAmount(amountMinor))
      .font(.system(size: amountSize * scale, weight: .semibold))
      .kerning(amountKerning)
      .foregroundStyle(amountColor)
    Text("\(currencyText)\(amountText)")
      .monospacedDigit()
  }
}
