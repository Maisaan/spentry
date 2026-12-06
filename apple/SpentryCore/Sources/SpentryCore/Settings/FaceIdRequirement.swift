import Foundation

public let requireFaceIdKey = "settings.requireFaceId"
private let requiredValue = "true"

public func isFaceIdRequired(in store: KeyValueStore) throws -> Bool {
  try store.getItem(requireFaceIdKey) == requiredValue
}

public func setFaceIdRequired(_ isRequired: Bool, in store: KeyValueStore) throws {
  if isRequired {
    try store.setItem(requireFaceIdKey, requiredValue)
  } else {
    try store.removeItem(requireFaceIdKey)
  }
}
