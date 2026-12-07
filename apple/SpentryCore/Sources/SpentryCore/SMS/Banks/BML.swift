import Foundation

func parseBmlCardTransactionSms(_ text: String) -> CardTransaction? {
  let cardPurchase =
    /^Transaction from (?<card>[0-9]{4}) on (?<day>[0-9]{2})\/(?<month>[0-9]{2})\/(?<year>[0-9]{2}) at (?<hour>[0-9]{2}):(?<minute>[0-9]{2}):(?<second>[0-9]{2}) for (?<currency>[A-Z]{3})(?<amount>(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\.[0-9]{2}) at (?<merchant>.+?) was processed\.\s+Reference No:(?<reference>[^,\s]+),\s*Approval Code:(?<approval>[^.\s]+)\.\z/
  guard let match = text.firstMatch(of: cardPurchase) else { return nil }

  let occurredAt = bankTime(
    twoDigitYear: match.year, month: match.month, day: match.day, hour: match.hour, minute: match.minute, second: match.second
  )
  let amountMinor = hundredths(match.amount)
  let merchant = match.merchant.trimmingSmsWhitespace()
  guard let occurredAt, let amountMinor, !merchant.isEmpty else { return nil }

  return CardTransaction(
    bank: .BML,
    cardLast4: String(match.card),
    occurredAt: maldivesIsoTimestamp(occurredAt),
    currency: String(match.currency),
    amountMinor: amountMinor,
    merchant: merchant,
    referenceNo: String(match.reference),
    approvalCode: String(match.approval)
  )
}
