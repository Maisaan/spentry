import UIKit

/// Asks iOS for background time before returning, so the app can't be suspended between the call and the work starting.
@MainActor
func startBackgroundTask(
  named name: String, _ operation: @escaping @MainActor () async -> Void
) -> Task<Void, Never> {
  let assertion = BackgroundTaskAssertion(name: name)
  return Task {
    await operation()
    assertion.end()
  }
}

@MainActor
private final class BackgroundTaskAssertion {
  private var identifier = UIBackgroundTaskIdentifier.invalid

  init(name: String) {
    identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in self?.end() }
  }

  func end() {
    guard identifier != .invalid else { return }
    UIApplication.shared.endBackgroundTask(identifier)
    identifier = .invalid
  }
}
