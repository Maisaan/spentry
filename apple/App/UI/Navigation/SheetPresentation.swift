import SwiftUI

extension View {
  /// Presents `router.sheets`, each inside the one below, so they stack as form sheets.
  func sheetStack(_ router: Router) -> some View {
    modifier(SheetLevel(router: router, level: 0))
  }
}

private struct SheetLevel: ViewModifier {
  let router: Router
  let level: Int

  func body(content: Content) -> some View {
    content.sheet(item: router.sheetBinding(at: level)) { sheet in
      SheetContent(sheet: sheet)
        .presentationDragIndicator(.visible)
        .modifier(SheetBackground())
        .modifier(SheetLevel(router: router, level: level + 1))
    }
  }
}

private struct SheetContent: View {
  let sheet: Sheet

  var body: some View {
    if sheet.fitsContent {
      sheet.screen.modifier(FitContentDetent())
    } else {
      sheet.screen.presentationDetents([.belowFullHeight])
    }
  }
}

/// Every sheet floats on the system's Liquid Glass, like the home screen's selection bar.
private struct SheetBackground: ViewModifier {
  func body(content: Content) -> some View {
    content.environment(\.cardFill, Colors.fill)
  }
}

/// The sheet is as tall as what it shows, and scrolls once that's taller than the screen allows.
private struct FitContentDetent: ViewModifier {
  @State private var contentHeight: CGFloat = 0
  @State private var visibleHeight: CGFloat = 0

  // Asking for more than the screen allows clamps the sheet to full height, where it turns opaque.
  private var overflows: Bool { contentHeight > visibleHeight + 1 }

  func body(content: Content) -> some View {
    ScrollView {
      content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
    }
    .scrollBounceBehavior(.basedOnSize)
    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { visibleHeight = $0 }
    .presentationDetents(contentHeight == 0 ? [.medium] : overflows ? [.belowFullHeight] : [.height(contentHeight)])
  }
}

extension PresentationDetent {
  /// iOS 26 turns a sheet opaque at full height, so tall sheets stop just below it to keep their Liquid Glass.
  fileprivate static let belowFullHeight = Self.custom(BelowFullHeight.self)
}

private let glassGapBelowFullHeight: CGFloat = 40

private struct BelowFullHeight: CustomPresentationDetent {
  static func height(in context: Context) -> CGFloat? {
    context.maxDetentValue - glassGapBelowFullHeight
  }
}

extension Sheet {
  @ViewBuilder
  @MainActor var screen: some View {
    switch self {
    case .add(let slip): AddScreen(slip: slip)
    case .transaction(let id): TransactionScreen(id: id)
    case .chooseCategory(let transactionId): ChooseCategoryScreen(transactionId: transactionId)
    case .chooseCategoryForMany(let transactionIds, let current, let includesCardPurchases):
      ChooseCategoryForManyScreen(transactionIds: transactionIds, current: current, includesCardPurchases: includesCardPurchases)
    case .addRepayment(let lendingId): AddRepaymentScreen(lendingId: lendingId)
    case .householdCreate: HouseholdCreateScreen()
    case .householdJoin: HouseholdJoinScreen()
    case .householdRatio: HouseholdRatioScreen()
    case .householdHelp(let topic): HouseholdHelpScreen(topic: topic)
    }
  }
}

extension Route {
  @ViewBuilder
  @MainActor var screen: some View {
    switch self {
    case .review: ReviewScreen()
    case .setup: SetupScreen()
    case .captureLog: CaptureLogScreen()
    case .settings: SettingsScreen()
    case .category(let category, let month, let source): CategoryScreen(category: category, month: month, source: source)
    case .lending: LendingScreen()
    case .household: HouseholdScreen()
    }
  }
}
