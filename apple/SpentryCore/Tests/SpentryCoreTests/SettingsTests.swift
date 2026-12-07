import Foundation
import Testing
@testable import SpentryCore

private struct SettingsFolders {
  let root = FileManager.default.temporaryDirectory.appending(path: "SettingsTests-\(UUID().uuidString)", directoryHint: .isDirectory)
  var applicationSupport: URL { root.appending(path: "Application Support", directoryHint: .isDirectory) }
  var settingsFile: URL { applicationSupport.appending(path: SettingsStore.fileName, directoryHint: .notDirectory) }

  var store: SettingsStore { SettingsStore(fileURL: settingsFile) }

  func remove() { try? FileManager.default.removeItem(at: root) }

  func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }
}

@Suite struct SettingsStoreTests {
  @Test func startsUnsetWhenNothingIsStored() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    #expect(try folders.store.load() == Settings())
    #expect(!folders.exists(folders.settingsFile))
  }

  @Test func savesEachChangeOverTheOthers() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try folders.store.update { $0.requiresFaceId = true }
    try folders.store.update { $0.usdRate = 15.42 }
    try folders.store.update { $0.convertsUsd = true }
    try folders.store.update { $0.isSpendingBreakdownOpen = true }

    #expect(
      try folders.store.load() == Settings(requiresFaceId: true, convertsUsd: true, usdRate: 15.42, isSpendingBreakdownOpen: true)
    )
  }

  @Test func anUnreadableSettingsFileThrowsAndIsNeverOverwritten() throws {
    let folders = SettingsFolders()
    defer { folders.remove() }
    try FileManager.default.createDirectory(at: folders.applicationSupport, withIntermediateDirectories: true)
    try Data("not json".utf8).write(to: folders.settingsFile)

    #expect(throws: (any Error).self) { try folders.store.load() }
    #expect(throws: (any Error).self) { try folders.store.update { $0.requiresFaceId = false } }
    #expect(try Data(contentsOf: folders.settingsFile) == Data("not json".utf8))
  }

  @Test func convertsOnlyWhenSwitchedOnWithARate() {
    #expect(Settings(convertsUsd: true, usdRate: 15.42).conversionRates == ["USD": 15.42])
    #expect(Settings(convertsUsd: false, usdRate: 15.42).conversionRates == noConversionRates)
    #expect(Settings(convertsUsd: true, usdRate: nil).conversionRates == noConversionRates)
  }
}
