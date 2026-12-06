import SpentryCore
import SwiftUI

// Asset names come from apple/scripts/make-icon-assets.py, which builds the catalog from the Expo app's icons.

/// The icons `IconsaxIcon` drew with react-native-svg: bulk two-tone (`iconsax-bulk-paths.ts`) and outline
/// (`iconsax-outline-paths.ts`). Raw values are the TS names, which Core's categories and spending groups carry.
enum IconsaxIconName: String, CaseIterable, Sendable {
  case cart, reserve, bag, health, car, receipt, videoPlay, swap, happyEmoji, brush, category
  case moneySend, moneyReceive, addCircle, sms, clipboardText, dollarCircle, arrowSwapHorizontal, lock, export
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

/// `ICONSAX_TOOLBAR_ICONS`: template PNGs for toolbars and menus.
enum ToolbarIcon: String, CaseIterable, Sendable {
  case add, arrowLeft, arrowRight, clipboardImport, edit, home, logout, moneySend, more, percentageCircle, profileCircle
  case setting, trash, userAdd

  var assetName: String { "iconsax-\(kebabCase(rawValue))" }
}

/// `IconsaxSymbol` (`iconsax-symbol.ts`): custom SF Symbols, for buttons and labels next to text.
enum IconsaxSymbol: String, CaseIterable, Sendable {
  case addCircle = "add-circle"
  case arrowDown = "arrow-down"
  case check
  case documentCopy = "document-copy"
  case exportSquare = "export-square"
  case scan

  /// `iconsaxAssetName(symbol)`
  var assetName: String { "iconsax-\(rawValue)" }
}

extension Image {
  /// Tint it with `foregroundStyle`; it scales with `resizable()` like the SVG did.
  init(_ icon: IconsaxIconName) {
    self = Image(icon.assetName).renderingMode(.template)
  }

  init(_ icon: ToolbarIcon) {
    self = Image(icon.assetName).renderingMode(.template)
  }

  init(_ symbol: IconsaxSymbol) {
    self.init(symbol.assetName)
  }
}

/// `<IconsaxIcon name size color />`: a square icon drawn on the 24-point grid, scaled to `size`. Like the SVG, it is
/// not an accessibility element.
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
