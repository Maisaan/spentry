import Foundation

public enum Bank: String, Codable, Sendable, CaseIterable {
  case BML
  case MIB
}

public struct CardTransaction: Equatable, Sendable {
  public var bank: Bank
  public var cardLast4: String
  public var occurredAt: String
  public var currency: String
  public var amountMinor: Int
  public var merchant: String
  public var merchantCountry: String?
  public var referenceNo: String?
  public var approvalCode: String

  public init(
    bank: Bank, cardLast4: String, occurredAt: String, currency: String, amountMinor: Int, merchant: String,
    merchantCountry: String? = nil, referenceNo: String? = nil, approvalCode: String
  ) {
    self.bank = bank
    self.cardLast4 = cardLast4
    self.occurredAt = occurredAt
    self.currency = currency
    self.amountMinor = amountMinor
    self.merchant = merchant
    self.merchantCountry = merchantCountry
    self.referenceNo = referenceNo
    self.approvalCode = approvalCode
  }
}

/// A transfer the bank texted; it doesn't say who received it.
public struct SmsTransfer: Equatable, Sendable {
  public var bank: Bank
  public var occurredAt: String
  public var currency: String
  public var amountMinor: Int
  public var referenceNo: String?

  public init(bank: Bank, occurredAt: String, currency: String, amountMinor: Int, referenceNo: String? = nil) {
    self.bank = bank
    self.occurredAt = occurredAt
    self.currency = currency
    self.amountMinor = amountMinor
    self.referenceNo = referenceNo
  }
}

let amountPattern = #"(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\.[0-9]{2}"#

func toMaldivesIsoTime(twoDigitYear: String, month: String, day: String, time: String) -> String? {
  let clock = time.split(separator: ":").compactMap { Int($0) }
  guard let year = Int(twoDigitYear), let month = Int(month), let day = Int(day), clock.count == 3,
    let instant = maldivesInstant(year: 2000 + year, month: month, day: day, hour: clock[0], minute: clock[1], second: clock[2])
  else { return nil }
  return maldivesIsoTimestamp(instant)
}

func toMinorUnits(_ amount: String) -> Int? {
  let pieces = amount.replacingOccurrences(of: ",", with: "").split(separator: ".", omittingEmptySubsequences: false)
  let whole = jsNumber(String(pieces[0]))
  let fraction = pieces.count > 1 ? jsNumber(String(pieces[1])) : .nan
  let minorUnits = whole * 100 + fraction
  return jsSafeInteger(minorUnits)
}
