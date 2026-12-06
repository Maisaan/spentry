import Foundation

public struct MonthBreakdown: Equatable, Sendable {
  public var paidMinor: Int
  public var myShareMinor: Int
  public var owedToMeMinor: Int
  public var iOweMinor: Int

  public init(paidMinor: Int, myShareMinor: Int, owedToMeMinor: Int, iOweMinor: Int) {
    self.paidMinor = paidMinor
    self.myShareMinor = myShareMinor
    self.owedToMeMinor = owedToMeMinor
    self.iOweMinor = iOweMinor
  }
}

/// In the home currency; amounts in a currency without a rate are left out.
public func monthBreakdown(
  _ paidMinor: Int, _ monthEntries: [SplitEntry], _ allEntries: [SplitEntry], me: String, rates: ConversionRates
) -> MonthBreakdown {
  let home = { (currency: String, amountMinor: Int) in
    toHomeCurrency(CurrencyTotal(currency: currency, amountMinor: amountMinor), rates: rates) ?? 0
  }
  var myShareMinor = paidMinor
  for adjustment in shareAdjustments(monthEntries, me: me) {
    myShareMinor += home(adjustment.currency, adjustment.myShareOfTheirsMinor - adjustment.theirShareOfMineMinor)
  }
  var owedToMeMinor = 0
  var iOweMinor = 0
  for balance in outstandingBalances(allEntries, me: me) {
    owedToMeMinor += home(balance.currency, balance.owedToMeMinor)
    iOweMinor += home(balance.currency, balance.iOweMinor)
  }
  return MonthBreakdown(paidMinor: paidMinor, myShareMinor: myShareMinor, owedToMeMinor: owedToMeMinor, iOweMinor: iOweMinor)
}
