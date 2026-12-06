import SpentryCore
import SwiftUI

/// Day sections of transaction rows for a `LazyVStack`. Headers scroll away with their rows, as the Expo
/// `SectionList`'s sticky headers did: they stuck behind the navigation bar, out of sight.
struct TransactionDaySections: View {
  let sections: [DaySection]
  let today: LocalDate

  var body: some View {
    ForEach(sections) { section in
      Section {
        ForEach(Array(section.data.enumerated()), id: \.element.id) { index, transaction in
          if index > 0 { RowSeparator() }
          TransactionRow(transaction: transaction)
        }
      } header: {
        DaySectionHeader(section: section, today: today)
      }
    }
  }
}

/// The centred grey line a list shows instead of rows, or in red for a failed load.
struct ListMessage: View {
  let text: String
  var color: Color = Colors.secondaryLabel

  var body: some View {
    Text(text)
      .appFont(size: 15)
      .foregroundStyle(color)
      .multilineTextAlignment(.center)
      .padding(32)
      .frame(maxWidth: .infinity)
  }
}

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

/// React Native's `flexDirection: 'row', flexWrap: 'wrap'` with `alignItems: 'center'` and row and column gaps.
struct WrappingRow: Layout {
  var columnGap: CGFloat
  var rowGap: CGFloat = 0

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let rows = arrange(subviews, maxWidth: proposal.width ?? .infinity)
    let width = rows.map(\.width).max() ?? 0
    let height = rows.map(\.height).reduce(0, +) + rowGap * CGFloat(max(rows.count - 1, 0))
    let proposedWidth = proposal.width.flatMap { $0.isFinite ? $0 : nil }
    return CGSize(width: proposedWidth ?? width, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var y = bounds.minY
    for row in arrange(subviews, maxWidth: bounds.width) {
      var x = bounds.minX
      for index in row.indices {
        let size = subviews[index].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
        x += size.width + columnGap
      }
      y += row.height + rowGap
    }
  }

  private struct Row {
    var indices: [Int] = []
    var width: CGFloat = 0
    var height: CGFloat = 0
  }

  private func arrange(_ subviews: Subviews, maxWidth: CGFloat) -> [Row] {
    var rows: [Row] = []
    var current = Row()
    for index in subviews.indices {
      let size = subviews[index].sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
      let widthWithItem = current.indices.isEmpty ? size.width : current.width + columnGap + size.width
      if !current.indices.isEmpty && widthWithItem > maxWidth {
        rows.append(current)
        current = Row()
      }
      current.width = current.indices.isEmpty ? size.width : current.width + columnGap + size.width
      current.height = max(current.height, size.height)
      current.indices.append(index)
    }
    if !current.indices.isEmpty { rows.append(current) }
    return rows
  }
}
