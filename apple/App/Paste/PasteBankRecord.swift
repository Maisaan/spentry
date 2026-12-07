import PhotosUI
import SpentryCore
import SwiftUI

/// Logs a copied bank SMS, or opens a copied transfer slip image for review before logging it.
/// Shows nothing if the app locked meanwhile: alerts and sheets would open above the lock screen.
@MainActor
func pasteBankRecord(session: AppSession, router: Router, appLock: AppLock) async {
  let paste = BankRecordImport(source: .clipboard, database: session.database, router: router, appLock: appLock)
  do {
    let pasteboard = UIPasteboard.general
    if pasteboard.hasImages { return try await paste.reviewPastedSlip() }
    if pasteboard.hasStrings { return try await paste.logPastedText() }
    showAlert("Nothing to paste", "Copy a bank SMS or a transfer slip image first.")
  } catch {
    paste.showError(error)
  }
}

/// Opens a transfer slip chosen in the system photo picker for review before logging it.
@MainActor
func reviewPickedSlip(_ item: PhotosPickerItem, session: AppSession, router: Router, appLock: AppLock) async {
  let pick = BankRecordImport(source: .photos, database: session.database, router: router, appLock: appLock)
  do {
    guard let imageData = try await item.loadTransferable(type: Data.self) else { throw UnreadableImageError() }
    try await pick.reviewSlip(imageData)
  } catch {
    pick.showError(error)
  }
}

private enum BankRecordSource {
  case clipboard, photos
}

@MainActor
private struct BankRecordImport {
  let source: BankRecordSource
  let database: Database
  let router: Router
  let appLock: AppLock

  func showError(_ error: any Error) {
    if appLock.isLocked { return }
    switch source {
    case .clipboard: showAlert("Couldn’t paste", error.localizedDescription)
    case .photos: showAlert("Couldn’t open the photo", error.localizedDescription)
    }
  }

  // iOS hands over an empty clipboard when you tap Don't Allow on its paste prompt.
  func logPastedText() async throws {
    let text = UIPasteboard.general.string ?? ""
    if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
    let pastedAt = nowMs()
    let outcome = try await database.run { try logPastedSms($0, text, pastedAt) }
    if !appLock.isLocked { showPastedSmsOutcome(outcome) }
  }

  func reviewPastedSlip() async throws {
    guard let image = UIPasteboard.general.image else { return }
    guard let jpeg = await fullQualityJpeg(image) else { throw UnreadableImageError() }
    try await reviewSlip(jpeg)
  }

  func reviewSlip(_ imageData: Data) async throws {
    let slip = parseTransferSlip(try await recognizeText(in: imageData))
    if appLock.isLocked { return }
    guard let slip else { return showAlert("Not a transfer slip", notASlipHint) }
    guard slip.isSuccessful else {
      return showAlert("Transfer didn’t go through", "This slip doesn’t show a successful transfer.")
    }
    if slip.isIncoming {
      return showAlert(
        "Money coming in?",
        "This slip reads as a transfer to you, which isn’t spending. If it went out and the minus sign was missed, add it anyway.",
        buttons: [
          AlertButton(title: "Cancel", style: .cancel),
          AlertButton(title: "Add Anyway") {
            Task {
              do { try await offerReview(slip) } catch { showError(error) }
            }
          },
        ]
      )
    }
    try await offerReview(slip)
  }

  private var notASlipHint: String {
    switch source {
    case .clipboard: "Copy a BML or MIB transfer slip, or a bank SMS."
    case .photos: "Pick a screenshot or saved image of a BML or MIB transfer slip."
    }
  }

  private func offerReview(_ slip: TransferSlip) async throws {
    let router = router
    let openReview: @MainActor @Sendable () -> Void = { router.present(.add(slip: slip)) }
    let match = TransferToMatch(slip)
    let logged = try await database.run { try findTransferLikeSlip($0, match) }
    if appLock.isLocked { return }
    guard let logged, case .transfer(let bank, _) = logged.kind else { return openReview() }
    showAlert(
      "Already logged?",
      describeLoggedTransfer(logged, bank: bank),
      buttons: [AlertButton(title: "Cancel", style: .cancel), AlertButton(title: "Add Anyway", action: openReview)]
    )
  }

  private func describeLoggedTransfer(_ transfer: StoredTransaction, bank: Bank) -> String {
    "Spentry has a \(bank.rawValue) transfer of \(transfer.currency) \(formatAmount(transfer.amountMinor)) to \(transfer.merchant) on \(fullDateTime(transfer.occurredAt))."
  }

  private func showPastedSmsOutcome(_ outcome: PastedSmsOutcome) {
    switch outcome {
    case .logged: showAlert("Logged", "It’s in your transactions now.")
    case .alreadyLogged: showAlert("Already logged", "Spentry already has this SMS.")
    case .unrecognized:
      showAlert(
        "Not a bank SMS Spentry reads",
        "Copy the full text of a BML or MIB purchase or MIB transfer SMS, or a transfer slip image."
      )
    }
  }
}

@concurrent
private func fullQualityJpeg(_ image: UIImage) async -> Data? {
  image.jpegData(compressionQuality: 1)
}
