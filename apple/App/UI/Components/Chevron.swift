import SwiftUI

/// The secondary-label arrow at the end of navigation rows and on expandable sections.
struct Chevron: View {
  enum Direction {
    case right, up, down

    var icon: IconsaxIconName {
      switch self {
      case .right: .arrowRight
      case .up: .arrowUp
      case .down: .arrowDown
      }
    }
  }

  var direction: Direction = .right
  var size: CGFloat = 14

  var body: some View {
    IconsaxIcon(name: direction.icon, size: size, color: Colors.secondaryLabel)
  }
}
