import Testing
@testable import SpentryCore

@Suite("household split") struct SplitTests {
  @Test("splits by ratio and hands leftover laari to the largest remainders, then the lower id") func splitsByRatio() {
    #expect(splitAmount(10001, ["a": 5000, "b": 5000]) == ["a": 5001, "b": 5000])
    #expect(splitAmount(10000, ["a": 3333, "b": 3333, "c": 3334]) == ["a": 3333, "b": 3333, "c": 3334])
    #expect(splitAmount(100, ["b": 6000, "a": 4000]) == ["a": 40, "b": 60])
    #expect(splitAmount(1, ["a": 5000, "b": 5000]) == ["a": 1, "b": 0])
  }

  @Test("always adds up to the amount, including zero") func addsUp() {
    for amount in [0, 1, 7, 99, 12345, 999999] {
      let shares = splitAmount(amount, ["a": 3333, "b": 3333, "c": 3334])
      #expect(shares.values.reduce(0, +) == amount)
    }
  }

  @Test("gives an equal ratio that sums to the whole") func equalRatioSums() {
    #expect(equalRatio(["b", "a", "c"]) == ["a": 3334, "b": 3333, "c": 3333])
    #expect(equalRatio(["a", "b"]) == ["a": 5000, "b": 5000])
  }

  @Test("uses the saved ratio only while it covers exactly the current members") func usesSavedRatio() {
    #expect(isCompleteRatio(["a": 6000, "b": 4000], memberIds: ["a", "b"]) == true)
    #expect(effectiveRatio(["a": 6000, "b": 4000], activeMemberIds: ["a", "b"]) == ["a": 6000, "b": 4000])
    #expect(effectiveRatio(["a": 6000, "b": 4000], activeMemberIds: ["a", "b", "c"]) == equalRatio(["a", "b", "c"]))
    #expect(effectiveRatio(["a": 6000, "b": 3000], activeMemberIds: ["a", "b"]) == ["a": 5000, "b": 5000])
  }

  @Test("reads a stored split and refuses one it doesn’t understand") func readsStoredSplit() throws {
    let split = Split(ratio: ["a": 5000, "b": 5000], shares: ["a": 50, "b": 50], paid: ["b"])
    #expect(try parseSplit(#"{"ratio":{"a":5000,"b":5000},"shares":{"a":50,"b":50},"paid":["b"]}"#) == split)
    #expect(try parseSplit(nil) == nil)
    #expect(throws: (any Error).self) { try parseSplit(#"{"ratio":{"a":"half"},"shares":{},"paid":[]}"#) }
  }

  @Test("writes a split it reads back the same") func writesSplit() throws {
    let split = Split(ratio: ["a": 5000, "b": 5000], shares: ["a": 50, "b": 50], paid: ["b"])
    #expect(try splitJSON(split) == #"{"paid":["b"],"ratio":{"a":5000,"b":5000},"shares":{"a":50,"b":50}}"#)
    #expect(try parseSplit(try splitJSON(split)) == split)
  }
}
