import SwiftUI
import UIKit

extension View {
  /// The system font at a point size scaled by the app's own text-size table rather than a text style.
  func appFont(size: CGFloat, weight: Font.Weight = .regular, lineHeight: CGFloat? = nil) -> some View {
    modifier(AppFont(size: size, weight: weight, lineHeight: lineHeight))
  }
}

private struct AppFont: ViewModifier {
  let size: CGFloat
  let weight: Font.Weight
  let lineHeight: CGFloat?
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  func body(content: Content) -> some View {
    let scale = textSizeScale(dynamicTypeSize)
    let fontSize = size * scale
    let extraLeading = lineHeight.map { max(0, $0 * scale - UIFont.systemFont(ofSize: fontSize).lineHeight) } ?? 0
    content
      .font(.system(size: fontSize, weight: weight))
      .lineSpacing(extraLeading)
      .padding(.vertical, extraLeading / 2)
  }
}

/// The factor the app applies to a point size at each Dynamic Type setting.
func textSizeScale(_ size: DynamicTypeSize) -> CGFloat {
  switch size {
  case .xSmall: 0.823
  case .small: 0.882
  case .medium: 0.941
  case .large: 1.0
  case .xLarge: 1.118
  case .xxLarge: 1.235
  case .xxxLarge: 1.353
  case .accessibility1: 1.786
  case .accessibility2: 2.143
  case .accessibility3: 2.643
  case .accessibility4: 3.143
  case .accessibility5: 3.571
  @unknown default: 1.0
  }
}

/// One physical pixel tall.
struct Hairline: View {
  var color: Color = Colors.separator
  @Environment(\.displayScale) private var displayScale

  var body: some View {
    color.frame(height: 1 / displayScale)
  }
}
