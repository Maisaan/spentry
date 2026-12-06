import Foundation

private let bmlCardPurchasePattern = JSRegex.compile(
  #"^Transaction from (?<card>[0-9]{4}) on (?<day>[0-9]{2})/(?<month>[0-9]{2})/(?<year>[0-9]{2}) at (?<time>[0-9]{2}:[0-9]{2}:[0-9]{2}) for (?<currency>[A-Z]{3})(?<amount>"#
    + amountPattern
    + #") at (?<merchant>"# + JSRegex.anyButLineTerminator + #"+?) was processed\."# + JSRegex.space
    + #"+Reference No:(?<ref>[^,"# + JSRegex.spaceCharacters + #"]+),"# + JSRegex.space
    + #"*Approval Code:(?<approval>[^."# + JSRegex.spaceCharacters + #"]+)\.\z"#
)

public func parseBmlCardTransactionSms(_ text: String) -> CardTransaction? {
  guard let groups = bmlCardPurchasePattern.firstMatch(in: text) else { return nil }

  let occurredAt = toMaldivesIsoTime(twoDigitYear: groups["year"]!, month: groups["month"]!, day: groups["day"]!, time: groups["time"]!)
  let amountMinor = toMinorUnits(groups["amount"]!)
  let merchant = groups["merchant"]!.jsTrimmed
  guard let occurredAt, let amountMinor, !merchant.isEmpty else { return nil }

  return CardTransaction(
    bank: .BML,
    cardLast4: groups["card"]!,
    occurredAt: occurredAt,
    currency: groups["currency"]!,
    amountMinor: amountMinor,
    merchant: merchant,
    referenceNo: groups["ref"],
    approvalCode: groups["approval"]!
  )
}
