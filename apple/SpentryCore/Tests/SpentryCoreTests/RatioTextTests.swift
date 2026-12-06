import Testing
@testable import SpentryCore

@Suite("ratio text") struct RatioTextTests {
  @Test("shows basis points as short percentages") func showsShortPercentages() {
    #expect(formatPercent(5000) == "50")
    #expect(formatPercent(3333) == "33.33")
    #expect(formatPercent(10000) == "100")
  }

  @Test("reads percentages with up to two decimals, up to 100") func readsPercentages() {
    #expect(parsePercent("60") == 6000)
    #expect(parsePercent(" 33.34% ") == 3334)
    #expect(parsePercent("100.01") == nil)
    #expect(parsePercent("12.345") == nil)
    #expect(parsePercent("") == nil)
  }

  @Test("describes the split in member order") func describesInMemberOrder() {
    let members = [
      HouseholdMember(memberId: "a", displayName: "A", isHead: true, isActive: true),
      HouseholdMember(memberId: "b", displayName: "B", isHead: false, isActive: true),
    ]
    #expect(describeRatio(members: members, ratio: ["a": 6000, "b": 4000]) == "60 / 40")
    #expect(describeRatio(members: Array(members.prefix(1)), ratio: ["a": 10000]) == "Equal")
  }
}
