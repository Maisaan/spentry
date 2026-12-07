import Foundation
import SQLite3

public enum SQLiteError: Error, LocalizedError, Equatable {
  case failure(code: Int32, message: String)

  public var errorDescription: String? {
    switch self {
    case .failure(_, let message): message
    }
  }
}

public enum SQLValue: Sendable, Equatable, Hashable {
  case integer(Int64)
  case real(Double)
  case text(String)
  case blob(Data)
  case null
}

public protocol SQLParam {
  var sqlValue: SQLValue { get }
}

extension String: SQLParam { public var sqlValue: SQLValue { .text(self) } }
extension Int: SQLParam { public var sqlValue: SQLValue { .integer(Int64(self)) } }
extension Int64: SQLParam { public var sqlValue: SQLValue { .integer(self) } }
extension Double: SQLParam { public var sqlValue: SQLValue { .real(self) } }
extension Bool: SQLParam { public var sqlValue: SQLValue { .integer(self ? 1 : 0) } }
extension SQLValue: SQLParam { public var sqlValue: SQLValue { self } }

public struct RunResult: Sendable, Equatable {
  public let changes: Int
  public let lastInsertRowId: Int64
}

/// One SQLite connection. Not thread-safe: `Database` owns the app's connection; tests use one directly.
public final class SQLiteConnection {
  private var handle: OpaquePointer?
  private var transactionDepth = 0
  /// Called after every `write`, whether it committed or rolled back.
  public var onWriteFinished: (() -> Void)?

  public let path: String

  public init(path: String, readOnly: Bool = false) throws {
    self.path = path
    var handle: OpaquePointer?
    let access = readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
    let status = sqlite3_open_v2(path, &handle, access | SQLITE_OPEN_NOMUTEX, nil)
    guard status == SQLITE_OK, let handle else {
      let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Couldn't open the database."
      sqlite3_close_v2(handle)
      throw SQLiteError.failure(code: status, message: message)
    }
    self.handle = handle
    sqlite3_busy_timeout(handle, 5_000)
  }

  public static func inMemory() throws -> SQLiteConnection {
    try SQLiteConnection(path: ":memory:")
  }

  deinit { close() }

  public func close() {
    guard let handle else { return }
    sqlite3_close_v2(handle)
    self.handle = nil
  }

  /// Runs one or more statements without parameters.
  public func execute(_ sql: String) throws {
    try check(sqlite3_exec(try openHandle(), sql, nil, nil, nil))
  }

  @discardableResult
  public func run(_ sql: String, _ params: (any SQLParam)?...) throws -> RunResult {
    try run(sql, params)
  }

  @discardableResult
  public func run(_ sql: String, _ params: [(any SQLParam)?]) throws -> RunResult {
    let statement = try prepare(sql, params)
    defer { sqlite3_finalize(statement) }
    var status = sqlite3_step(statement)
    while status == SQLITE_ROW { status = sqlite3_step(statement) }
    try check(status, done: true)
    let handle = try openHandle()
    return RunResult(changes: Int(sqlite3_changes(handle)), lastInsertRowId: sqlite3_last_insert_rowid(handle))
  }

  public func rows(_ sql: String, _ params: (any SQLParam)?...) throws -> [Row] {
    try rows(sql, params)
  }

  public func rows(_ sql: String, _ params: [(any SQLParam)?]) throws -> [Row] {
    let statement = try prepare(sql, params)
    defer { sqlite3_finalize(statement) }
    let columnCount = sqlite3_column_count(statement)
    let names = (0..<columnCount).map { String(cString: sqlite3_column_name(statement, $0)) }
    var result: [Row] = []
    while true {
      let status = sqlite3_step(statement)
      if status == SQLITE_DONE { break }
      guard status == SQLITE_ROW else {
        try check(status)
        break
      }
      result.append(Row(names: names, values: try (0..<columnCount).map { try value(statement, $0) }))
    }
    return result
  }

  public func first(_ sql: String, _ params: (any SQLParam)?...) throws -> Row? {
    try rows(sql, params).first
  }

  public func first(_ sql: String, _ params: [(any SQLParam)?]) throws -> Row? {
    try rows(sql, params).first
  }

  public func rows<T: Decodable>(_ type: T.Type, _ sql: String, _ params: (any SQLParam)?...) throws -> [T] {
    try rows(sql, params).map { try $0.decode(T.self) }
  }

