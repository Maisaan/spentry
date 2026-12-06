import Foundation

// Sent when you pay online with a card; the purchase SMS normally follows within seconds.
private let cardPasswordSms = JSRegex.compile(
  #"^Your One Time Password is [0-9]{4,8} for transaction (?<currency>[A-Z]{3}) ?(?<amount>"# + amountPattern
    + #") at (?<merchant>"# + JSRegex.anyButLineTerminator + #"+?)\. It will expire after "#
)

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

public func parseCardPasswordSms(_ body: String) -> CardPassword? {
  guard let groups = cardPasswordSms.firstMatch(in: body.jsTrimmed), let amountMinor = toMinorUnits(groups["amount"]!) else { return nil }
  return CardPassword(currency: groups["currency"]!, amountMinor: amountMinor, merchant: groups["merchant"]!.jsTrimmed)
}
