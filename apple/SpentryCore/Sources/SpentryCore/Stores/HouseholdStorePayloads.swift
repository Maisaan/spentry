import Foundation

let payloadVersion = 1
let settingsRecordName = "Settings"

private let unreadableRecordMessage = "A household record isn’t readable."
private let newerVersionMessage = "Someone in your household has a newer version of Spentry. Update to keep syncing."

struct EntryProjection: Equatable {
  var occurredAt: String
  var kind: HouseholdEntry.Kind
  var currency: String
  var amountMinor: Int
  var title: String
  var category: String
  var lentRepaidMinor: Int?
}

struct EntryPayload: Equatable {
  var memberId: String
  var projection: EntryProjection
  var split: Split?
}

struct EntryRow {
  var recordName: String
  var memberId: String
  var isLocal: Bool
  var occurredAt: String
  var kind: HouseholdEntry.Kind
  var currency: String
  var amountMinor: Int
  var title: String
  var category: String
  var splitJson: String?
  var lentRepaidMinor: Int?
  var isDeleted: Bool
  var localRevision: Int
  var pushedRevision: Int

  init(_ row: Row) throws {
    guard let kind = HouseholdEntry.Kind(rawValue: row.string("kind")) else { throw SpentryError(unreadableRecordMessage) }
    recordName = row.string("record_name")
    memberId = row.string("member_id")
    isLocal = row.bool("is_local")
    occurredAt = row.string("occurred_at")
    self.kind = kind
    currency = row.string("currency")
    amountMinor = row.int("amount_minor")
    title = row.string("title")
    category = row.string("category")
    splitJson = row.optionalString("split_json")
    lentRepaidMinor = row.optionalInt("lent_repaid_minor")
    isDeleted = row.bool("is_deleted")
    localRevision = row.int("local_revision")
    pushedRevision = row.int("pushed_revision")
  }

  var projection: EntryProjection {
    EntryProjection(
      occurredAt: occurredAt, kind: kind, currency: currency, amountMinor: amountMinor, title: title, category: category,
      lentRepaidMinor: lentRepaidMinor
    )
  }
}

struct HouseholdRow {
  var name: String
  var myMemberId: String
  var isHead: Bool
  var activatedAt: String?
  var settingsRevision: Int
  var settingsPushedRevision: Int

  init(_ row: Row) {
    name = row.string("name")
    myMemberId = row.string("my_member_id")
    isHead = row.bool("is_head")
    activatedAt = row.optionalString("activated_at")
    settingsRevision = row.int("settings_revision")
    settingsPushedRevision = row.int("settings_pushed_revision")
  }
}

// MARK: - Writing, byte for byte what JSON.stringify gives the TS objects

func splitJSON(_ split: Split) -> String {
  jsonObject([
    ("ratio", integerRecordJSON(split.ratio)),
    ("shares", integerRecordJSON(split.shares)),
    ("paid", "[\(split.paid.map(jsonStringLiteral).joined(separator: ","))]"),
  ])
}

func entryPayloadJSON(_ row: EntryRow) throws -> String {
  jsonObject([
    ("v", String(payloadVersion)),
    ("memberId", jsonStringLiteral(row.memberId)),
    ("occurredAt", jsonStringLiteral(row.occurredAt)),
    ("kind", jsonStringLiteral(row.kind.rawValue)),
    ("currency", jsonStringLiteral(row.currency)),
    ("amountMinor", String(row.amountMinor)),
    ("title", jsonStringLiteral(row.title)),
    ("category", jsonStringLiteral(row.category)),
    ("split", try parseSplit(row.splitJson).map(splitJSON) ?? "null"),
    ("lentRepaidMinor", row.lentRepaidMinor.map { String($0) } ?? "null"),
  ])
}

func memberPayloadJSON(memberId: String, displayName: String) -> String {
  jsonObject([
    ("v", String(payloadVersion)),
    ("memberId", jsonStringLiteral(memberId)),
    ("displayName", jsonStringLiteral(displayName)),
  ])
}

func settingsPayloadJSON(name: String, ratio: Ratio) -> String {
  jsonObject([
    ("v", String(payloadVersion)),
    ("name", jsonStringLiteral(name)),
    ("ratio", integerRecordJSON(ratio)),
  ])
}

private func jsonObject(_ fields: [(String, String)]) -> String {
  "{\(fields.map { "\(jsonStringLiteral($0.0)):\($0.1)" }.joined(separator: ","))}"
}

private func integerRecordJSON(_ record: [String: Int]) -> String {
  jsonObject(jsObjectKeyOrder(record.keys).map { ($0, String(record[$0]!)) })
}

// MARK: - Reading what other phones send

func parseEntryPayload(_ payload: String) throws -> EntryPayload {
  let value = try parsePayload(payload)
  guard
    let memberId = value["memberId"] as? String,
    let occurredAt = value["occurredAt"] as? String,
    let kind = (value["kind"] as? String).flatMap(HouseholdEntry.Kind.init(rawValue:)),
    let currency = value["currency"] as? String,
    let amountMinor = value["amountMinor"].flatMap(jsonInteger),
    let title = value["title"] as? String,
    let category = value["category"] as? String,
    let lentRepaid = value["lentRepaidMinor"], lentRepaid is NSNull || jsonInteger(lentRepaid) != nil
  else { throw SpentryError(unreadableRecordMessage) }
  var split: Split?
  if let splitValue = value["split"], !(splitValue is NSNull) {
    split = try parseSplit(String(decoding: try JSONSerialization.data(withJSONObject: splitValue, options: .fragmentsAllowed), as: UTF8.self))
  }
  return EntryPayload(
    memberId: memberId,
    projection: EntryProjection(
      occurredAt: occurredAt, kind: kind, currency: currency, amountMinor: amountMinor, title: title, category: category,
      lentRepaidMinor: jsonInteger(lentRepaid)
    ),
    split: split
  )
}

func parseMemberPayload(_ payload: String) throws -> (memberId: String, displayName: String) {
  let value = try parsePayload(payload)
  guard let memberId = value["memberId"] as? String, let displayName = value["displayName"] as? String else {
    throw SpentryError(unreadableRecordMessage)
  }
  return (memberId, displayName)
}

func parseSettingsPayload(_ payload: String) throws -> (name: String, ratio: Ratio) {
  let value = try parsePayload(payload)
  guard let name = value["name"] as? String, let ratio = value["ratio"].flatMap(integerRecord) else {
    throw SpentryError(unreadableRecordMessage)
  }
  return (name, ratio)
}

private func parsePayload(_ payload: String) throws -> [String: Any] {
  let value = try JSONSerialization.jsonObject(with: Data(payload.utf8), options: .fragmentsAllowed)
  // JS calls an array an object too; its `v` is then missing, which reads as a newer version.
  guard let record = value as? [String: Any] ?? (value is [Any] ? [:] : nil) else {
    throw SpentryError(unreadableRecordMessage)
  }
  guard let version = record["v"].flatMap(jsonNumber), version <= Double(payloadVersion) else {
    throw SpentryError(newerVersionMessage)
  }
  return record
}

/// `Number.isInteger` for a parsed JSON value, as an `Int`.
private func jsonInteger(_ value: Any) -> Int? {
  guard let number = jsonNumber(value), number == number.rounded(.towardZero) else { return nil }
  return Int(exactly: number)
}
