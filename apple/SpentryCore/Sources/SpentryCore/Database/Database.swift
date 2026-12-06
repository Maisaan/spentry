import Foundation
import Synchronization

/// Owns the app's one connection. Each call runs a synchronous body, so transactions can't interleave.
public actor Database {
  private let connection: SQLiteConnection
  public nonisolated let writes: WriteNotifier

  public init(connection: SQLiteConnection) {
    self.connection = connection
    let writes = WriteNotifier()
    self.writes = writes
    connection.onWriteFinished = { writes.notify() }
  }

  public func run<T: Sendable>(_ body: @Sendable (SQLiteConnection) throws -> T) throws -> T {
    try body(connection)
  }
}

/// Fans out "a write finished" to every listener, after commits and rollbacks alike.
public final class WriteNotifier: Sendable {
  private let continuations = Mutex<[UUID: AsyncStream<Void>.Continuation]>([:])

  public init() {}

  public func notify() {
    for continuation in continuations.withLock({ Array($0.values) }) { continuation.yield() }
  }

  public func stream() -> AsyncStream<Void> {
    let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let id = UUID()
    continuations.withLock { $0[id] = continuation }
    continuation.onTermination = { [weak self] _ in
      self?.continuations.withLock { _ = $0.removeValue(forKey: id) }
    }
    return stream
  }
}
