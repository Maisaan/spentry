import SwiftUI

extension View {
  func transactionSheetPadding() -> some View {
    padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 12)
  }
}

struct DetailGroup<Rows: View>: View {
  @ViewBuilder let rows: Rows

  @Environment(\.cardFill) private var cardFill

  var body: some View {
    VStack(spacing: 0) { rows }
      .padding(.leading, 14)
      .background(cardFill, in: RoundedRectangle(cornerRadius: 12))
  }
}

struct DetailField<Content: View>: View {
  var hasDivider = false
  var spacing: CGFloat = 12
  @ViewBuilder let content: Content

  var body: some View {
    VStack(spacing: 0) {
      if hasDivider { Hairline() }
      HStack(spacing: spacing) { content }
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .padding(.trailing, 14)
    }
  }
}
