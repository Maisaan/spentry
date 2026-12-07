import Foundation

/// A line of text found in an image; positions are fractions of the image size, from the top left.
public struct RecognizedLine: Equatable, Sendable {
  public var text: String
  public var left: Double
  public var top: Double
  public var width: Double
  public var height: Double

  public init(text: String, left: Double, top: Double, width: Double, height: Double) {
    self.text = text
    self.left = left
    self.top = top
    self.width = width
    self.height = height
  }
}

public struct TransferSlip: Equatable, Sendable {
  public var bank: Bank
  /// Maldives local time, like the timestamps parsed from bank SMS.
  public var occurredAt: String
  public var currency: String
  public var amountMinor: Int
  public var recipient: String?
  /// Every id the slip prints. The same transfer's fresh and history slips can print different ones.
  public var references: [String]
  /// The slip names you as both sender and receiver.
  public var isSelfTransfer: Bool
  /// A history slip of money coming in rather than going out.
  public var isIncoming: Bool
  public var isSuccessful: Bool
  /// The slip's text, laid out label by label, kept with the transfer.
  public var text: String

  public init(
    bank: Bank, occurredAt: String, currency: String, amountMinor: Int, recipient: String?, references: [String],
    isSelfTransfer: Bool, isIncoming: Bool, isSuccessful: Bool, text: String
  ) {
    self.bank = bank
    self.occurredAt = occurredAt
    self.currency = currency
    self.amountMinor = amountMinor
    self.recipient = recipient
    self.references = references
    self.isSelfTransfer = isSelfTransfer
    self.isIncoming = isIncoming
    self.isSuccessful = isSuccessful
    self.text = text
  }
}

private enum FieldName {
  case status, transactionId, reference, transactionDate, postDate, processedDate, from, to, amount, description, message, bank,
    transactionType, remarks
}

private let fieldLabels: [String: FieldName] = [
  "status": .status,
  "transaction id": .transactionId,
  "transaction#": .transactionId,
  "transaction #": .transactionId,
  "reference": .reference,
  "transaction date": .transactionDate,
  "post date": .postDate,
  "processed date": .processedDate,
  "from": .from,
  "to": .to,
  "amount": .amount,
  "description": .description,
  "message": .message,
  "bank": .bank,
  "transaction type": .transactionType,
  "remarks": .remarks,
]

// Slips print labels flush left and values to their right.
private let labelColumnEnd = 0.25

private struct SlipRow {
  var text: String
  var center: Double
}

// Lines are referred to by their index in the input, as the TS code does by object identity.
private struct Field {
  var name: FieldName
  var label: String
  var center: Double
  var lineIndices: [Int] = []
  var rows: [SlipRow] = []
}

public func parseTransferSlip(_ lines: [RecognizedLine]) -> TransferSlip? {
  let (header, fields) = layOut(lines)
  // MIB slips name the recipient's bank, which can be BML.
  let recipientBankLines = Set(fields.first { $0.name == .bank }?.lineIndices ?? [])
  guard let bank = bankOf(lines.indices.filter { !recipientBankLines.contains($0) }.map { lines[$0] }) else { return nil }

  let value = { (name: FieldName) in fields.first { $0.name == name }?.rows.map(\.text) ?? [] }

  let amount = readAmount(value(.amount).joined(separator: " ")) ?? readAmount(header.joined(separator: " "))
  let occurredAt = readTime(value(.transactionDate).joined(separator: " "), value(.description).joined(separator: " "))
  guard let amount, let occurredAt else { return nil }

  let isHistorySlip = fields.contains { $0.name == .postDate }
  let status = value(.status).joined(separator: " ")
  return TransferSlip(
    bank: bank,
    occurredAt: occurredAt,
    currency: amount.currency,
    amountMinor: amount.amountMinor,
    recipient: readRecipient(value(.to), value(.description)),
    references: (value(.reference) + value(.transactionId)).map { $0.replacing(/\s+/, with: "") }.filter { !$0.isEmpty },
    isSelfTransfer: isSamePerson(nameIn(value(.from)), nameIn(value(.to))),
    isIncoming: isHistorySlip && !amount.isNegative,
    isSuccessful: status.isEmpty || status.contains(/success/.ignoresCase()),
    text: (header + fields.map { field in "\(field.label): \(field.rows.map(\.text).joined(separator: " / "))" })
      .joined(separator: "\n")
  )
}

