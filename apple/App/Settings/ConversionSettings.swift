import Observation
import SpentryCore
import os

/// src/settings/conversion-rates.ts: the USD switch and rate, kept in the kv-store and observed by every screen that
/// converts amounts. Reading `rates` in a view body re-renders it when either setting changes.
@Observable
@MainActor
final class ConversionSettings {
  static let shared = ConversionSettings(keyValueStore: AppServices.shared.keyValueStore)

  private var storedUsdRate: String?
  private var storedConvertsUsd: String?
  @ObservationIgnored private let keyValueStore: KeyValueStore

  init(keyValueStore: KeyValueStore) {
    self.keyValueStore = keyValueStore
    storedUsdRate = Self.read(usdRateKey, from: keyValueStore)
    storedConvertsUsd = Self.read(convertsUsdKey, from: keyValueStore)
  }

  var convertsUsd: Bool {
    SpentryCore.convertsUsd(storedConvertsUsd: storedConvertsUsd, storedUsdRate: storedUsdRate)
  }

  var usdRate: Double? {
    storedUsdRate.flatMap(parseConversionRate)
  }

  var rates: ConversionRates {
    conversionRates(storedUsdRate: storedUsdRate, storedConvertsUsd: storedConvertsUsd)
  }

  func setUsdRate(_ rate: Double?) throws {
    try SpentryCore.setUsdRate(rate, in: keyValueStore)
    storedUsdRate = rate.map(jsNumberString)
  }

  func setConvertsUsd(_ converts: Bool) throws {
    try SpentryCore.setConvertsUsd(converts, in: keyValueStore)
    storedConvertsUsd = String(converts)
  }

  // An unreadable settings file reads as unset: amounts show unconverted rather than the app failing to start.
  private static func read(_ key: String, from keyValueStore: KeyValueStore) -> String? {
    do {
      return try keyValueStore.getItem(key)
    } catch {
      Logger(subsystem: "com.maisaan.spentry", category: "Settings")
        .error("Couldn't read \(key, privacy: .public): \(error, privacy: .public)")
      return nil
    }
  }
}
