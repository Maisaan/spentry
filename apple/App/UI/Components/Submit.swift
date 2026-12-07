import SwiftUI

/// Runs `work` with `isBusy` on until it ends, and shows any failure in an alert titled `failureTitle`.
@MainActor
func submit(isBusy: Binding<Bool>, failureTitle: String, _ work: @escaping @MainActor () async throws -> Void) {
  isBusy.wrappedValue = true
  Task {
    defer { isBusy.wrappedValue = false }
    do {
      try await work()
    } catch {
      showAlert(failureTitle, error.localizedDescription)
    }
  }
}
