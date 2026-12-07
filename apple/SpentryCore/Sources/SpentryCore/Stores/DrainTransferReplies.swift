import Foundation

public protocol TransferReplies {
  func entries() throws -> [TransferReplyEntry]
  func removeEntry(id: String) throws
}

extension TransferReplyStore: TransferReplies {}

/// Run after the SMS inbox is drained, so the SMS a reply answers is already stored.
public func drainTransferReplies(_ db: SQLiteConnection, _ replies: some TransferReplies) throws -> [any Error] {
  var failures: [any Error] = []

  for reply in try replies.entries() {
    do {
      try applyTransferReply(db, reply)
      try replies.removeEntry(id: reply.id)
    } catch {
      failures.append(error)
    }
  }

  return failures
}

// A reply that can't be read is dropped: its SMS stays in Review, where the transfer can be logged by hand.
private func applyTransferReply(_ db: SQLiteConnection, _ reply: TransferReplyEntry) throws {
  guard let smsId = try findSmsIdByBody(db, reply.smsMessage) else { return }

  switch reply.action {
  case .dismiss:
    try deleteUnrecognizedSms(db, smsId)
  case .log(let text):
    if let transfer = parseTransferReply(text) { try logTransfer(db, smsId, transfer) }
  }
}
