import SpentryCore

@MainActor
func startWrite(_ database: Database, failureTitle: String, _ write: @escaping @Sendable (SQLiteConnection) throws -> Void) {
  Task {
    do {
      try await database.run(write)
    } catch {
      showAlert(failureTitle, error.localizedDescription)
    }
  }
}