  public func first<T: Decodable>(_ type: T.Type, _ sql: String, _ params: (any SQLParam)?...) throws -> T? {
    try rows(sql, params).first.map { try $0.decode(T.self) }
  }

  /// `BEGIN IMMEDIATE` … `COMMIT`, rolled back if `body` throws. Writes never nest.
  @discardableResult
  public func write<T>(_ body: () throws -> T) throws -> T {
    precondition(transactionDepth == 0, "Writes must not nest.")
    transactionDepth += 1
    defer {
      transactionDepth -= 1
      onWriteFinished?()
    }
    try execute("BEGIN IMMEDIATE")
    do {
      let result = try body()
      try execute("COMMIT")
      return result
    } catch {
      try? execute("ROLLBACK")
      throw error
    }
  }

  /// A consistent copy through SQLite's backup API, including what is still in the WAL.
  public func backup(to destinationPath: String) throws {
    let destination = try SQLiteConnection(path: destinationPath)
    defer { destination.close() }
    let source = try openHandle()
    let target = try destination.openHandle()
    guard let backup = sqlite3_backup_init(target, "main", source, "main") else {
      throw SQLiteError.failure(code: sqlite3_errcode(target), message: String(cString: sqlite3_errmsg(target)))
    }
    let stepStatus = sqlite3_backup_step(backup, -1)
    let finishStatus = sqlite3_backup_finish(backup)
    guard stepStatus == SQLITE_DONE, finishStatus == SQLITE_OK else {
      throw SQLiteError.failure(code: stepStatus == SQLITE_DONE ? finishStatus : stepStatus, message: String(cString: sqlite3_errmsg(target)))
    }
  }

  private func openHandle() throws -> OpaquePointer {
    guard let handle else { throw SQLiteError.failure(code: SQLITE_MISUSE, message: "The database is closed.") }
    return handle
  }

  private func prepare(_ sql: String, _ params: [(any SQLParam)?]) throws -> OpaquePointer {
    let handle = try openHandle()
    var statement: OpaquePointer?
    try check(sqlite3_prepare_v2(handle, sql, -1, &statement, nil))
    guard let statement else { throw SQLiteError.failure(code: SQLITE_MISUSE, message: "Empty statement: \(sql)") }
    let expected = Int(sqlite3_bind_parameter_count(statement))
    guard expected == params.count else {
      sqlite3_finalize(statement)
      throw SQLiteError.failure(code: SQLITE_RANGE, message: "Expected \(expected) parameters, got \(params.count): \(sql)")
    }
    for (offset, param) in params.enumerated() {
      let index = Int32(offset + 1)
      let status: Int32
      switch param?.sqlValue ?? .null {
      case .integer(let value): status = sqlite3_bind_int64(statement, index, value)
      case .real(let value): status = sqlite3_bind_double(statement, index, value)
      case .text(let value): status = sqlite3_bind_text(statement, index, value, Int32(value.utf8.count), sqliteTransient)
      case .blob(let value):
        status = value.withUnsafeBytes { sqlite3_bind_blob(statement, index, $0.baseAddress, Int32($0.count), sqliteTransient) }
      case .null: status = sqlite3_bind_null(statement, index)
      }
      if status != SQLITE_OK {
        sqlite3_finalize(statement)
        try check(status)
      }
    }
    return statement
  }

  // A NULL text pointer means SQLite ran out of memory; a zero-length blob also comes back as a NULL pointer.
  private func value(_ statement: OpaquePointer, _ column: Int32) throws -> SQLValue {
    switch sqlite3_column_type(statement, column) {
    case SQLITE_INTEGER:
      return .integer(sqlite3_column_int64(statement, column))
    case SQLITE_FLOAT:
      return .real(sqlite3_column_double(statement, column))
    case SQLITE_NULL:
      return .null
    case SQLITE_BLOB:
      guard let bytes = sqlite3_column_blob(statement, column) else { return .blob(Data()) }
      return .blob(Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column))))
    default:
      guard let text = sqlite3_column_text(statement, column) else {
        throw SQLiteError.failure(code: sqlite3_errcode(try openHandle()), message: "Null text")
      }
      return .text(String(decoding: UnsafeBufferPointer(start: text, count: Int(sqlite3_column_bytes(statement, column))), as: UTF8.self))
    }
  }

  private func check(_ status: Int32, done: Bool = false) throws {
    if status == SQLITE_OK || (done && status == SQLITE_DONE) { return }
    let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "SQLite error \(status)"
    throw SQLiteError.failure(code: status, message: message)
  }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
