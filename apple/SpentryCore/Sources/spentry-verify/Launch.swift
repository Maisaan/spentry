import Foundation
import SpentryCore

struct LaunchReport {
  let json: JSONValue
  let passed: Bool
}

/// Runs the app's real bootstrap on a copy and reports every row it added, removed or changed.
func launch(_ input: String, work: WorkFolder) throws -> LaunchReport {
  let appFolder = try work.folder("app/Documents/SQLite")
  let copy = try safeCopy(input, to: appFolder, work: work)
  let before = try fingerprint(copy.path)

  let db = try openAppDatabase(in: appFolder)
  db.close()

  let after = try fingerprint(copy.path)
  let snapshotPath = appFolder.appendingPathComponent(preNativeSnapshotName).path
  let snapshot = FileManager.default.fileExists(atPath: snapshotPath) ? try fingerprint(snapshotPath) : nil
  let tableDiffs = diffTables(before.tables, after.tables)
  let files = try FileManager.default.contentsOfDirectory(atPath: appFolder.path).sorted()

  let schemaUnchanged = before.schemaSha256 == after.schemaSha256
  let versionUnchanged = before.userVersion == after.userVersion
  let snapshotMatchesInput = snapshot?.contentSha256 == before.contentSha256
  let migrationSnapshots = files.filter { $0.hasPrefix("spentry-v") }
  let passed = tableDiffs.isEmpty && schemaUnchanged && versionUnchanged && snapshotMatchesInput && after.isHealthy
    && migrationSnapshots.isEmpty

  return LaunchReport(
    json: .object([
      "passed": .bool(passed),
      "before": .object([
        "userVersion": .int(before.userVersion), "contentSha256": .string(before.contentSha256),
        "rows": .object(Dictionary(uniqueKeysWithValues: before.tables.map { ($0.name, JSONValue.int($0.rows.count)) })),
      ]),
      "after": .object([
        "userVersion": .int(after.userVersion), "contentSha256": .string(after.contentSha256),
        "integrityCheck": .array(after.integrityCheck.map(JSONValue.string)),
        "foreignKeyViolations": .array(after.foreignKeyViolations),
        "rows": .object(Dictionary(uniqueKeysWithValues: after.tables.map { ($0.name, JSONValue.int($0.rows.count)) })),
      ]),
      "schemaUnchanged": .bool(schemaUnchanged),
      "userVersionUnchanged": .bool(versionUnchanged),
      "preNativeSnapshot": .object([
        "created": .bool(snapshot != nil),
        "matchesInput": .bool(snapshotMatchesInput),
        "contentSha256": .optional(snapshot?.contentSha256),
      ]),
      "migrationSnapshots": .array(migrationSnapshots.map(JSONValue.string)),
      "filesAfterLaunch": .array(files.map(JSONValue.string)),
      "tableDifferences": .array(tableDiffs),
    ]),
    passed: passed
  )
}

func diffTables(_ before: [TableContent], _ after: [TableContent]) -> [JSONValue] {
  let afterByName = Dictionary(uniqueKeysWithValues: after.map { ($0.name, $0) })
  let beforeNames = Set(before.map(\.name))
  var diffs: [JSONValue] = []
  for table in before {
    guard let other = afterByName[table.name] else {
      diffs.append(.object(["table": .string(table.name), "problem": .string("table removed")]))
      continue
    }
    if let diff = diffRows(table, other) { diffs.append(diff) }
  }
  for table in after where !beforeNames.contains(table.name) {
    diffs.append(.object(["table": .string(table.name), "problem": .string("table added"), "rows": .int(table.rows.count)]))
  }
  return diffs
}

private func diffRows(_ before: TableContent, _ after: TableContent) -> JSONValue? {
  func rowJSON(_ table: TableContent, _ row: TableContent.StoredRow) -> JSONValue {
    var fields = Dictionary(uniqueKeysWithValues: zip(table.columns, row.values.map(\.display)))
    fields["(key)"] = .string(row.key)
    return .object(fields)
  }
  let afterByKey = Dictionary(after.rows.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
  let beforeKeys = Set(before.rows.map(\.key))
  var removed: [JSONValue] = []
  var changed: [JSONValue] = []
  for row in before.rows {
    guard let other = afterByKey[row.key] else {
      removed.append(rowJSON(before, row))
      continue
    }
    if before.columns != after.columns || row.values != other.values {
      changed.append(.object(["before": rowJSON(before, row), "after": rowJSON(after, other)]))
    }
  }
  let added = after.rows.filter { !beforeKeys.contains($0.key) }.map { rowJSON(after, $0) }
  if added.isEmpty && removed.isEmpty && changed.isEmpty && before.columns == after.columns { return nil }
  return .object([
    "table": .string(before.name),
    "columnsChanged": .bool(before.columns != after.columns),
    "added": .array(added),
    "removed": .array(removed),
    "changed": .array(changed),
  ])
}
