import SpentryCore
import SwiftUI
import UIKit

struct DataSection: View {
  @Environment(AppServices.self) private var services
  @Environment(AppSession.self) private var session
  @State private var isExporting = false

  var body: some View {
    SettingsSection(title: "Data") {
      SettingsRow("Export Database", icon: .export, iconColor: .gray, isDisabled: isExporting, role: .action, onPress: exportCopy)
    }
  }

  private func exportCopy() {
    isExporting = true
    Task {
      defer { isExporting = false }
      do {
        try await exportDatabase(session.database, directory: services.directories.database)
      } catch {
        showAlert("Couldn’t export", describeError(error))
      }
    }
  }
}

/// Opens the share sheet with a copy of the database, then deletes the copy however sharing ended.
@MainActor
private func exportDatabase(_ database: Database, directory: URL) async throws {
  let copy = try await database.run { try copyDatabaseForExport($0, in: directory, now: nowMs()) }
  var sharingError: (any Error)?
  do {
    try await share(copy)
  } catch {
    sharingError = error
  }
  try deleteDatabaseCopy(name: copy.lastPathComponent, in: directory)
  if let sharingError { throw sharingError }
}

/// React Native's `Share.share({ url })`: returns once the share sheet closes.
@MainActor
private func share(_ file: URL) async throws {
  guard let presenter = AppServices.shared.topViewController() else {
    throw SpentryError("There is no screen to show the share sheet on.")
  }
  try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
    let shareSheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    shareSheet.completionWithItemsHandler = { [weak shareSheet] _, _, _, error in
      // Resuming twice would crash, and the handler isn't documented to run only once.
      shareSheet?.completionWithItemsHandler = nil
      if let error { continuation.resume(throwing: error) } else { continuation.resume() }
    }
    presenter.present(shareSheet, animated: true)
  }
}
