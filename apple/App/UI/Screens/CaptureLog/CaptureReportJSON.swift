import SpentryCore

/// `JSON.stringify(report, null, 2)` on the TS `CaptureReport`: same keys, order, numbers and indentation, so a copied
/// log reads exactly as the Expo app's did.
func prettyCaptureReportJSON(_ report: CaptureReport) -> String {
  captureReportValue(report).stringified(indent: "")
}

private indirect enum JSONValue {
  case null
  case bool(Bool)
  case number(Int64)
  case string(String)
  case array([JSONValue])
  case object([(key: String, value: JSONValue)])

  static func integer(_ value: some BinaryInteger) -> JSONValue { .number(Int64(value)) }

  static func optional(_ value: JSONValue?) -> JSONValue { value ?? .null }

  func stringified(indent: String) -> String {
    let inner = indent + "  "
    switch self {
    case .null: return "null"
    case .bool(let value): return value ? "true" : "false"
    case .number(let value): return String(value)
    case .string(let value): return quoted(value)
    case .array(let items):
      if items.isEmpty { return "[]" }
      let lines = items.map { inner + $0.stringified(indent: inner) }
      return "[\n" + lines.joined(separator: ",\n") + "\n" + indent + "]"
    case .object(let members):
      if members.isEmpty { return "{}" }
      let lines = members.map { inner + quoted($0.key) + ": " + $0.value.stringified(indent: inner) }
      return "{\n" + lines.joined(separator: ",\n") + "\n" + indent + "}"
    }
  }
}

private func captureReportValue(_ report: CaptureReport) -> JSONValue {
  .object([
    ("loggingSince", .optional(report.loggingSince.map { .integer($0) })),
    (
      "totals",
      .object([
        ("runs", .integer(report.totals.runs)),
        ("whileLocked", .integer(report.totals.whileLocked)),
        ("wokeApp", .integer(report.totals.wokeApp)),
        ("withProblem", .integer(report.totals.withProblem)),
        ("missed", .integer(report.totals.missed)),
      ])
    ),
    ("missed", .array(report.missed.map(missedPurchaseValue))),
    ("runs", .array(report.runs.map(reportedRunValue))),
  ])
}

private func missedPurchaseValue(_ purchase: MissedPurchase) -> JSONValue {
  .object([
    ("merchant", .string(purchase.merchant)),
    ("occurredAt", .string(purchase.occurredAt)),
    ("loggedBy", .string(purchase.loggedBy.rawValue)),
    ("nearestRunOffsetSeconds", .integer(purchase.nearestRunOffsetSeconds)),
  ])
}

private func reportedRunValue(_ run: ReportedRun) -> JSONValue {
  .object([
    ("id", .string(run.id)),
    ("startedAt", .integer(run.startedAt)),
    ("problem", .optional(run.problem.map(JSONValue.string))),
    ("deviceWasLocked", .bool(run.deviceWasLocked)),
    ("wokeApp", .bool(run.wokeApp)),
    (
      "purchase",
      .optional(run.purchase.map { purchase in
        .object([
          ("merchant", .string(purchase.merchant)),
          ("secondsAfterPurchase", .integer(purchase.secondsAfterPurchase)),
        ])
      })
    ),
  ])
}

/// JSON.stringify's string escaping: only quotes, backslashes and control characters; everything else stays literal.
private func quoted(_ text: String) -> String {
  var result = "\""
  for scalar in text.unicodeScalars {
    switch scalar {
    case "\"": result += "\\\""
    case "\\": result += "\\\\"
    case "\u{08}": result += "\\b"
    case "\u{0C}": result += "\\f"
    case "\n": result += "\\n"
    case "\r": result += "\\r"
    case "\t": result += "\\t"
    case _ where scalar.value < 0x20:
      result += "\\u" + String(repeating: "0", count: 4 - String(scalar.value, radix: 16).count)
        + String(scalar.value, radix: 16)
    default: result.unicodeScalars.append(scalar)
    }
  }
  return result + "\""
}
