import Observation
import SpentryCore
import UIKit

@Observable
@MainActor
final class InboxDrainer {
  /// Shown in red above the home list until a drain works.
  private(set) var problem: String?

  private let database: Database
  private let inbox: BankSmsInboxStore
  private let replies: TransferReplyStore
  @ObservationIgnored private var queue: Task<Void, Never>?
  @ObservationIgnored private var activeObserver: NotificationCenter.ObservationToken?

  init(database: Database, inbox: BankSmsInboxStore, replies: TransferReplyStore) {
    self.database = database
    self.inbox = inbox
    self.replies = replies
  }

  func start() {
    drain()
    activeObserver = NotificationCenter.default.addObserver(of: UIApplication.self, for: .didBecomeActive) { [weak self] _ in
      self?.drain()
    }
  }

  @discardableResult
  func drain() -> Task<Void, Never> {
    let previous = queue
    // An intent run launches the app in the background; this keeps it awake until the SMS is in the database.
    let next = startBackgroundTask(named: "Drain bank SMS inbox") { [self] in
      await previous?.value
      await drainOnce()
    }
    queue = next
    return next
  }

  private func drainOnce() async {
    do {
      let smsFailures = try await database.run { [inbox] db in
        try drainBankSmsInbox(inbox) { message, receivedAt in _ = try ingestSms(db, message, receivedAt) }
      }
      if let firstFailure = smsFailures.first {
        problem = "\(smsFailures.count) bank SMS couldn't be saved yet: \(firstFailure.localizedDescription)"
        return
      }
      let replyFailures = try await database.run { [replies] db in try drainTransferReplies(db, replies) }
      if let firstFailure = replyFailures.first {
        problem = "\(replyFailures.count) transfer replies couldn't be saved yet: \(firstFailure.localizedDescription)"
      } else {
        problem = nil
      }
    } catch {
      problem = "Couldn't read incoming bank SMS: \(error.localizedDescription)"
    }
  }
}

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
