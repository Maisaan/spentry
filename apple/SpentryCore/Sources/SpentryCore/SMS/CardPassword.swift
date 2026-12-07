import Foundation

public struct CardPassword: Equatable, Sendable {
  public var currency: String
  public var amountMinor: Int
  public var merchant: String

  public init(currency: String, amountMinor: Int, merchant: String) {
    self.currency = currency
    self.amountMinor = amountMinor
    self.merchant = merchant
  }
}

/// Sent when you pay online with a card; the purchase SMS normally follows within seconds.
public func parseCardPasswordSms(_ body: String) -> CardPassword? {
  let cardPasswordSms =
    #/^Your One Time Password is [0-9]{4,8} for transaction (?<currency>[A-Z]{3}) ?(?<amount>(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\.[0-9]{2}) at (?<merchant>.+?)\. It will expire after /#
  guard let match = body.trimmingSmsWhitespace().firstMatch(of: cardPasswordSms), let amountMinor = hundredths(match.amount) else { return nil }
  return CardPassword(currency: String(match.currency), amountMinor: amountMinor, merchant: String(match.merchant).trimmingSmsWhitespace())
}
