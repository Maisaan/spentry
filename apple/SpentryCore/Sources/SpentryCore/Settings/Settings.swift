import Foundation

public struct Settings: Codable, Equatable, Sendable {
  public var requiresFaceId: Bool
  public var convertsUsd: Bool
  public var usdRate: Double?
  public var isSpendingBreakdownOpen: Bool

  public init(requiresFaceId: Bool = false, convertsUsd: Bool = false, usdRate: Double? = nil, isSpendingBreakdownOpen: Bool = false) {
    self.requiresFaceId = requiresFaceId
    self.convertsUsd = convertsUsd
    self.usdRate = usdRate
    self.isSpendingBreakdownOpen = isSpendingBreakdownOpen
  }

  public var conversionRates: ConversionRates {
    guard convertsUsd, let usdRate else { return noConversionRates }
    return ["USD": usdRate]
  }
}

/// One JSON file that can't be read before the first unlock, so a Face ID requirement is never mistaken for unset.
public struct SettingsStore: Sendable {
  public static let fileName = "Settings.json"

  public let fileURL: URL
  private let legacyFiles: [URL]

  /// `legacyFolders` are searched in order for the earlier build's settings file, imported on the first load.
  public init(fileURL: URL, legacyFolders: [URL] = []) {
    self.fileURL = fileURL
    legacyFiles = legacyFolders.map { $0.appending(path: legacySettingsFileName, directoryHint: .notDirectory) }
  }

  public func load() throws -> Settings {
    guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else {
      guard let legacyFile = legacyFiles.first(where: { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }) else {
        return Settings()
      }
      return try importLegacySettings(from: legacyFile)
    }
    let settings = try read(fileURL)
    try removeLegacyFiles()
    return settings
  }

  @discardableResult
  public func update(_ change: (inout Settings) -> Void) throws -> Settings {
    var settings = try load()
    change(&settings)
    try write(settings, to: fileURL)
    return settings
  }

  // The settings file only appears once the imported copy reads back the same, so a half-done import is redone.
  private func importLegacySettings(from legacyFile: URL) throws -> Settings {
    let imported = try readLegacySettings(legacyFile)
    let staging = fileURL.deletingLastPathComponent().appending(path: ".\(Self.fileName).importing", directoryHint: .notDirectory)
    try write(imported, to: staging)
    guard try read(staging) == imported else { throw SpentryError("The imported settings didn't read back the same.") }
    try FileManager.default.moveItem(at: staging, to: fileURL)
    try removeLegacyFiles()
    return imported
  }

  private func removeLegacyFiles() throws {
    for file in legacyFiles { try removeDatabaseFiles(at: file) }
  }

  private func read(_ file: URL) throws -> Settings {
    try JSONDecoder().decode(Settings.self, from: Data(contentsOf: file))
  }

  private func write(_ settings: Settings, to file: URL) throws {
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    try encoder.encode(settings).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }
}
