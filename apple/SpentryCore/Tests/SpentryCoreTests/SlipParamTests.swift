import Foundation
import Testing
@testable import SpentryCore

private let slip = TransferSlip(
  bank: .MIB, occurredAt: "2026-12-04T18:08:00+05:00", currency: "MVR", amountMinor: 100, recipient: "Hussain Ali",
  references: ["1034567851"], isSelfTransfer: false, isIncoming: false, isSuccessful: true, text: "To: Hussain Ali"
)

private func json(_ object: [String: Any]) -> String {
  String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self)
}

@Suite("slip param") struct SlipParamTests {
  @Test("round-trips what the Add sheet needs") func roundTrips() {
    #expect(
      decodeSlipParam(encodeSlipParam(slip))
        == SlipDraft(
          bank: .MIB, occurredAt: slip.occurredAt, currency: "MVR", amountMinor: 100, recipient: "Hussain Ali",
          references: ["1034567851"], isSelfTransfer: false, text: "To: Hussain Ali"
        )
    )
  }

  @Test("rejects a param that is missing fields or holds the wrong kinds of value") func rejectsBrokenParams() throws {
    let valid = try #require(JSONSerialization.jsonObject(with: Data(encodeSlipParam(slip).utf8)) as? [String: Any])
    let edits: [(String, Any?)] = [
      ("occurredAt", "yesterday"),
      ("amountMinor", 1.5),
      ("amountMinor", 0),
      // `{ ...valid, recipient: undefined }` stringifies without the key.
      ("recipient", nil),
      ("references", "1034567851"),
      ("references", [42]),
    ]
    for (key, value) in edits {
      var draft = valid
      draft[key] = value
      #expect(decodeSlipParam(json(draft)) == nil)
    }
    #expect(decodeSlipParam("not json") == nil)
    #expect(decodeSlipParam(nil) == nil)
  }

  @Test("accepts every occurredAt that Date.parse reads, and nothing it gives NaN for", arguments: [
    ("2026-12-04T18:08:00+05:00", true),
    ("2026-12-04t18:08:00z", true),
    ("2026-12-04T18:08", true),
    ("2026-12-04", true),
    ("+002026-12-04T18:08:00Z", true),
    ("2026-02-31T18:08:00Z", true),
    ("-000000-01-01T00:00:00Z", false),
    ("+275761-01-01T00:00:00Z", false),
    ("2026-12-04T18:60", false),
    ("2026-12-04T18:08:00+24:00", false),
  ])
  func acceptsWhatDateParseReads(occurredAt: String, isAccepted: Bool) throws {
    var draft = try #require(JSONSerialization.jsonObject(with: Data(encodeSlipParam(slip).utf8)) as? [String: Any])
    draft["occurredAt"] = occurredAt
    #expect((decodeSlipParam(json(draft)) != nil) == isAccepted)
  }
}
