import Foundation

// Covers "Fund Transfer" within MIB and "Favara Transfer" to other banks.
func parseMibTransferSms(_ text: String) -> SmsTransfer? {
  let transfer =
    /^(?:[A-Za-z0-9_]+ )?Transfer from your account [0-9*]+ for (?<currency>[A-Z]{3}) (?<amount>(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\.[0-9]{2}) was processed on (?<day>[0-9]{2})\/(?<month>[0-9]{2})\/20(?<year>[0-9]{2}) (?<hour>[0-9]{2}):(?<minute>[0-9]{2}):(?<second>[0-9]{2})\.\s+Ref\. no\.\s*(?<reference>\S+?)\.?\z/
  guard let match = text.firstMatch(of: transfer) else { return nil }

  let occurredAt = bankTime(
    twoDigitYear: match.year, month: match.month, day: match.day, hour: match.hour, minute: match.minute, second: match.second
  )
  guard let occurredAt, let amountMinor = hundredths(match.amount) else { return nil }
  return SmsTransfer(
    bank: .MIB, occurredAt: maldivesIsoTimestamp(occurredAt), currency: String(match.currency), amountMinor: amountMinor,
    referenceNo: String(match.reference)
  )
}

func parseMibCardTransactionSms(_ text: String) -> CardTransaction? {
  let posPurchase =
    /^Your POS PURCHASE from \*+(?<card>[0-9]{4}) for (?<amount>(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\.[0-9]{2}) (?<currency>[A-Z]{3}) at (?<merchant>.+?)(?:,\s*(?<country>[A-Z]{2}))?\s+on (?<day>[0-9]{2})\.(?<month>[0-9]{2})\.(?<year>[0-9]{2}) (?<hour>[0-9]{2}):(?<minute>[0-9]{2}) was processed successfully\.\s+Approval Code:\s*(?<approval>[^.\s]+)\.?\z/
  guard let match = text.firstMatch(of: posPurchase) else { return nil }

  let occurredAt = bankTime(
    twoDigitYear: match.year, month: match.month, day: match.day, hour: match.hour, minute: match.minute, second: "00"
  )
  let amountMinor = hundredths(match.amount)
  let merchant = match.merchant.trimmingSmsWhitespace()
  guard let occurredAt, let amountMinor, !merchant.isEmpty else { return nil }

  return CardTransaction(
    bank: .MIB,
    cardLast4: String(match.card),
    occurredAt: maldivesIsoTimestamp(occurredAt),
    currency: String(match.currency),
    amountMinor: amountMinor,
    merchant: merchant,
    merchantCountry: match.country.map(String.init),
    approvalCode: String(match.approval)
  )
}
