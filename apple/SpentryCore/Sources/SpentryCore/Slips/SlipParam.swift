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
  let fields = [
    ("bank", jsonStringLiteral(slip.bank.rawValue)),
    ("occurredAt", jsonStringLiteral(slip.occurredAt)),
    ("currency", jsonStringLiteral(slip.currency)),
    ("amountMinor", String(slip.amountMinor)),
    ("recipient", slip.recipient.map(jsonStringLiteral) ?? "null"),
    ("isSelfTransfer", String(slip.isSelfTransfer)),
    ("references", "[\(slip.references.map(jsonStringLiteral).joined(separator: ","))]"),
    ("text", jsonStringLiteral(slip.text)),
  ]
  return "{\(fields.map { "\(jsonStringLiteral($0.0)):\($0.1)" }.joined(separator: ","))}"
}

public func decodeSlipParam(_ param: String?) -> SlipDraft? {
  guard
    let param,
    let draft = (try? JSONSerialization.jsonObject(with: Data(param.utf8), options: .fragmentsAllowed)) as? [String: Any],
    let bank = (draft["bank"] as? String).flatMap(Bank.init(rawValue:)),
    let occurredAt = draft["occurredAt"] as? String, isJSDateParsable(occurredAt),
    let currency = draft["currency"] as? String,
    let amount = draft["amountMinor"].flatMap(jsonNumber), amount == amount.rounded(.towardZero),
    abs(amount) <= Double(maxSafeInteger), amount > 0,
    let recipient = draft["recipient"], recipient is String || recipient is NSNull,
    let references = draft["references"] as? [Any],
    let isSelfTransfer = draft["isSelfTransfer"] as? NSNumber, CFGetTypeID(isSelfTransfer) == CFBooleanGetTypeID(),
    let text = draft["text"] as? String
  else { return nil }
  let referenceIds = references.compactMap { $0 as? String }
  guard referenceIds.count == references.count else { return nil }
  return SlipDraft(
    bank: bank, occurredAt: occurredAt, currency: currency, amountMinor: Int(amount), recipient: recipient as? String,
    references: referenceIds, isSelfTransfer: isSelfTransfer.boolValue, text: text
  )
}

/// A string as `JSON.stringify` writes it: only quotes, backslashes and control characters escaped.
func jsonStringLiteral(_ text: String) -> String {
  var literal = "\""
  for scalar in text.unicodeScalars {
    switch scalar.value {
    case 0x22: literal += "\\\""
    case 0x5C: literal += "\\\\"
    case 0x08: literal += "\\b"
    case 0x0C: literal += "\\f"
    case 0x0A: literal += "\\n"
    case 0x0D: literal += "\\r"
    case 0x09: literal += "\\t"
    case 0x00..<0x20: literal += "\\u00" + (scalar.value < 0x10 ? "0" : "") + String(scalar.value, radix: 16)
    default: literal.unicodeScalars.append(scalar)
    }
  }
  return literal + "\""
}

private let dateTimeString = JSRegex.compile(
  #"^([+-][0-9]{6}|[0-9]{4})(?:-([0-9]{2})(?:-([0-9]{2}))?)?(?:T([0-9]{2}):([0-9]{2})(?::([0-9]{2})(?:\.([0-9]+))?)?(Z|[+-]([0-9]{2}):([0-9]{2}))?)?\z"#
)

// `Date.parse` succeeds, for the ECMAScript date time string format the app writes. Engines also accept
// other, engine-specific formats; those aren't recognized here.
func isJSDateParsable(_ text: String) -> Bool {
  guard let match = dateTimeString.firstMatch(in: text), match[1] != "-000000" else { return false }
  let number = { (index: Int) in match[index].map { Int($0)! } }
  let inRange = { (index: Int, range: ClosedRange<Int>) in number(index).map(range.contains) ?? true }
  let isMidnightEnd = number(4) == 24 && number(5) == 0 && (number(6) ?? 0) == 0 && (match[7]?.allSatisfy { $0 == "0" } ?? true)
  return inRange(2, 1...12) && inRange(3, 1...31) && (inRange(4, 0...23) || isMidnightEnd) && inRange(5, 0...59)
    && inRange(6, 0...59) && inRange(9, 0...23) && inRange(10, 0...59)
}
