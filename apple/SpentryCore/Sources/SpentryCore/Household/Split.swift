import Foundation

public let fullRatio = 10_000

/// Basis points per member id, summing to `fullRatio`.
public typealias Ratio = [String: Int]
/// Minor units per member id.
public typealias Shares = [String: Int]

public struct Split: Equatable, Sendable, Codable {
  public var ratio: Ratio
  public var shares: Shares
  public var paid: [String]

  public init(ratio: Ratio, shares: Shares, paid: [String]) {
    self.ratio = ratio
    self.shares = shares
    self.paid = paid
  }
}

func isCompleteRatio(_ ratio: Ratio, memberIds: [String]) -> Bool {
  ratio.count == memberIds.count
    && memberIds.allSatisfy { id in ratio[id].map { $0 >= 0 } ?? false }
    && ratio.values.reduce(0.0) { $0 + Double($1) } == Double(fullRatio)
}

func equalRatio(_ memberIds: [String]) -> Ratio {
  distribute(fullRatio, Dictionary(memberIds.map { ($0, 1) }, uniquingKeysWith: { _, last in last }))
}

/// The head's ratio while it covers exactly today's members, otherwise an equal split.
func effectiveRatio(_ savedRatio: Ratio, activeMemberIds: [String]) -> Ratio {
  isCompleteRatio(savedRatio, memberIds: activeMemberIds) ? savedRatio : equalRatio(activeMemberIds)
}

func splitAmount(_ amountMinor: Int, _ ratio: Ratio) -> Shares {
  distribute(amountMinor, ratio)
}

/// Largest remainder, ties to the lower member id, so every device arrives at the same shares.
private func distribute(_ total: Int, _ weights: [String: Int]) -> [String: Int] {
  let ids = weights.keys.sorted(by: jsStringPrecedes)
  let weightSum = ids.reduce(0.0) { $0 + Double(weights[$1]!) }
  if weightSum == 0 { return Dictionary(uniqueKeysWithValues: ids.map { ($0, 0) }) }

  // The same Double arithmetic as JS numbers, so remainders and their order match the TS app exactly.
  let exact = ids.map { id in (id: id, value: Double(total) * Double(weights[id]!) / weightSum) }
  var result = Dictionary(uniqueKeysWithValues: exact.map { ($0.id, Int($0.value.rounded(.down))) })
  var left = total - ids.reduce(0) { $0 + result[$1]! }
  let byRemainder = exact.enumerated().sorted { a, b in
    let remainderA = a.element.value - a.element.value.rounded(.down)
    let remainderB = b.element.value - b.element.value.rounded(.down)
    return remainderA != remainderB ? remainderA > remainderB : a.offset < b.offset
  }
  for (_, entry) in byRemainder {
    if left == 0 { break }
    result[entry.id]! += 1
    left -= 1
  }
  return result
}

func parseSplit(_ json: String?) throws -> Split? {
  guard let json else { return nil }
  return try splitFromJSONValue(try JSONSerialization.jsonObject(with: Data(json.utf8), options: .fragmentsAllowed))
}

func splitFromJSONValue(_ value: Any) throws -> Split {
  guard let split = splitFrom(value) else { throw SpentryError("A shared expense has a split this version can’t read.") }
  return split
}

private func splitFrom(_ value: Any) -> Split? {
  guard
    let object = value as? [String: Any],
    let ratio = object["ratio"].flatMap(integerRecord),
    let shares = object["shares"].flatMap(integerRecord),
    let paid = object["paid"] as? [Any]
  else { return nil }
  let paidIds = paid.compactMap { $0 as? String }
  return paidIds.count == paid.count ? Split(ratio: ratio, shares: shares, paid: paidIds) : nil
}

// JS treats an array as an object keyed by index, so `isNumberRecord` accepts one too.
func integerRecord(_ value: Any) -> [String: Int]? {
  let entries: [(String, Any)]
  if let object = value as? [String: Any] {
    entries = Array(object)
  } else if let array = value as? [Any] {
    entries = array.enumerated().map { (String($0.offset), $0.element) }
  } else {
    return nil
  }
  var record: [String: Int] = [:]
  for (key, element) in entries {
    guard let integer = jsonInteger(element) else { return nil }
    record[key] = integer
  }
  return record
}
