import Foundation

/// One result row. Typed accessors trap on a type the schema rules out; `decode` throws instead.
public struct Row: Sendable, Equatable {
  public let names: [String]
  public let values: [SQLValue]

  public subscript(_ column: String) -> SQLValue {
    guard let index = names.firstIndex(of: column) else { preconditionFailure("No column \(column) in \(names)") }
    return values[index]
  }

  public func int(_ column: String) -> Int {
    guard let value = optionalInt(column) else { preconditionFailure("\(column) is NULL") }
    return value
  }

  public func optionalInt(_ column: String) -> Int? {
    switch self[column] {
    case .integer(let value): Int(value)
    case .real(let value): Int(value)
    case .null: nil
    case .text(let value): preconditionFailure("\(column) is text: \(value)")
    case .blob: preconditionFailure("\(column) is a blob")
    }
  }

  public func double(_ column: String) -> Double {
    guard let value = optionalDouble(column) else { preconditionFailure("\(column) is NULL") }
    return value
  }

  public func optionalDouble(_ column: String) -> Double? {
    switch self[column] {
    case .integer(let value): Double(value)
    case .real(let value): value
    case .null: nil
    case .text(let value): preconditionFailure("\(column) is text: \(value)")
    case .blob: preconditionFailure("\(column) is a blob")
    }
  }

  public func string(_ column: String) -> String {
    guard let value = optionalString(column) else { preconditionFailure("\(column) is NULL") }
    return value
  }

  public func optionalString(_ column: String) -> String? {
    switch self[column] {
    case .text(let value): value
    case .null: nil
    case .integer(let value): String(value)
    case .real(let value): String(value)
    case .blob: preconditionFailure("\(column) is a blob")
    }
  }

  public func bool(_ column: String) -> Bool { int(column) != 0 }

  /// Decodes by column name, like `getAllAsync<T>` in the TS stores. Keys must match the selected column names.
  public func decode<T: Decodable>(_ type: T.Type) throws -> T {
    try T(from: RowDecoder(row: self))
  }
}

private struct RowDecoder: Decoder {
  let row: Row
  var codingPath: [any CodingKey] = []
  var userInfo: [CodingUserInfoKey: Any] = [:]

  func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
    KeyedDecodingContainer(RowContainer<Key>(row: row))
  }

  func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
    throw DecodingError.typeMismatch(Row.self, .init(codingPath: codingPath, debugDescription: "Rows decode as keyed values only."))
  }

  func singleValueContainer() throws -> any SingleValueDecodingContainer {
    throw DecodingError.typeMismatch(Row.self, .init(codingPath: codingPath, debugDescription: "Rows decode as keyed values only."))
  }
}

private struct RowContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
  let row: Row
  var codingPath: [any CodingKey] = []
  var allKeys: [Key] { row.names.compactMap(Key.init(stringValue:)) }

  func contains(_ key: Key) -> Bool { row.names.contains(key.stringValue) }

  func decodeNil(forKey key: Key) throws -> Bool { try value(key) == .null }

  func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool { try decode(Int64.self, forKey: key) != 0 }
  func decode(_ type: String.Type, forKey key: Key) throws -> String {
    guard case .text(let value) = try value(key) else { throw mismatch(type, key) }
    return value
  }
  func decode(_ type: Double.Type, forKey key: Key) throws -> Double {
    switch try value(key) {
    case .real(let value): return value
    case .integer(let value): return Double(value)
    default: throw mismatch(type, key)
    }
  }
  func decode(_ type: Float.Type, forKey key: Key) throws -> Float { Float(try decode(Double.self, forKey: key)) }
  func decode(_ type: Int.Type, forKey key: Key) throws -> Int { Int(try decode(Int64.self, forKey: key)) }
  func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 { throw mismatch(type, key) }
  func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 { throw mismatch(type, key) }
  func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 { Int32(try decode(Int64.self, forKey: key)) }
  func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 {
    guard case .integer(let value) = try value(key) else { throw mismatch(type, key) }
    return value
  }
  func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt { throw mismatch(type, key) }
  func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 { throw mismatch(type, key) }
  func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 { throw mismatch(type, key) }
  func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 { throw mismatch(type, key) }
  func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 { throw mismatch(type, key) }

  func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
    if let raw = T.self as? any RawRepresentable.Type {
      return try decodeRaw(raw, key) as! T
    }
    throw mismatch(type, key)
  }

  func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) throws -> KeyedDecodingContainer<NestedKey> {
    throw mismatch(type, key)
  }
  func nestedUnkeyedContainer(forKey key: Key) throws -> any UnkeyedDecodingContainer { throw mismatch(Row.self, key) }
  func superDecoder() throws -> any Decoder { RowDecoder(row: row) }
  func superDecoder(forKey key: Key) throws -> any Decoder { RowDecoder(row: row) }

  private func decodeRaw<R: RawRepresentable>(_ type: R.Type, _ key: Key) throws -> R {
    let rawValue: Any
    switch try value(key) {
    case .text(let value): rawValue = value
    case .integer(let value): rawValue = R.RawValue.self == Int.self ? Int(value) as Any : value as Any
    case .real(let value): rawValue = value
    case .null, .blob: throw mismatch(type, key)
    }
    guard let raw = rawValue as? R.RawValue, let result = R(rawValue: raw) else { throw mismatch(type, key) }
    return result
  }

  private func value(_ key: Key) throws -> SQLValue {
    guard let index = row.names.firstIndex(of: key.stringValue) else {
      throw DecodingError.keyNotFound(key, .init(codingPath: codingPath, debugDescription: "No column \(key.stringValue)"))
    }
    return row.values[index]
  }

  private func mismatch(_ type: Any.Type, _ key: Key) -> DecodingError {
    let found = (try? value(key)).map { "\($0)" } ?? "missing"
    return .typeMismatch(type, .init(codingPath: codingPath + [key], debugDescription: "Column \(key.stringValue) is \(found)"))
  }
}
