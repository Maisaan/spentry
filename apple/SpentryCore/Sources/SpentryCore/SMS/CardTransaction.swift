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

// Bank SMS timestamps are Maldives local time, which has no DST.
private let maldivesUtcOffset = "+05:00"

public let amountPattern = #"(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\.[0-9]{2}"#

public func toMaldivesIsoTime(twoDigitYear: String, month: String, day: String, time: String) -> String? {
  let year = 2000 + Int(jsNumber(twoDigitYear))
  let monthIndex = Int(jsNumber(month)) - 1
  let dayNumber = jsNumber(day)
  let calendarDate = utcParts(utcEpochMs(year: year, monthIndex: monthIndex, day: Int(dayNumber)))
  let isRealDate = calendarDate.year == year && calendarDate.month - 1 == monthIndex && Double(calendarDate.day) == dayNumber

  let parts = time.split(separator: ":", omittingEmptySubsequences: false).map { jsNumber(String($0)) }
  let isRealTime = parts.count == 3 && parts[0] <= 23 && parts[1] <= 59 && parts[2] <= 59

  guard isRealDate, isRealTime else { return nil }
  return "20\(twoDigitYear)-\(month)-\(day)T\(time)\(maldivesUtcOffset)"
}

public func toMinorUnits(_ amount: String) -> Int? {
  let pieces = amount.replacingOccurrences(of: ",", with: "").split(separator: ".", omittingEmptySubsequences: false)
  let whole = jsNumber(String(pieces[0]))
  let fraction = pieces.count > 1 ? jsNumber(String(pieces[1])) : .nan
  let minorUnits = whole * 100 + fraction
  guard minorUnits.isFinite, minorUnits == minorUnits.rounded(.towardZero), abs(minorUnits) <= Double(maxSafeInteger) else { return nil }
  return Int(minorUnits)
}
