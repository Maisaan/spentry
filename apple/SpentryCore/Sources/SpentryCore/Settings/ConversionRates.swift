import Foundation

public let usdRateKey = "settings.usdToMvrRate"
public let convertsUsdKey = "settings.convertsUsd"

public func getUsdRate(in store: KeyValueStore) throws -> Double? {
  try store.getItem(usdRateKey).flatMap(parseConversionRate)
}

public func setUsdRate(_ rate: Double?, in store: KeyValueStore) throws {
  if let rate {
    try store.setItem(usdRateKey, jsNumberString(rate))
  } else {
    try store.removeItem(usdRateKey)
  }
}

public func convertsUsd(in store: KeyValueStore) throws -> Bool {
  convertsUsd(storedConvertsUsd: try store.getItem(convertsUsdKey), storedUsdRate: try store.getItem(usdRateKey))
}

public func setConvertsUsd(_ converts: Bool, in store: KeyValueStore) throws {
  try store.setItem(convertsUsdKey, String(converts))
}

public func conversionRates(in store: KeyValueStore) throws -> ConversionRates {
  conversionRates(storedUsdRate: try store.getItem(usdRateKey), storedConvertsUsd: try store.getItem(convertsUsdKey))
}

// Before the switch existed, a saved rate meant converting, so an unset switch follows the rate.
public func convertsUsd(storedConvertsUsd: String?, storedUsdRate: String?) -> Bool {
  storedConvertsUsd == nil ? storedUsdRate != nil : storedConvertsUsd == "true"
}

public func conversionRates(storedUsdRate: String?, storedConvertsUsd: String?) -> ConversionRates {
  let converts = convertsUsd(storedConvertsUsd: storedConvertsUsd, storedUsdRate: storedUsdRate)
  guard converts, let storedUsdRate, let usdRate = parseConversionRate(storedUsdRate) else { return noConversionRates }
  return ["USD": usdRate]
}
