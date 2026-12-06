import Foundation

public struct SplitEntry: Equatable, Sendable {
  public var memberId: String
  public var currency: String
  public var split: Split?

  public init(memberId: String, currency: String, split: Split?) {
    self.memberId = memberId
    self.currency = currency
    self.split = split
  }
}

/// What one other member and you owe each other in one currency, from shared expenses not yet marked paid.
public struct MemberBalance: Equatable, Sendable {
  public var memberId: String
  public var currency: String
  public var owedToMeMinor: Int
  public var iOweMinor: Int

  public init(memberId: String, currency: String, owedToMeMinor: Int, iOweMinor: Int) {
    self.memberId = memberId
    self.currency = currency
    self.owedToMeMinor = owedToMeMinor
    self.iOweMinor = iOweMinor
  }
}

public func outstandingBalances(_ entries: [SplitEntry], me: String) -> [MemberBalance] {
  var balances: [MemberBalance] = []
  var indexByKey: [String: Int] = [:]
  func balanceIndex(_ memberId: String, _ currency: String) -> Int {
    let key = "\(memberId)\u{0}\(currency)"
    if let index = indexByKey[key] { return index }
    balances.append(MemberBalance(memberId: memberId, currency: currency, owedToMeMinor: 0, iOweMinor: 0))
    indexByKey[key] = balances.count - 1
    return balances.count - 1
  }

  for entry in entries {
    guard let split = entry.split else { continue }
    let payer = entry.memberId
    for memberId in jsObjectKeyOrder(split.shares.keys) {
      let share = split.shares[memberId]!
      if memberId == payer || share == 0 || split.paid.contains(memberId) { continue }
      if payer == me {
        balances[balanceIndex(memberId, entry.currency)].owedToMeMinor += share
      } else if memberId == me {
        balances[balanceIndex(payer, entry.currency)].iOweMinor += share
      }
    }
  }
  return balances.filter { $0.owedToMeMinor != 0 || $0.iOweMinor != 0 }
}

/// How your month total moves once shared expenses count only your share of them.
public struct ShareAdjustment: Equatable, Sendable {
  public var currency: String
  public var theirShareOfMineMinor: Int
  public var myShareOfTheirsMinor: Int

  public init(currency: String, theirShareOfMineMinor: Int, myShareOfTheirsMinor: Int) {
    self.currency = currency
    self.theirShareOfMineMinor = theirShareOfMineMinor
    self.myShareOfTheirsMinor = myShareOfTheirsMinor
  }
}

public func shareAdjustments(_ entries: [SplitEntry], me: String) -> [ShareAdjustment] {
  var adjustments: [ShareAdjustment] = []
  var indexByCurrency: [String: Int] = [:]
  for entry in entries {
    guard let split = entry.split else { continue }
    let index = indexByCurrency[entry.currency] ?? {
      adjustments.append(ShareAdjustment(currency: entry.currency, theirShareOfMineMinor: 0, myShareOfTheirsMinor: 0))
      indexByCurrency[entry.currency] = adjustments.count - 1
      return adjustments.count - 1
    }()
    for (memberId, share) in split.shares {
      if entry.memberId == me && memberId != me { adjustments[index].theirShareOfMineMinor += share }
      if entry.memberId != me && memberId == me { adjustments[index].myShareOfTheirsMinor += share }
    }
  }
  return adjustments.filter { $0.theirShareOfMineMinor != 0 || $0.myShareOfTheirsMinor != 0 }
}
