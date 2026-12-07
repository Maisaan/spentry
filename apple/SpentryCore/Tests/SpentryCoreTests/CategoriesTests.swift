import Foundation
import Testing
@testable import SpentryCore

@Suite("guessCategory") struct CategoriesTests {
  @Test("files %s under %s", arguments: [
    ("SUPERMART", CategoryId.groceries),
    ("ADK PHARMACY 19", .health),
    ("Netflix.com", .subscriptions),
    ("DHIRAAGU", .bills),
    ("SEAGULL CAFE", .food),
    ("STO PETROL", .transport),
    ("BABY MART", .baby),
    ("STOCKMAN", .other),
  ])
  func filesMerchantUnderCategory(merchant: String, category: CategoryId) {
    #expect(guessCategory(merchant) == category)
  }

  @Test("ignores case", arguments: [
    ("apple.com bill", CategoryId.subscriptions),
    ("Sto", .groceries),
  ])
  func ignoresCase(merchant: String, category: CategoryId) {
    #expect(guessCategory(merchant) == category)
  }
}
