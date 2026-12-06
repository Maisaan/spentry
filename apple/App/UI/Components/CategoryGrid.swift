import SpentryCore
import SwiftUI

/// Every category as a tappable icon and label, three per row (four when compact); the selected one sits on glass.
struct CategoryGrid: View {
  let selected: CategoryId?
  let onPick: (CategoryId) -> Void
  var compact = false

  var body: some View {
    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: compact ? 4 : 3), spacing: 6) {
      ForEach(categories) { category in
        cell(category)
      }
    }
  }

  private func cell(_ category: SpentryCore.Category) -> some View {
    let isSelected = category.id == selected
    return Button {
      onPick(category.id)
    } label: {
      VStack(spacing: compact ? 6 : 8) {
        CategoryIcon(category: category.id, size: compact ? 42 : 52)
        Text(category.label)
          .appFont(size: compact ? 11 : 13)
          .foregroundStyle(Colors.label)
          .lineLimit(1)
      }
      .frame(maxWidth: .infinity)
      .padding(.vertical, compact ? 8 : 12)
      .background {
        if isSelected {
          Color.clear.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
      }
    }
    .buttonStyle(PressDimButtonStyle())
    .accessibilityLabel(category.label)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}
