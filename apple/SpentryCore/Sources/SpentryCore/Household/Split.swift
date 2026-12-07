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
  let byId = weights.sorted { $0.key < $1.key }
  let weightSum = byId.reduce(0.0) { $0 + Double($1.value) }
  if weightSum == 0 { return weights.mapValues { _ in 0 } }

  // The same Double arithmetic as JS numbers, so remainders and their order match the TS app exactly.
  var shares = byId.map { id, weight in
    let exact = Double(total) * Double(weight) / weightSum
    return (id: id, share: Int(exact.rounded(.down)), remainder: exact - exact.rounded(.down))
  }
  var left = total - shares.reduce(0) { $0 + $1.share }
  for index in shares.indices.sorted(by: { shares[$0].remainder > shares[$1].remainder }) {
    if left == 0 { break }
    shares[index].share += 1
    left -= 1
  }
  return Dictionary(uniqueKeysWithValues: shares.map { ($0.id, $0.share) })
}

func parseSplit(_ json: String?) throws -> Split? {
  guard let json else { return nil }
  do {
    return try JSONDecoder().decode(Split.self, from: Data(json.utf8))
  } catch {
    throw SpentryError("A shared expense has a split this version can’t read.")
  }
}
