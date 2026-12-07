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

// MARK: - Writing

func splitJSON(_ split: Split) throws -> String {
  try payloadText(split)
}

func entryPayloadJSON(_ row: EntryRow) throws -> String {
  try payloadText(
    EntryPayloadFields(
      v: payloadVersion, memberId: row.memberId, occurredAt: row.occurredAt, kind: row.kind, currency: row.currency,
      amountMinor: row.amountMinor, title: row.title, category: row.category, split: try parseSplit(row.splitJson),
      lentRepaidMinor: row.lentRepaidMinor
    )
  )
}

func memberPayloadJSON(memberId: String, displayName: String) throws -> String {
  try payloadText(MemberPayloadFields(v: payloadVersion, memberId: memberId, displayName: displayName))
}

func settingsPayloadJSON(name: String, ratio: Ratio) throws -> String {
  try payloadText(SettingsPayloadFields(v: payloadVersion, name: name, ratio: ratio))
}

private func payloadText(_ value: some Encodable) throws -> String {
  let encoder = JSONEncoder()
  encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
  return String(decoding: try encoder.encode(value), as: UTF8.self)
}

// MARK: - Reading what other phones send

func parseEntryPayload(_ payload: String) throws -> EntryPayload {
  let fields = try decodePayload(EntryPayloadFields.self, payload)
  return EntryPayload(
    memberId: fields.memberId,
    projection: EntryProjection(
      occurredAt: fields.occurredAt, kind: fields.kind, currency: fields.currency, amountMinor: fields.amountMinor, title: fields.title,
      category: fields.category, lentRepaidMinor: fields.lentRepaidMinor
    ),
    split: fields.split
  )
}

func parseMemberPayload(_ payload: String) throws -> (memberId: String, displayName: String) {
  let fields = try decodePayload(MemberPayloadFields.self, payload)
  return (fields.memberId, fields.displayName)
}

func parseSettingsPayload(_ payload: String) throws -> (name: String, ratio: Ratio) {
  let fields = try decodePayload(SettingsPayloadFields.self, payload)
  return (fields.name, fields.ratio)
}

private struct PayloadVersion: Decodable {
  var v: Double?
}

private func decodePayload<Fields: Decodable>(_ type: Fields.Type, _ payload: String) throws -> Fields {
  let data = Data(payload.utf8)
  let version: Double?
  do {
    version = try JSONDecoder().decode(PayloadVersion.self, from: data).v
  } catch {
    throw SpentryError(unreadableRecordMessage)
  }
  guard let version, version <= Double(payloadVersion) else { throw SpentryError(newerVersionMessage) }
  do {
    return try JSONDecoder().decode(type, from: data)
  } catch {
    throw SpentryError(unreadableRecordMessage)
  }
}

// Optional fields are written as null rather than left out, so phones reading every key still accept them.
private struct EntryPayloadFields: Codable {
  var v: Int
  var memberId: String
  var occurredAt: String
  var kind: HouseholdEntry.Kind
  var currency: String
  var amountMinor: Int
  var title: String
  var category: String
  var split: Split?
  var lentRepaidMinor: Int?

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(v, forKey: .v)
    try container.encode(memberId, forKey: .memberId)
    try container.encode(occurredAt, forKey: .occurredAt)
    try container.encode(kind, forKey: .kind)
    try container.encode(currency, forKey: .currency)
    try container.encode(amountMinor, forKey: .amountMinor)
    try container.encode(title, forKey: .title)
    try container.encode(category, forKey: .category)
    try container.encode(split, forKey: .split)
    try container.encode(lentRepaidMinor, forKey: .lentRepaidMinor)
  }
}

private struct MemberPayloadFields: Codable {
  var v: Int
  var memberId: String
  var displayName: String
}

private struct SettingsPayloadFields: Codable {
  var v: Int
  var name: String
  var ratio: Ratio
}