private func bankOf(_ lines: [RecognizedLine]) -> Bank? {
  let text = lines.map(\.text).joined(separator: "\n")
  if text.contains(/bank of maldives/.ignoresCase()) { return .BML }
  if text.contains(/maldives islamic bank/.ignoresCase()) { return .MIB }
  return nil
}

private func layOut(_ lines: [RecognizedLine]) -> (header: [String], fields: [Field]) {
  var labels = Set<Int>()
  var fields: [Field] = []
  for (index, line) in lines.enumerated() {
    var label = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
    if label.hasSuffix(":") { label.removeLast() }
    guard let name = fieldLabels[label.lowercased()], !(line.left > labelColumnEnd) else { continue }
    labels.insert(index)
    fields.append(Field(name: name, label: label, center: centerOf(line)))
  }
  fields = stableSorted(fields) { $0.center - $1.center }
  if fields.isEmpty { return (toRows(lines).map(\.text), fields) }

  let rowGap = medianGap(fields.map(\.center))
  let firstLabelCenter = fields[0].center
  var headerLines: [RecognizedLine] = []

  for (index, line) in lines.enumerated() where !labels.contains(index) {
    let center = centerOf(line)
    if center < firstLabelCenter - rowGap / 2 {
      headerLines.append(line)
      continue
    }
    if let fieldIndex = fieldFor(center, fields, rowGap) { fields[fieldIndex].lineIndices.append(index) }
  }

  for index in fields.indices { fields[index].rows = toRows(fields[index].lineIndices.map { lines[$0] }) }
  return (toRows(headerLines).map(\.text), fields)
}

// A value can wrap onto lines above and below its label; the last label's value can run further down.
private func fieldFor(_ center: Double, _ fields: [Field], _ rowGap: Double) -> Int? {
  var nearest = 0
  for index in fields.indices.dropFirst() where abs(fields[index].center - center) < abs(fields[nearest].center - center) {
    nearest = index
  }
  let distance = abs(fields[nearest].center - center)
  if distance < rowGap * 0.6 { return nearest }
  let last = fields.count - 1
  let isUnderLastLabel = nearest == last && center > fields[last].center && distance < rowGap * 1.3
  return isUnderLastLabel ? last : nil
}

private func toRows(_ lines: [RecognizedLine]) -> [SlipRow] {
  let sorted = stableSorted(lines) { centerOf($0) - centerOf($1) }
  var rows: [[RecognizedLine]] = []
  for line in sorted {
    if let row = rows.last, abs(centerOf(row[0]) - centerOf(line)) < min(row[0].height, line.height) / 2 {
      rows[rows.count - 1].append(line)
    } else {
      rows.append([line])
    }
  }
  return rows.map { row in
    // The TS sorts the row in place before reading its center, so the center is the leftmost line's.
    let byLeft = stableSorted(row) { $0.left - $1.left }
    return SlipRow(text: byLeft.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }.joined(separator: " "), center: centerOf(byLeft[0]))
  }
}

/// `Array.prototype.sort` with a numeric comparator: stable, so equal elements keep their order.
private func stableSorted<T>(_ elements: [T], by compare: (T, T) -> Double) -> [T] {
  elements.enumerated().sorted { a, b in
    let order = compare(a.element, b.element)
    return order != 0 ? order < 0 : a.offset < b.offset
  }.map(\.element)
}

private func centerOf(_ line: RecognizedLine) -> Double {
  line.top + line.height / 2
}

private func medianGap(_ centers: [Double]) -> Double {
  let gaps = centers.indices.dropFirst().map { centers[$0] - centers[$0 - 1] }
  if gaps.isEmpty { return 0.06 }
  return gaps.sorted()[gaps.count / 2]
}

private struct SignedAmount {
  var currency: String
  var amountMinor: Int
  var isNegative: Bool
}

