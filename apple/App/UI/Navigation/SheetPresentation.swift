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
        .modifier(SheetBackground(sheet: sheet))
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
      sheet.screen.presentationDetents([.large])
    }
  }
}

/// A transaction's detail and the household help float on the system's Liquid Glass, like the home screen's selection bar; other sheets stay opaque.
private struct SheetBackground: ViewModifier {
  let sheet: Sheet

  func body(content: Content) -> some View {
    if sheet.floatsOnGlass {
      content.environment(\.cardFill, Colors.fill)
    } else {
      // Set again here, since a sheet opened from the glass one would otherwise inherit its translucent cards.
      content.presentationBackground(Colors.background).environment(\.cardFill, Colors.groupedFill)
    }
  }
}

/// The sheet is as tall as what it shows.
private struct FitContentDetent: ViewModifier {
  @State private var height: CGFloat = 0

  func body(content: Content) -> some View {
    content
      .fixedSize(horizontal: false, vertical: true)
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
      .presentationDetents(height > 0 ? [.height(height)] : [.medium])
  }
}

extension Sheet {
  var floatsOnGlass: Bool {
    switch self {
    case .transaction, .householdHelp: true
    default: false
    }
  }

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
