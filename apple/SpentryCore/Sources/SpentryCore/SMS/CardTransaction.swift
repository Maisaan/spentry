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

/// The instant a bank text states as digits in Maldives time, or nil when that time doesn't exist.
func bankTime(
  twoDigitYear: Substring, month: Substring, day: Substring, hour: Substring, minute: Substring, second: Substring
) -> EpochMs? {
  guard let year = Int(twoDigitYear), let month = Int(month), let day = Int(day), let hour = Int(hour), let minute = Int(minute),
    let second = Int(second)
  else { return nil }
  return maldivesInstant(year: 2000 + year, month: month, day: day, hour: hour, minute: minute, second: second)
}
