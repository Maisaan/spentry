import SpentryCore
import SwiftUI

private let tileTint = 0.2

/// A spending group's icon on a round tile of its own color. Decorative: rows name the category in their label.
struct CategoryIcon: View {
  let group: SpendingGroupId
  var size: CGFloat = 34

  init(group: SpendingGroupId, size: CGFloat = 34) {
    self.group = group
    self.size = size
  }

  init(category: CategoryId, size: CGFloat = 34) {
    self.init(group: .category(category), size: size)
  }

  var body: some View {
    let color = categoryColor(group)
    IconsaxIcon(name: IconsaxIconName(spendingGroupById(group).icon), size: size * 0.56, color: color)
      .frame(width: size, height: size)
      .background(withAlpha(color, tileTint), in: Circle())
      .accessibilityHidden(true)
  }
}
