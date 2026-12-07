import Testing
@testable import SpentryCore

private let household = Household(
  name: "Home",
  myMemberId: "me",
  isHead: true,
  activatedAt: nil,
  members: [
    HouseholdMember(memberId: "me", displayName: "Aisha", isHead: true, isActive: true),
    HouseholdMember(memberId: "unnamed", displayName: "", isHead: false, isActive: true),
    HouseholdMember(memberId: "ali", displayName: "Ali", isHead: false, isActive: false),
  ],
  savedRatio: [:],
  ratio: [:]
)

@Suite("household member names") struct HouseholdMemberNamesTests {
  @Test("names a member by what they set, or Member when they set nothing or aren't listed")
  func memberName() {
    #expect(household.memberName("ali") == "Ali")
    #expect(household.memberName("me") == "Aisha")
    #expect(household.memberName("unnamed") == "Member")
    #expect(household.memberName("gone") == "Member")
  }

  @Test("labels this phone's member You and everyone else by name")
  func memberLabel() {
    #expect(household.memberLabel("me") == "You")
    #expect(household.memberLabel("ali") == "Ali")
    #expect(household.memberLabel("unnamed") == "Member")
  }

  @Test("reads this phone's own display name, empty when it isn't listed")
  func myDisplayName() {
    #expect(household.myDisplayName == "Aisha")
    var notListed = household
    notListed.myMemberId = "gone"
    #expect(notListed.myDisplayName == "")
  }
}
