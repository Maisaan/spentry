import SpentryCore
import SwiftUI

/// Iconsax icons in the asset catalog, bulk two-tone and outline. Raw values are stored in Core's categories and
/// spending groups, so they must not change.
enum IconsaxIconName: String, Sendable {
  case cart, reserve, bag, health, car, receipt, videoPlay, swap, happyEmoji, brush, category
  case moneySend, moneyReceive, addCircle, lock
  case user, people, eye, percentageCircle, infoCircle, sms
  case arrowRight, arrowDown, arrowUp

  /// A Core category or spending group icon; those are fixed names, so an unknown one is a programming error.
  init(_ name: String) {
    guard let icon = IconsaxIconName(rawValue: name) else { preconditionFailure("No iconsax icon named \(name)") }
    self = icon
  }

  var assetName: String {
    switch self {
    case .arrowRight, .arrowDown, .arrowUp: "iconsax-outline-\(kebabCase(rawValue))"
    default: "iconsax-bulk-\(kebabCase(rawValue))"
    }
  }
}

/// Iconsax Bold, except `arrowSwapHorizontal`, whose Bold form is a filled square, so it uses Outline.
enum SettingsTileIcon: String, Sendable {
  case sms, clipboardText, dollarCircle, arrowSwapHorizontal, lock, export

  var assetName: String { "iconsax-tile-\(kebabCase(rawValue))" }
}

/// Template PNGs for toolbars and menus.
enum ToolbarIcon: String, Sendable {
  case add, arrowLeft, arrowRight, clipboardImport, close, edit, galleryImport, home, logout, moneySend, more, percentageCircle
  case profileCircle, searchNormal, setting, trash, userAdd

  var assetName: String { "iconsax-\(kebabCase(rawValue))" }
}

/// Custom SF Symbols, for buttons and labels next to text.
enum IconsaxSymbol: String, Sendable {
  case arrowDown = "arrow-down"
  case documentCopy = "document-copy"
  case exportSquare = "export-square"
  case scan

  var assetName: String { "iconsax-\(rawValue)" }
}

extension Image {
  /// Tint it with `foregroundStyle`; it scales with `resizable()`.
  init(_ icon: IconsaxIconName) {
    self = Image(icon.assetName).renderingMode(.template)
  }

  init(_ icon: SettingsTileIcon) {
    self = Image(icon.assetName).renderingMode(.template)
  }

  init(_ icon: ToolbarIcon) {
    self = Image(icon.assetName).renderingMode(.template)
  }

  init(_ symbol: IconsaxSymbol) {
    self.init(symbol.assetName)
  }
}

/// A square icon drawn on the 24-point grid, scaled to `size`. Decorative, so VoiceOver skips it.
struct IconsaxIcon: View {
  let name: IconsaxIconName
  let size: CGFloat
  let color: Color

  var body: some View {
    Image(name)
      .resizable()
      .frame(width: size, height: size)
      .foregroundStyle(color)
      .accessibilityHidden(true)
  }
}

private func kebabCase(_ camelCase: String) -> String {
  camelCase.reduce(into: "") { result, character in
    if character.isUppercase { result += "-" + character.lowercased() } else { result.append(character) }
  }
}
