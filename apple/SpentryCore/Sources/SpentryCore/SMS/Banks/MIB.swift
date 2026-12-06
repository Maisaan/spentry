import Foundation

private let mibPosPurchasePattern = JSRegex.compile(
  #"^Your POS PURCHASE from \*+(?<card>[0-9]{4}) for (?<amount>"# + amountPattern
    + #") (?<currency>[A-Z]{3}) at (?<merchant>"# + JSRegex.anyButLineTerminator + #"+?)(?:,"# + JSRegex.space
    + #"*(?<country>[A-Z]{2}))?"# + JSRegex.space
    + #"+on (?<day>[0-9]{2})\.(?<month>[0-9]{2})\.(?<year>[0-9]{2}) (?<time>[0-9]{2}:[0-9]{2}) was processed successfully\."#
    + JSRegex.space + #"+Approval Code:"# + JSRegex.space + #"*(?<approval>[^."# + JSRegex.spaceCharacters + #"]+)\.?\z"#
)

// Covers "Fund Transfer" within MIB and "Favara Transfer" to other banks.
private let mibTransferPattern = JSRegex.compile(
  #"^(?:[A-Za-z0-9_]+ )?Transfer from your account [0-9*]+ for (?<currency>[A-Z]{3}) (?<amount>"# + amountPattern
    + #") was processed on (?<day>[0-9]{2})/(?<month>[0-9]{2})/20(?<year>[0-9]{2}) (?<time>[0-9]{2}:[0-9]{2}:[0-9]{2})\."#
    + JSRegex.space + #"+Ref\. no\."# + JSRegex.space + #"*(?<reference>"# + JSRegex.nonSpace + #"+?)\.?\z"#
)

public func parseMibTransferSms(_ text: String) -> SmsTransfer? {
  guard let groups = mibTransferPattern.firstMatch(in: text) else { return nil }

  let occurredAt = toMaldivesIsoTime(twoDigitYear: groups["year"]!, month: groups["month"]!, day: groups["day"]!, time: groups["time"]!)
  let amountMinor = toMinorUnits(groups["amount"]!)
  guard let occurredAt, let amountMinor else { return nil }
  return SmsTransfer(bank: .MIB, occurredAt: occurredAt, currency: groups["currency"]!, amountMinor: amountMinor, referenceNo: groups["reference"])
}

public func parseMibCardTransactionSms(_ text: String) -> CardTransaction? {
  guard let groups = mibPosPurchasePattern.firstMatch(in: text) else { return nil }

  let occurredAt = toMaldivesIsoTime(twoDigitYear: groups["year"]!, month: groups["month"]!, day: groups["day"]!, time: "\(groups["time"]!):00")
  let amountMinor = toMinorUnits(groups["amount"]!)
  let merchant = groups["merchant"]!.jsTrimmed
  guard let occurredAt, let amountMinor, !merchant.isEmpty else { return nil }

  return CardTransaction(
    bank: .MIB,
    cardLast4: groups["card"]!,
    occurredAt: occurredAt,
    currency: groups["currency"]!,
    amountMinor: amountMinor,
    merchant: merchant,
    merchantCountry: groups["country"],
    approvalCode: groups["approval"]!
  )
}
