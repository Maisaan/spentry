import SpentryCore
import SwiftUI

struct ReviewBanner: View {
  let possibleTransferCount: Int
  let missedPurchaseCount: Int
  let unreadableSmsCount: Int

  @Environment(Router.self) private var router

  var body: some View {
    HomeBanner(background: Colors.warningSurface) {
      BannerText(text: parts.joined(separator: " · "), color: Colors.warningOnSurface)
      GlassButton("Review", prominent: true, size: .small) { router.push(.review) }
    }
  }

  private var parts: [String] {
    var parts: [String] = []
    if possibleTransferCount > 0 {
      parts.append(possibleTransferCount == 1 ? "1 possible transfer" : "\(possibleTransferCount) possible transfers")
    }
    if missedPurchaseCount > 0 {
      parts.append(missedPurchaseCount == 1 ? "1 possible missed purchase" : "\(missedPurchaseCount) possible missed purchases")
    }
    if unreadableSmsCount > 0 { parts.append("\(unreadableSmsCount) unreadable SMS") }
    return parts
  }
}

struct OwedLendingBanner: View {
  let owedLending: OwedLending

  @Environment(Router.self) private var router

  var body: some View {
    let owed = formatAmount(homeCurrencyTotal(owedLending.owedTotals, rates: ConversionSettings.shared.rates))
    HomeBanner(background: Colors.successSurface) {
      IconsaxIcon(name: .moneyReceive, size: 20, color: Colors.IconHex.repaid)
      BannerText(text: "\(owedLending.count) lent · \(owed) owed back", color: Colors.successOnSurface)
      GlassButton("Lending", size: .small) { router.push(.lending) }
    }
  }
}

private struct HomeBanner<Content: View>: View {
  let background: Color
  @ViewBuilder let content: Content

  var body: some View {
    HStack(spacing: 8) { content }
      .padding(.vertical, 10)
      .padding(.leading, 14)
      .padding(.trailing, 10)
      .background(background, in: RoundedRectangle(cornerRadius: 12))
      .padding(.horizontal, 20)
      .padding(.top, 16)
  }
}

private struct BannerText: View {
  let text: String
  let color: Color

  var body: some View {
    Text(text)
      .appFont(size: 15, weight: .medium)
      .foregroundStyle(color)
      .lineLimit(1)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}
