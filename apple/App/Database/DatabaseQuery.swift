import Observation
import SpentryCore

/// A read that reloads after every finished write, for a screen to show.
///
///     @State private var review = DatabaseQuery { try listSmsToReview($0) }
///     …
///     .task { await review.observe(session.database) }
///
/// Creating one does no work, so it is safe as a `@State` initial value; `observe` loads and keeps it current until
/// its task is cancelled. When the read depends on screen state, pass it in `.task(id:)` with `observe(_:query:)`.
@Observable
@MainActor
final class DatabaseQuery<Value: Sendable> {
  enum State {
    case loading
    case ready(Value)
    case error(message: String)
  }

  private(set) var state: State = .loading

  @ObservationIgnored private var query: @Sendable (SQLiteConnection) throws -> Value
  @ObservationIgnored private var latestRequest = 0

  init(_ query: @escaping @Sendable (SQLiteConnection) throws -> Value) {
    self.query = query
  }

  var value: Value? {
    if case .ready(let value) = state { value } else { nil }
  }

  func observe(_ database: Database, query: @escaping @Sendable (SQLiteConnection) throws -> Value) async {
    self.query = query
    await observe(database)
  }

  func observe(_ database: Database) async {
    // Subscribed before the first load, so a write that finishes during it still triggers a reload.
    let writes = database.writes.stream()
    await load(database)
    for await _ in writes {
      await load(database)
    }
  }

  private func load(_ database: Database) async {
    latestRequest += 1
    let request = latestRequest
    let query = query
    let isCurrent = { !Task.isCancelled && request == self.latestRequest }
    do {
      let value = try await database.run(query)
      if isCurrent() { state = .ready(value) }
    } catch {
      if isCurrent() { state = .error(message: describeError(error)) }
    }
  }
}
