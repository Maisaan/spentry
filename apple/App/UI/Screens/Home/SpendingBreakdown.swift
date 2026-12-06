import SpentryCore
import SwiftUI
import os

// Key predates the currency rows; renaming it would reset everyone's saved open state.
private let isOpenKey = "home.categoryBreakdownOpen"
private let iconSize: CGFloat = 32
private let rowInset: CGFloat = 16
private let iconGap: CGFloat = 14
private let log = Logger(subsystem: "com.maisaan.spentry", category: "SpendingBreakdown")

/// The colour bar of the month's spending per group; tapping it switches between a legend and rows that open each group.
struct SpendingBreakdown: View {
  let spending: [Spending]
  let rates: ConversionRates
  let convertedTotals: [ConvertedTotal]
  let month: Month
  let source: Source?
  let keyValueStore: KeyValueStore

  @State private var isOpen: Bool
  @Environment(Router.self) private var router

  init(
    spending: [Spending], rates: ConversionRates, convertedTotals: [ConvertedTotal], month: Month, source: Source?,
    keyValueStore: KeyValueStore
  ) {
    self.spending = spending
    self.rates = rates
    self.convertedTotals = convertedTotals
    self.month = month
    self.source = source
    self.keyValueStore = keyValueStore
    _isOpen = State(initialValue: readIsOpen(keyValueStore))
  }

  var body: some View {
    let totals = homeCurrencyTotalsByGroup(spending, rates: rates)
    if !totals.isEmpty {
      VStack(alignment: .leading, spacing: 12) {
        barToggle(totals)
        if isOpen && convertedTotals.contains(where: { $0.currency != homeCurrency }) {
          BreakdownGroup {
            ForEach(Array(convertedTotals.enumerated()), id: \.element.currency) { index, total in
              CurrencyRow(total: total, hasDivider: index > 0)
            }
          }
        }
        if isOpen {
          BreakdownGroup {
            ForEach(Array(totals.enumerated()), id: \.element.group) { index, total in
              GroupRow(total: total, largestMinor: totals[0].amountMinor, hasDivider: index > 0) { open(total.group) }
            }
          }
        } else {
          legend(totals)
        }
      }
      .padding(.top, 16)
    }
  }

  private func barToggle(_ totals: [GroupTotal]) -> some View {
    Button(action: toggle) {
      HStack(spacing: 10) {
        SpendingBar(totals: totals)
        Chevron(direction: isOpen ? .up : .down, size: 13)
      }
      .padding(.vertical, 8)
      .contentShape(Rectangle())
    }
    .buttonStyle(UnstyledButtonStyle())
    .padding(.vertical, -8)
    .accessibilityLabel("Spending breakdown")
    .accessibilityValue(isOpen ? "expanded" : "collapsed")
  }

  private func legend(_ totals: [GroupTotal]) -> some View {
    WrappingRow(columnGap: 16, rowGap: 6) {
      ForEach(totals, id: \.group) { total in
        HStack(spacing: 6) {
          RoundedRectangle(cornerRadius: 2)
            .fill(categoryColor(total.group))
            .frame(width: 8, height: 8)
          Text("\(spendingGroupById(total.group).label) \(legendAmount(total))")
            .appFont(size: 13)
            .foregroundStyle(Colors.secondaryLabel)
        }
      }
    }
    .padding(.top, -2)
  }

  private func legendAmount(_ total: GroupTotal) -> Text {
    Text(formatRoundedAmount(total.amountMinor))
      .fontWeight(.semibold)
      .monospacedDigit()
      .foregroundStyle(Colors.label)
  }

  private func toggle() {
    do {
      try keyValueStore.setItem(isOpenKey, String(!isOpen))
    } catch {
      log.error("Couldn't save the breakdown's open state: \(error, privacy: .public)")
    }
    isOpen.toggle()
  }

  private func open(_ group: SpendingGroupId) {
    if group == .lending {
      router.push(.lending)
    } else {
      router.push(.category(id: group.rawValue, month: month, source: source?.rawValue ?? ""))
    }
  }
}

private func readIsOpen(_ keyValueStore: KeyValueStore) -> Bool {
  do {
    return try keyValueStore.getItem(isOpenKey) == "true"
  } catch {
    log.error("Couldn't read the breakdown's open state: \(error, privacy: .public)")
    return false
  }
}

/// Each group's share of the bar is its share of the total, with 2-point gaps between them.
private struct SpendingBar: View {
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

private struct BreakdownGroup<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    VStack(spacing: 0) { content }
      .background(Colors.groupedFill)
      .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
  }
}

private struct CurrencyRow: View {
  let total: ConvertedTotal
  let hasDivider: Bool

  var body: some View {
    let label = total.currency == homeCurrency
      ? "Spent in \(homeCurrency)"
      : "\(total.currency) \(formatAmount(total.amountMinor))"
    let amount = formatAmount(total.homeAmountMinor)
    HStack {
      Text(label)
        .appFont(size: 17, lineHeight: 22)
        .foregroundStyle(Colors.label)
      Spacer(minLength: 0)
      Text(amount)
        .appFont(size: 17, lineHeight: 22)
        .monospacedDigit()
        .foregroundStyle(Colors.secondaryLabel)
    }
    .padding(.horizontal, rowInset)
    .padding(.vertical, 12)
    .overlay(alignment: .top) {
      if hasDivider { Hairline().padding(.leading, rowInset) }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(label), \(homeCurrency) \(amount)")
  }
}

private struct GroupRow: View {
  let total: GroupTotal
  let largestMinor: Int
  let hasDivider: Bool
  let onPress: () -> Void

  var body: some View {
    let label = spendingGroupById(total.group).label
    let amount = formatRoundedAmount(total.amountMinor)
    Button(action: onPress) {
      HStack(spacing: iconGap) {
        CategoryIcon(group: total.group, size: iconSize)
        VStack(spacing: 8) {
          HStack {
            Text(label)
              .appFont(size: 17, lineHeight: 22)
              .foregroundStyle(Colors.label)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
              Text(amount)
                .appFont(size: 17, lineHeight: 22)
                .monospacedDigit()
                .foregroundStyle(Colors.secondaryLabel)
              Chevron(size: 13)
            }
          }
          Meter(fraction: CGFloat(total.amountMinor) / CGFloat(largestMinor), color: categoryColor(total.group))
        }
      }
      .padding(.horizontal, rowInset)
      // Extra bottom padding offsets the space above the label's capitals.
      .padding(.top, 11)
      .padding(.bottom, 16)
      .overlay(alignment: .top) {
        if hasDivider { Hairline().padding(.leading, rowInset + iconSize + iconGap) }
      }
    }
    .buttonStyle(PressHighlightButtonStyle(pressed: Colors.fill))
    .accessibilityLabel("\(label), \(amount)")
  }
}

private struct Meter: View {
  let fraction: CGFloat
  let color: Color

  var body: some View {
    Colors.fill
      .frame(height: 4)
      .overlay(alignment: .leading) {
        GeometryReader { geometry in
          color
            .frame(width: geometry.size.width * fraction)
            .clipShape(RoundedRectangle(cornerRadius: 2))
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 2))
  }
}
