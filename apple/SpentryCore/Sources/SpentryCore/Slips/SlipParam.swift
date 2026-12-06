import Foundation

/// What the Add sheet needs from a pasted slip, carried as one route param.
public struct SlipDraft: Equatable, Sendable {
  public var bank: Bank
  public var occurredAt: String
  public var currency: String
  public var amountMinor: Int
  public var recipient: String?
  public var references: [String]
  public var isSelfTransfer: Bool
  public var text: String

  public init(
    bank: Bank, occurredAt: String, currency: String, amountMinor: Int, recipient: String?, references: [String],
    isSelfTransfer: Bool, text: String
  ) {
    self.bank = bank
    self.occurredAt = occurredAt
    self.currency = currency
    self.amountMinor = amountMinor
    self.recipient = recipient
    self.references = references
    self.isSelfTransfer = isSelfTransfer
    self.text = text
  }
}

/// `JSON.stringify` of the draft, with the TS key order.
public func encodeSlipParam(_ slip: TransferSlip) -> String {
  jsonObject([
    ("bank", jsonStringLiteral(slip.bank.rawValue)),
    ("occurredAt", jsonStringLiteral(slip.occurredAt)),
    ("currency", jsonStringLiteral(slip.currency)),
    ("amountMinor", String(slip.amountMinor)),
    ("recipient", slip.recipient.map(jsonStringLiteral) ?? "null"),
    ("isSelfTransfer", String(slip.isSelfTransfer)),
    ("references", jsonStringArray(slip.references)),
    ("text", jsonStringLiteral(slip.text)),
  ])
}

public func decodeSlipParam(_ param: String?) -> SlipDraft? {
  guard
    let param,
    let draft = (try? JSONSerialization.jsonObject(with: Data(param.utf8), options: .fragmentsAllowed)) as? [String: Any],
    let bank = (draft["bank"] as? String).flatMap(Bank.init(rawValue:)),
    let occurredAt = draft["occurredAt"] as? String, parseInstant(occurredAt) != nil,
    let currency = draft["currency"] as? String,
    let amountMinor = draft["amountMinor"].flatMap(jsonNumber).flatMap(jsSafeInteger), amountMinor > 0,
    let recipient = draft["recipient"], recipient is String || recipient is NSNull,
    let references = draft["references"] as? [Any],
    let isSelfTransfer = draft["isSelfTransfer"] as? NSNumber, CFGetTypeID(isSelfTransfer) == CFBooleanGetTypeID(),
    let text = draft["text"] as? String
  else { return nil }
  let referenceIds = references.compactMap { $0 as? String }
  guard referenceIds.count == references.count else { return nil }
  return SlipDraft(
    bank: bank, occurredAt: occurredAt, currency: currency, amountMinor: amountMinor, recipient: recipient as? String,
    references: referenceIds, isSelfTransfer: isSelfTransfer.boolValue, text: text
  )
}
