import CryptoKit
import Foundation
import SpentryCore

/// A value as stored, tagged by its SQLite storage class so NULL, '', 0 and 0.0 all differ; text keeps its raw bytes.
enum StoredValue: Equatable {
  case null
  case integer(Int64)
  case real(Double)
  case text([UInt8])
  case blob([UInt8])

  static func == (a: StoredValue, b: StoredValue) -> Bool { a.encoded == b.encoded }

  var encoded: Data {
    var data = Data()
    func appendBytes(_ tag: UInt8, _ bytes: [UInt8]) {
      data.append(tag)
      withUnsafeBytes(of: UInt64(bytes.count).bigEndian) { data.append(contentsOf: $0) }
      data.append(contentsOf: bytes)
    }
    switch self {
    case .null: data.append(0)
    case .integer(let number):
      data.append(1)
      withUnsafeBytes(of: number.bigEndian) { data.append(contentsOf: $0) }
    case .real(let number):
      data.append(2)
      withUnsafeBytes(of: number.bitPattern.bigEndian) { data.append(contentsOf: $0) }
    case .text(let bytes): appendBytes(3, bytes)
    case .blob(let bytes): appendBytes(4, bytes)
    }
    return data
  }

  var display: JSONValue {
    switch self {
    case .null: .null
    case .integer(let number): .int(Int(number))
    case .real(let number): .string("real:\(number)")
    case .text(let bytes): .string(String(decoding: bytes, as: UTF8.self))
    case .blob(let bytes): .string("blob:" + bytes.map { String(format: "%02X", $0) }.joined())
    }
  }
}

/// One table's rows in key order.
struct TableContent {
  struct StoredRow {
    let key: String
    let values: [StoredValue]
  }

  let name: String
  let columns: [String]
  let keyDescription: String
  let rows: [StoredRow]

  var sha256: String {
    var hasher = SHA256()
    for row in rows {
      for value in row.values { hasher.update(data: value.encoded) }
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }
}

struct Fingerprint {
  let integrityCheck: [String]
  let foreignKeyViolations: [JSONValue]
  let userVersion: Int
  let journalMode: String
  let pageSize: Int
  let schema: [JSONValue]
  let tables: [TableContent]

  var schemaSha256: String {
    let text = schema.map { $0.printed() }.joined()
    return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
  }

  /// What must not change between the input and a copy of it: schema, version and every row.
  var contentSha256: String {
    var text = "user_version=\(userVersion)\nschema=\(schemaSha256)\n"
    for table in tables { text += "\(table.name)=\(table.sha256)\n" }
    return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
  }

  var isHealthy: Bool { integrityCheck == ["ok"] && foreignKeyViolations.isEmpty }

