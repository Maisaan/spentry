import SpentryCore
import SwiftUI
import UIKit

/// iOS system colors plus the app's own light/dark pairs.
enum Colors {
  static let label = Color(uiColor: .label)
  static let secondaryLabel = Color(uiColor: .secondaryLabel)
  static let tertiaryLabel = Color(uiColor: .tertiaryLabel)
  static let separator = Color(uiColor: .separator)
  static let background = Color(uiColor: .systemBackground)
  static let fill = Color(uiColor: .tertiarySystemFill)
  static let secondaryFill = Color(uiColor: .secondarySystemFill)
  static let groupedFill = Color(uiColor: .secondarySystemBackground)
  static let warning = Color(uiColor: .systemOrange)
  static let success = Color(uiColor: .systemGreen)
  static let successSurface = dynamicColor(light: "#E3F7E8", dark: "#0F2A18")
  static let successOnSurface = dynamicColor(light: "#1E7A36", dark: "#30D158")
  static let warningSurface = dynamicColor(light: "#FFF4E0", dark: "#2B2010")
  static let warningOnSurface = dynamicColor(light: "#A15C00", dark: "#FFB340")
  static let destructive = Color(uiColor: .systemRed)
  static let tint = Color(uiColor: .link)
  static let accent = Color(uiColor: .systemBlue)
  static let pickedRow = Color(uiColor: .systemBlue).opacity(0.12)

  /// Fixed hex pairs for icon tints.
  enum IconHex {
    static let repaid = dynamicColor(light: "#248A3D", dark: "#30D158")
    static let addRepayment = dynamicColor(light: "#007AFF", dark: "#0A84FF")
  }
}

func categoryColor(_ group: SpendingGroupId) -> Color {
  let spendingGroup = spendingGroupById(group)
  return dynamicColor(light: spendingGroup.lightColor, dark: spendingGroup.darkColor)
}

func dynamicColor(light: String, dark: String) -> Color {
  let lightColor = UIColor(hex: light)
  let darkColor = UIColor(hex: dark)
  return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? darkColor : lightColor })
}

extension UIColor {
  /// `#RRGGBB`, as the palette writes it.
  convenience init(hex: String) {
    guard hex.count == 7, hex.hasPrefix("#"), let rgb = UInt32(hex.dropFirst(), radix: 16) else {
      preconditionFailure("Not a #RRGGBB color: \(hex)")
    }
    self.init(
      red: CGFloat((rgb >> 16) & 0xFF) / 255,
      green: CGFloat((rgb >> 8) & 0xFF) / 255,
      blue: CGFloat(rgb & 0xFF) / 255,
      alpha: 1
    )
  }
}

extension EnvironmentValues {
  /// Grouped cards are opaque on a plain background; on Liquid Glass they take a translucent fill so the glass shows through.
  @Entry var cardFill: Color = Colors.groupedFill
}
