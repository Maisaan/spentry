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

  // ICU's case-insensitive flag folds ſ onto s and the Kelvin sign onto k; JS's /i does not.
  @Test("folds only ASCII letters, like the JS /i flag", arguments: [
    ("apple.com bill", CategoryId.subscriptions),
    ("Sto", .groceries),
    ("\u{17F}TO", .other),
    ("DI\u{17F}NEY", .other),
    ("MAR\u{212A}ET", .other),
  ])
  func foldsOnlyASCIILetters(merchant: String, category: CategoryId) {
    #expect(guessCategory(merchant) == category)
  }
}
