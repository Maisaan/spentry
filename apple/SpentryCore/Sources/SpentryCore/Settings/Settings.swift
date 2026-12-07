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

  public init(fileURL: URL) {
    self.fileURL = fileURL
  }

  public func load() throws -> Settings {
    guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return Settings() }
    return try JSONDecoder().decode(Settings.self, from: Data(contentsOf: fileURL))
  }

  @discardableResult
  public func update(_ change: (inout Settings) -> Void) throws -> Settings {
    var settings = try load()
    change(&settings)
    try write(settings, to: fileURL)
    return settings
  }

  private func write(_ settings: Settings, to file: URL) throws {
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    try encoder.encode(settings).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }
}
