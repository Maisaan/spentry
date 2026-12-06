import SpentryCore

/// `JSON.stringify(report, null, 2)` on the TS `CaptureReport`: same keys, order, numbers and indentation, so a copied
/// log reads exactly as the Expo app's did.
func prettyCaptureReportJSON(_ report: CaptureReport) -> String {
  captureReportValue(report).stringified(indent: "")
}

private indirect enum JSValue {
  case null
  case bool(Bool)
  case number(Double)
  case string(String)
  case array([JSValue])
  case object([(key: String, value: JSValue)])

  static func integer(_ value: some BinaryInteger) -> JSValue { .number(Double(value)) }

  static func optional(_ value: JSValue?) -> JSValue { value ?? .null }

  func stringified(indent: String) -> String {
    let inner = indent + "  "
    switch self {
    case .null: return "null"
    case .bool(let value): return value ? "true" : "false"
    case .number(let value): return value.isFinite ? jsNumberString(value) : "null"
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

private func captureReportValue(_ report: CaptureReport) -> JSValue {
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

private func missedPurchaseValue(_ purchase: MissedPurchase) -> JSValue {
  .object([
    ("merchant", .string(purchase.merchant)),
    ("occurredAt", .string(purchase.occurredAt)),
    ("loggedBy", .string(purchase.loggedBy.rawValue)),
    ("nearestRunOffsetSeconds", .number(purchase.nearestRunOffsetSeconds)),
  ])
}

private func reportedRunValue(_ run: ReportedRun) -> JSValue {
  .object([
    ("id", .string(run.id)),
    ("startedAt", .integer(run.startedAt)),
    ("problem", .optional(run.problem.map(JSValue.string))),
    ("deviceWasLocked", .bool(run.deviceWasLocked)),
    ("wokeApp", .bool(run.wokeApp)),
    (
      "purchase",
      .optional(run.purchase.map { purchase in
        .object([
          ("merchant", .string(purchase.merchant)),
          ("secondsAfterPurchase", .number(purchase.secondsAfterPurchase)),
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
