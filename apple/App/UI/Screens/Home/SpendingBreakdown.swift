import SpentryCore
import SwiftUI
import os

private let rowInset: CGFloat = 16
private let shareFillOpacity = 0.28
private let openAnimation = Animation.smooth(duration: 0.45)
private let log = Logger(category: "SpendingBreakdown")

/// The month's spending per group: a colour bar that opens into a row per group, each tinted to its share.
struct SpendingBreakdown: View {
  let spending: [Spending]
  let rates: ConversionRates
  let convertedTotals: [ConvertedTotal]
  let month: Month
  let source: Source?
  @Binding var isOpen: Bool
  let settings: SettingsStore

  @Environment(Router.self) private var router

  var body: some View {
    let totals = homeCurrencyTotalsByGroup(spending, rates: rates)
    if !totals.isEmpty {
      VStack(alignment: .leading, spacing: 0) {
        if isOpen {
          VStack(alignment: .leading, spacing: 6) {
            header
            VStack(spacing: 12) {
              if convertedTotals.contains(where: { $0.currency != homeCurrency }) {
                BreakdownGroup {
                  ForEach(Array(convertedTotals.enumerated()), id: \.element.currency) { index, total in
                    CurrencyRow(total: total, hasDivider: index > 0)
                  }
                }
              }
              GroupRows(totals: totals, open: open)
            }
          }
          .transition(BreakdownRevealTransition())
        } else {
          barToggle(totals)
            .transition(.opacity)
        }
      }
      .padding(.top, 16)
    }
  }

  private func barToggle(_ totals: [GroupTotal]) -> some View {
    Button(action: toggle) {
      HStack(spacing: 10) {
        SpendingBar(totals: totals)
        Chevron(direction: .down, size: 13)
      }
      .padding(.vertical, 8)
      .contentShape(Rectangle())
    }
    .buttonStyle(UnstyledButtonStyle())
    .padding(.vertical, -8)
    .accessibilityLabel("Spending breakdown")
    .accessibilityValue("collapsed")
  }

  private var header: some View {
    Button(action: toggle) {
      HStack {
        Text("Spending by category")
          .appFont(size: 13, weight: .semibold)
          .foregroundStyle(Colors.secondaryLabel)
        Spacer(minLength: 0)
        Chevron(direction: .up, size: 13)
      }
      .padding(.vertical, 8)
      .contentShape(Rectangle())
    }
    .buttonStyle(UnstyledButtonStyle())
    .padding(.vertical, -8)
    .accessibilityLabel("Spending breakdown")
    .accessibilityValue("expanded")
  }

  private func toggle() {
    do {
      try settings.update { $0.isSpendingBreakdownOpen = !isOpen }
    } catch {
      log.error("Couldn't save the breakdown's open state: \(error, privacy: .public)")
    }
    withAnimation(openAnimation) { isOpen.toggle() }
  }

  private func open(_ group: SpendingGroupId) {
    switch group {
    case .lending: router.push(.lending)
    case .category(let category): router.push(.category(category, month: month, source: source))
    }
  }
}

func isSpendingBreakdownSavedOpen(_ settings: SettingsStore) -> Bool {
  do {
    return try settings.load().isSpendingBreakdownOpen
  } catch {
    log.error("Couldn't read the breakdown's open state: \(error, privacy: .public)")
    return false
  }
}

extension EnvironmentValues {
  @Entry var isBreakdownRevealed = true
}

/// Fades the open breakdown in and tells its rows, which stagger their own entrance off it.
/// A transition only runs on an animated insertion, so rows already open at launch or scrolled back into view stay still.
struct BreakdownRevealTransition: Transition {
  func body(content: Content, phase: TransitionPhase) -> some View {
    content
      .opacity(phase.isIdentity ? 1 : 0)
      .environment(\.isBreakdownRevealed, phase.isIdentity)
  }
}

/// Each group's share of the bar is its share of the total, with 2-point gaps between them.
struct SpendingBar: View {
  let totals: [GroupTotal]

  var body: some View {
    Color.clear
      .frame(height: 10)
      .frame(maxWidth: .infinity)
      .overlay {
        GeometryReader { geometry in
          let sum = CGFloat(totals.reduce(0) { $0 + $1.amountMinor })
          let gaps = 2 * CGFloat(totals.count - 1)
          let widthPerMinor = sum > 0 ? max(0, geometry.size.width - gaps) / sum : 0
          HStack(spacing: 2) {
            ForEach(totals, id: \.group) { total in
              categoryColor(total.group).frame(width: CGFloat(total.amountMinor) * widthPerMinor)
            }
          }
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 5))
  }
}

