import Foundation

public protocol BankSmsInbox {
  func entries() throws -> [BankSmsInboxEntry]
  func removeEntry(id: String) throws
}

extension BankSmsInboxStore: BankSmsInbox {}

public func drainBankSmsInbox(_ inbox: some BankSmsInbox, _ ingest: (_ message: String, _ receivedAt: EpochMs) throws -> Void) throws -> [any Error] {
  var failures: [any Error] = []

  for entry in try inbox.entries() {
    do {
      if !entry.message.trimmingSmsWhitespace().isEmpty { try ingest(entry.message, entry.receivedAt) }
      try inbox.removeEntry(id: entry.id)
    } catch {
      failures.append(error)
    }
  }

  return failures
}
