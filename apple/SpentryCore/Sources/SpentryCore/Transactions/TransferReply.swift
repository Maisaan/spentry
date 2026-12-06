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

private let amount = #"(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.[0-9]{1,2})?"#
private let amountWithCurrency = "(?:([A-Za-z]{3})\(JSRegex.space)*)?(\(amount))(?:\(JSRegex.space)*([A-Za-z]{3}))?"
private let amountOnly = JSRegex.compile(#"^"# + amountWithCurrency + #"\z"#)

/// Reads replies like `Ali, 500`, `Ali Mohamed, 1,250.50` or `Netflix, USD 17.99`.
public func parseTransferReply(_ reply: String) -> TransferDetails? {
  // Amounts can contain commas too, so try each comma as the name/amount split, leftmost first.
  for comma in reply.unicodeScalars.indices where reply.unicodeScalars[comma] == "," {
    let recipient = String(reply.unicodeScalars[..<comma]).jsTrimmed
    let amount = parseAmount(String(reply.unicodeScalars[reply.unicodeScalars.index(after: comma)...]))
    if !recipient.isEmpty, let amount {
      return TransferDetails(recipient: recipient, currency: amount.currency, amountMinor: amount.amountMinor)
    }
  }
  return nil
}

/// Reads `500`, `1,250.50`, `USD 20` or `20 USD`; a bare amount is in `defaultCurrency`.
public func parseAmount(_ text: String, defaultCurrency: String = homeCurrency) -> ParsedAmount? {
  guard let match = amountOnly.firstMatch(in: text.jsTrimmed) else { return nil }
  let (currencyBefore, amount, currencyAfter) = (match[1], match[2]!, match[3])
  if currencyBefore != nil && currencyAfter != nil { return nil }

  let pieces = amount.split(separator: ".", omittingEmptySubsequences: false)
  let fraction = pieces.count > 1 ? String(pieces[1]) : ""
  let paddedFraction = fraction + String(repeating: "0", count: max(0, 2 - fraction.count))
  guard let amountMinor = toMinorUnits("\(pieces[0]).\(paddedFraction)"), amountMinor != 0 else { return nil }
  return ParsedAmount(currency: (currencyBefore ?? currencyAfter ?? defaultCurrency).uppercased(), amountMinor: amountMinor)
}