struct BreakdownGroup<Content: View>: View {
  @ViewBuilder let content: Content

  @Environment(\.cardFill) private var cardFill

  var body: some View {
    VStack(spacing: 0) { content }
      .background(cardFill)
      .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
  }
}

/// The home currency's own spending, then each converted currency with its original amount beside the code;
/// the right column is all home currency, so it adds up to the month's total.
struct CurrencyRow: View {
  let total: ConvertedTotal
  let hasDivider: Bool

  var body: some View {
    let isHome = total.currency == homeCurrency
    let original = formatAmount(total.amountMinor)
    let amount = formatAmount(total.homeAmountMinor)
    HStack(spacing: 8) {
      Text(total.currency)
        .appFont(size: 17, weight: .semibold, lineHeight: 22)
        .foregroundStyle(Colors.label)
      if !isHome {
        Text(original)
          .appFont(size: 17, lineHeight: 22)
          .monospacedDigit()
          .foregroundStyle(Colors.secondaryLabel)
      }
      Spacer(minLength: 0)
      Text(amount)
        .appFont(size: 17, lineHeight: 22)
        .monospacedDigit()
        .foregroundStyle(Colors.label)
    }
    .padding(.horizontal, rowInset)
    .padding(.vertical, 11)
    .overlay(alignment: .top) {
      if hasDivider { Hairline().padding(.leading, rowInset) }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(isHome ? "Spent in \(homeCurrency), \(amount)" : "\(total.currency) \(original), \(homeCurrency) \(amount)")
  }
}

struct GroupRows: View {
  let totals: [GroupTotal]
  var open: ((SpendingGroupId) -> Void)?

  var body: some View {
    let sum = totals.reduce(0) { $0 + $1.amountMinor }
    BreakdownGroup {
      ForEach(Array(totals.enumerated()), id: \.element.group) { index, total in
        GroupRow(total: total, sumMinor: sum, largestMinor: totals[0].amountMinor, index: index, onPress: open.map { open in { open(total.group) } })
      }
    }
  }
}

/// A row tinted behind its text to the group's share of the largest group, so the rows read as a bar chart.
private struct GroupRow: View {
  let total: GroupTotal
  let sumMinor: Int
  let largestMinor: Int
  let index: Int
  let onPress: (() -> Void)?

  @Environment(\.isBreakdownRevealed) private var isRevealed

  var body: some View {
    let group = spendingGroupById(total.group)
    let label = "\(group.label), \(formatRoundedAmount(total.amountMinor)), \(formatShare(total.amountMinor, of: sumMinor))"
    if let onPress {
      Button(action: onPress) { content(group) }
        .buttonStyle(PressHighlightButtonStyle(pressed: Colors.fill))
        .accessibilityLabel(label)
    } else {
      content(group)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
  }

  private func content(_ group: SpendingGroup) -> some View {
    let color = categoryColor(total.group)
    let fraction = CGFloat(total.amountMinor) / CGFloat(largestMinor)
    return HStack(spacing: 10) {
      IconsaxIcon(name: IconsaxIconName(group.icon), size: 18, color: color)
      Text(group.label)
        .appFont(size: 17, lineHeight: 22)
        .foregroundStyle(Colors.label)
      Spacer(minLength: 0)
      Text(formatRoundedAmount(total.amountMinor))
        .appFont(size: 17, lineHeight: 22)
        .monospacedDigit()
        .foregroundStyle(Colors.label)
      Text(formatShare(total.amountMinor, of: sumMinor))
        .appFont(size: 13)
        .monospacedDigit()
        .foregroundStyle(Colors.secondaryLabel)
        .frame(minWidth: 32, alignment: .trailing)
    }
    .opacity(isRevealed ? 1 : 0)
    .offset(y: isRevealed ? 0 : -3)
    .animation(revealAnimation(after: 0.08), value: isRevealed)
    .padding(.horizontal, 14)
    .padding(.vertical, 11)
    .background(alignment: .leading) {
      GeometryReader { geometry in
        color.opacity(shareFillOpacity)
          .frame(width: geometry.size.width * (isRevealed ? fraction : 0))
          .animation(revealAnimation(after: 0.12), value: isRevealed)
      }
    }
    .overlay(alignment: .top) {
      if index > 0 { Hairline() }
    }
    .contentShape(Rectangle())
  }

  private func revealAnimation(after delay: Double) -> Animation {
    isRevealed ? .smooth(duration: 0.5).delay(delay + Double(index) * 0.022) : .smooth(duration: 0.2)
  }
}
