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
}
