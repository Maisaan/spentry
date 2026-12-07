import SwiftUI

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
    // The bulk chevron fills only the middle third of its grid, so it's drawn larger than the space it takes.
    IconsaxIcon(name: direction.icon, size: size * glyphScale, color: Colors.secondaryLabel)
      .frame(width: size, height: size)
  }
}

private let glyphScale = 1.5
