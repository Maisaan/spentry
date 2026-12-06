import Foundation
import Synchronization

final class Broadcast<Element: Sendable>: Sendable {
  private let continuations = Mutex<[UUID: AsyncStream<Element>.Continuation]>([:])

  func send(_ element: Element) {
    for continuation in continuations.withLock({ Array($0.values) }) { continuation.yield(element) }
  }

  func stream() -> AsyncStream<Element> {
    let (stream, continuation) = AsyncStream<Element>.makeStream()
    let id = UUID()
    continuations.withLock { $0[id] = continuation }
    continuation.onTermination = { [weak self] _ in
      self?.continuations.withLock { _ = $0.removeValue(forKey: id) }
    }
    return stream
  }
}