private func readAmount(_ text: String) -> SignedAmount? {
  let signedAmount =
    /(?<signBefore>[-−–])?\s*\b(?<currencyBefore>[A-Z]{3})?\s*(?<signAfter>[-−–])?\s*(?<whole>[0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\.(?<cents>[0-9]{2})(?:\s*(?<currencyAfter>[A-Z]{3})\b)?/
  guard let match = text.firstMatch(of: signedAmount.wordBoundaryKind(.simple).asciiOnlyWordCharacters()),
    let currency = match.currencyBefore ?? match.currencyAfter,
    let amountMinor = hundredths("\(match.whole).\(match.cents)"), amountMinor != 0
  else { return nil }
  return SignedAmount(currency: String(currency), amountMinor: amountMinor, isNegative: (match.signBefore ?? match.signAfter) != nil)
}

private let monthAbbreviations = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
// A slip without a time still lands on the right day; the review sheet lets you set the time.
private let unknownTime: (hour: Substring, minute: Substring, second: Substring) = ("12", "00", "00")

private func readTime(_ transactionDate: String, _ description: String) -> String? {
  // BML history slips print only the date as the transaction date; the description starts with the full time.
  if let described = description.firstMatch(of: descriptionTime) {
    let instant = bankTime(
      twoDigitYear: described.year.dropFirst(2), month: described.month, day: described.day, hour: described.hour,
      minute: described.minute, second: described.second
    )
    return instant.map(maldivesIsoTimestamp)
  }

  let numericDate =
    /(?<day>[0-9]{2})\/(?<month>[0-9]{2})\/(?<year>[0-9]{4})(?:\s+(?<hour>[0-9]{2}):(?<minute>[0-9]{2})(?::(?<second>[0-9]{2}))?)?/
  let namedMonthDate =
    /(?<day>[0-9]{1,2})\s+(?<month>[A-Za-z]{3})[a-z]*\s+(?<year>[0-9]{4})(?:\s+(?<hour>[0-9]{2}):(?<minute>[0-9]{2})(?::(?<second>[0-9]{2}))?)?/
  let date: (day: Substring, month: Substring, year: Substring, hour: Substring?, minute: Substring?, second: Substring?)
  if let numeric = transactionDate.firstMatch(of: numericDate) {
    date = (numeric.day, numeric.month, numeric.year, numeric.hour, numeric.minute, numeric.second)
  } else if let named = transactionDate.firstMatch(of: namedMonthDate),
    let monthIndex = monthAbbreviations.firstIndex(of: named.month.lowercased())
  {
    date = (named.day, Substring(String(monthIndex + 1)), named.year, named.hour, named.minute, named.second)
  } else {
    return nil
  }
  let time = date.hour.flatMap { hour in date.minute.map { (hour, $0, date.second ?? "00") } } ?? unknownTime
  let instant = bankTime(
    twoDigitYear: date.year.dropFirst(2), month: date.month, day: date.day, hour: time.0, minute: time.1, second: time.2
  )
  return instant.map(maldivesIsoTimestamp)
}

private var descriptionTime:
  Regex<(Substring, day: Substring, month: Substring, year: Substring, hour: Substring, minute: Substring, second: Substring)>
{
  /(?<day>[0-9]{2})-(?<month>[0-9]{2})-(?<year>[0-9]{4})\s+(?<hour>[0-9]{2})-(?<minute>[0-9]{2})-(?<second>[0-9]{2})/
}

private func isAccountNumber(_ text: String) -> Bool {
  text.wholeMatch(of: /[0-9\s•*.→\-]+/) != nil
}

private func nameIn(_ rows: [String]) -> String? {
  rows.first { !isAccountNumber($0) }
}

private func isSamePerson(_ from: String?, _ to: String?) -> Bool {
  let normalize = { (name: String) in name.lowercased().replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespacesAndNewlines) }
  guard let from, let to else { return false }
  return normalize(from).utf16.elementsEqual(normalize(to).utf16)
}

private func readRecipient(_ to: [String], _ description: [String]) -> String? {
  if let name = nameIn(to), !name.isEmpty { return name }

  let withoutTime = description.joined(separator: " ").replacing(descriptionTime, with: "", maxReplacements: 1)
  let described = withoutTime.replacing(/internet banking|mobile banking/.ignoresCase(), with: "")
    .split(separator: /\s+/)
    .map(String.init)
    .filter { !$0.isEmpty && !isAccountNumber($0) }
    .joined(separator: " ")
  return described.isEmpty ? nil : described
}
