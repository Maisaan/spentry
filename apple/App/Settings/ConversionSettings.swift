import Observation
import SpentryCore
import os

/// The USD switch and rate, observed by every screen that converts amounts.
/// Reading `rates` in a view body re-renders it when either setting changes.
@Observable
@MainActor
final class ConversionSettings {
  static let shared = ConversionSettings(store: AppServices.shared.settings)

  private(set) var convertsUsd: Bool
  private(set) var usdRate: Double?
  private let store: SettingsStore

  init(store: SettingsStore) {
    self.store = store
    let settings = Self.read(store)
    convertsUsd = settings.convertsUsd
    usdRate = settings.usdRate
  }

  var rates: ConversionRates {
    Settings(convertsUsd: convertsUsd, usdRate: usdRate).conversionRates
  }

  func setUsdRate(_ rate: Double?) throws {
    try store.update { $0.usdRate = rate }
    usdRate = rate
  }

  func setConvertsUsd(_ converts: Bool) throws {
    try store.update { $0.convertsUsd = converts }
    convertsUsd = converts
  }

  // Unreadable settings read as unset: amounts show unconverted rather than the app failing to start.
  private static func read(_ store: SettingsStore) -> Settings {
    do {
      return try store.load()
    } catch {
      Logger(subsystem: "com.maisaan.spentry", category: "Settings")
        .error("Couldn't read the conversion settings: \(error, privacy: .public)")
      return Settings()
    }
  }
}
