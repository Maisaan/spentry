import Foundation

/// Basis points as a percentage, dropping trailing zeros: 5000 → "50", 3333 → "33.33".
public func formatPercent(_ basisPoints: Int) -> String {
  jsNumberString(jsNumber(jsToFixed((Double(basisPoints) / Double(fullRatio)) * 100, fractionDigits: 2)))
}

private let percentText = JSRegex.compile(#"^[0-9]{1,3}(\.[0-9]{1,2})?\z"#)

/// A typed percentage as basis points, or nil unless it's 0–100 with at most two decimals.
public func parsePercent(_ text: String) -> Int? {
  var trimmed = text.jsTrimmed
  if trimmed.hasSuffix("%") { trimmed.removeLast() }
  guard percentText.matches(trimmed) else { return nil }
  let basisPoints = Int(jsRound(jsNumber(trimmed) * 100))
  return basisPoints <= fullRatio ? basisPoints : nil
}

public func describeRatio(members: [HouseholdMember], ratio: Ratio) -> String {
  let active = members.filter(\.isActive)
  if active.count < 2 { return "Equal" }
  return active.map { formatPercent(ratio[$0.memberId] ?? 0) }.joined(separator: " / ")
}

public func describeRatio(_ household: Household) -> String {
  describeRatio(members: household.members, ratio: household.ratio)
}
