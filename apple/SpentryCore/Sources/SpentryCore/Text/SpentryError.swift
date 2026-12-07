import Foundation

/// A failure whose message is shown to the user as is.
public struct SpentryError: Error, LocalizedError, Equatable, Sendable {
  public let message: String

  public init(_ message: String) {
    self.message = message
  }

  public var errorDescription: String? { message }
}
