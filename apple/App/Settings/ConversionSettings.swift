import Observation
import SpentryCore
import UIKit
import os

/// The USD switch and rate, observed by every screen that converts amounts.
/// Reading `rates` in a view body re-renders it when either setting changes.
@Observable
@MainActor
final class ConversionSettings {
  static let shared = ConversionSettings(store: AppServices.shared.settings)

  private(set) var convertsUsd = false
  private(set) var usdRate: Double?
  private let store: SettingsStore
  @ObservationIgnored private var isUnread = true
  @ObservationIgnored private var protectedDataObserver: NotificationCenter.ObservationToken?

  init(store: SettingsStore) {
    self.store = store
    readIfUnread()
    // Settings can't be read before the first unlock; a background launch then shows them once they can.
    protectedDataObserver = NotificationCenter.default.addObserver(of: UIApplication.self, for: .protectedDataDidBecomeAvailable) {
      [weak self] _ in self?.readIfUnread()
    }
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

  // Until they can be read, amounts show unconverted rather than the app failing to start.
  private func readIfUnread() {
    guard isUnread else { return }
    do {
      let settings = try store.load()
      convertsUsd = settings.convertsUsd
      usdRate = settings.usdRate
      isUnread = false
    } catch {
      Logger(subsystem: "com.maisaan.spentry", category: "Settings")
        .error("Couldn't read the conversion settings: \(error, privacy: .public)")
    }
  }
}