  var json: JSONValue {
    .object([
      "integrityCheck": .array(integrityCheck.map(JSONValue.string)),
      "foreignKeyViolations": .array(foreignKeyViolations),
      "userVersion": .int(userVersion),
      "journalModeOfCopy": .string(journalMode),
      "pageSize": .int(pageSize),
      "schemaSha256": .string(schemaSha256),
      "contentSha256": .string(contentSha256),
      "tables": .object(Dictionary(uniqueKeysWithValues: tables.map { table in
        (table.name, JSONValue.object([
          "rows": .int(table.rows.count),
          "sha256": .string(table.sha256),
          "orderedBy": .string(table.keyDescription),
        ]))
      })),
    ])
  }
}

func fingerprint(_ path: String) throws -> Fingerprint {
  let db = try SQLiteConnection(path: path)
  defer { db.close() }
  let integrity = try db.rows("PRAGMA integrity_check").map { $0.values.first.map(describe) ?? "" }
  let violations = try db.rows("PRAGMA foreign_key_check").map { row in
    JSONValue.object(Dictionary(uniqueKeysWithValues: zip(row.names, row.values.map(displayValue))))
  }
  let schemaRows = try db.rows("SELECT type, name, tbl_name, sql FROM sqlite_master ORDER BY type, name")
  let schema = schemaRows.map { row in
    JSONValue.object(Dictionary(uniqueKeysWithValues: zip(row.names, row.values.map(displayValue))))
  }
  let tableNames = try db.rows("SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name").map { $0.string("name") }
  return Fingerprint(
    integrityCheck: integrity,
    foreignKeyViolations: violations,
    userVersion: try db.first("PRAGMA user_version")?.int("user_version") ?? 0,
    journalMode: try db.first("PRAGMA journal_mode")?.string("journal_mode") ?? "",
    pageSize: try db.first("PRAGMA page_size")?.int("page_size") ?? 0,
    schema: schema,
    tables: try tableNames.map { try tableContent(db, $0) }
  )
}

private func tableContent(_ db: SQLiteConnection, _ table: String) throws -> TableContent {
  let quotedTable = quoteIdentifier(table)
  let info = try db.rows("PRAGMA table_info(\(quotedTable))")
  let columns = info.map { $0.string("name") }
  let primaryKey = info.filter { $0.int("pk") > 0 }.sorted { $0.int("pk") < $1.int("pk") }.map { $0.string("name") }
  let hasRowid = (try? db.rows("SELECT rowid FROM \(quotedTable) LIMIT 0")) != nil
  let keyColumns = hasRowid ? ["rowid"] : (primaryKey.isEmpty ? columns : primaryKey)
  let keyExpressions = hasRowid ? ["rowid"] : keyColumns.map(quoteIdentifier)

  // Text and blobs are read back through hex() so embedded NULs and invalid UTF-8 can't hide a difference.
  var selected = keyExpressions.enumerated().map { "\($0.element) AS k\($0.offset)" }
  for (index, column) in columns.enumerated() {
    let quoted = quoteIdentifier(column)
    selected.append("typeof(\(quoted)) AS t\(index)")
    selected.append("CASE WHEN typeof(\(quoted)) IN ('text', 'blob') THEN hex(\(quoted)) ELSE \(quoted) END AS v\(index)")
  }
  let rows = try db.rows(
    "SELECT \(selected.joined(separator: ", ")) FROM \(quotedTable) ORDER BY \(keyExpressions.joined(separator: ", "))"
  )
  return TableContent(
    name: table,
    columns: columns,
    keyDescription: keyColumns.joined(separator: ", "),
    rows: rows.map { row in
      let key = keyColumns.indices.map { describe(row["k\($0)"]) }.joined(separator: "|")
      let values = columns.indices.map { index -> StoredValue in
        switch (row.string("t\(index)"), row["v\(index)"]) {
        case ("text", .text(let hex)): .text(bytes(fromHex: hex))
        case ("blob", .text(let hex)): .blob(bytes(fromHex: hex))
        case (_, .integer(let number)): .integer(number)
        case (_, .real(let number)): .real(number)
        default: .null
        }
      }
      return TableContent.StoredRow(key: key, values: values)
    }
  )
}

private func bytes(fromHex hex: String) -> [UInt8] {
  var result: [UInt8] = []
  result.reserveCapacity(hex.utf8.count / 2)
  var high: UInt8?
  for character in hex.utf8 {
    let nibble: UInt8 = character <= 57 ? character - 48 : character - 55
    if let current = high {
      result.append(current << 4 | nibble)
      high = nil
    } else {
      high = nibble
    }
  }
  return result
}

func quoteIdentifier(_ name: String) -> String {
  "\"" + name.replacingOccurrences(of: "\"", with: "\"\"") + "\""
}

func describe(_ value: SQLValue) -> String {
  switch value {
  case .null: "NULL"
  case .integer(let number): String(number)
  case .real(let number): "real:\(number)"
  case .text(let text): text
  case .blob(let data): "blob:\(blobHex(data))"
  }
}

/// How a stored value shows in reports: integers as numbers, text as strings, reals tagged so they stand out.
func displayValue(_ value: SQLValue) -> JSONValue {
  switch value {
  case .null: .null
  case .integer(let number): .int(Int(number))
  case .real(let number): .string("real:\(number)")
  case .text(let text): .string(text)
  case .blob(let data): .string("blob:\(blobHex(data))")
  }
}

private func blobHex(_ data: Data) -> String {
  data.map { String(format: "%02x", $0) }.joined()
}
