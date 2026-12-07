import SpentryCore
import SwiftUI

/// Iconsax bulk icons in the asset catalog. Raw values are stored in Core's categories and spending groups, so they
/// must not change.
enum IconsaxIconName: String, Sendable {
  case cart, reserve, bag, health, car, receipt, videoPlay, swap, happyEmoji, brush, category
  case moneySend, moneyReceive, addCircle, sms, clipboardText, dollarCircle, arrowSwapHorizontal, lock, export
  case arrowRight, arrowDown, arrowUp, closeCircle

  /// A Core category or spending group icon; those are fixed names, so an unknown one is a programming error.
  init(_ name: String) {
    guard let icon = IconsaxIconName(rawValue: name) else { preconditionFailure("No iconsax icon named \(name)") }
    self = icon
  }

  var assetName: String { "iconsax-bulk-\(kebabCase(rawValue))" }
}

/// Template PNGs for toolbars and menus.
enum ToolbarIcon: String, Sendable {
  case add, arrowSquareDown, arrowSquareLeft, arrowSquareRight, arrowSquareUp, clipboardImport, edit, home, logout
  case moneySend, more, percentageCircle, profileCircle, setting, tickCircle, trash, userAdd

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
  /// Holds a toolbar icon's space, so menu items without one line up with those that have one.
  static let blankToolbarIcon = Image(uiImage: UIGraphicsImageRenderer(size: toolbarIconSize).image { _ in })

  /// Tint it with `foregroundStyle`; it scales with `resizable()`.
  init(_ icon: IconsaxIconName) {
    self = Image(icon.assetName).renderingMode(.template)
  }

  init(_ icon: ToolbarIcon) {
    self = Image(icon.assetName).renderingMode(.template)
  }

  /// Hierarchical, or the faded layer draws solid and hides the shape on top of it.
  init(_ symbol: IconsaxSymbol) {
    self = Image(symbol.assetName).symbolRenderingMode(.hierarchical)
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

/// make-iconsax-assets.py renders the toolbar PNGs at this size.
private let toolbarIconSize = CGSize(width: 22, height: 22)

private func kebabCase(_ camelCase: String) -> String {
  camelCase.reduce(into: "") { result, character in
    if character.isUppercase { result += "-" + character.lowercased() } else { result.append(character) }
  }
}
