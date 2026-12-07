import Foundation

public struct TransferDetails: Equatable, Sendable {
  public var recipient: String
  public var currency: String
  public var amountMinor: Int

  public init(recipient: String, currency: String, amountMinor: Int) {
    self.recipient = recipient
    self.currency = currency
    self.amountMinor = amountMinor
  }
}

public struct ParsedAmount: Equatable, Sendable {
  public var currency: String
  public var amountMinor: Int

  public init(currency: String, amountMinor: Int) {
    self.currency = currency
    self.amountMinor = amountMinor
  }
}

/// Reads replies like `Ali, 500`, `Ali Mohamed, 1,250.50` or `Netflix, USD 17.99`.
func parseTransferReply(_ reply: String) -> TransferDetails? {
  // Amounts can contain commas too, so try each comma as the name/amount split, leftmost first.
  for comma in reply.unicodeScalars.indices where reply.unicodeScalars[comma] == "," {
    let recipient = String(reply.unicodeScalars[..<comma]).trimmingCharacters(in: .whitespacesAndNewlines)
    let amount = parseAmount(String(reply.unicodeScalars[reply.unicodeScalars.index(after: comma)...]))
    if !recipient.isEmpty, let amount {
      return TransferDetails(recipient: recipient, currency: amount.currency, amountMinor: amount.amountMinor)
    }
  }
  return nil
}

/// Reads `500`, `1,250.50`, `USD 20` or `20 USD`; a bare amount is in `defaultCurrency`.
public func parseAmount(_ text: String, defaultCurrency: String = homeCurrency) -> ParsedAmount? {
  let amountWithCurrency =
    /(?:(?<currencyBefore>[A-Za-z]{3})\s*)?(?<amount>(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]{1,2})?)(?:\s*(?<currencyAfter>[A-Za-z]{3}))?/
  guard let match = text.trimmingCharacters(in: .whitespacesAndNewlines).wholeMatch(of: amountWithCurrency) else { return nil }
  if match.currencyBefore != nil && match.currencyAfter != nil { return nil }

  guard let amountMinor = hundredths(match.amount), amountMinor != 0 else { return nil }
  let currency = match.currencyBefore ?? match.currencyAfter
  return ParsedAmount(currency: (currency.map(String.init) ?? defaultCurrency).uppercased(), amountMinor: amountMinor)
}
