import Foundation

/// A failure whose message is shown to the user as is, like `throw new Error('…')` in the TS code.
public struct SpentryError: Error, LocalizedError, Equatable, Sendable {
  public let message: String

  public init(_ message: String) {
    self.message = message
  }

  public var errorDescription: String? { message }
}

/// `describeError`: the message an alert shows for any failure. Native errors reached the TS code as their
/// `localizedDescription`, so system errors read the same here.
public func describeError(_ error: any Error) -> String {
  (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
}
