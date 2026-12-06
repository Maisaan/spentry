import LocalAuthentication

enum DeviceOwnerConfirmation: Sendable {
  case confirmed
  case denied
  /// The phone has no passcode or Face ID set up, so there is nothing to confirm with.
  case unprotected
}

@MainActor
func confirmDeviceOwner(_ promptMessage: String) async -> DeviceOwnerConfirmation {
  let context = LAContext()
  var policyError: NSError?
  guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &policyError) else { return .unprotected }

  context.localizedCancelTitle = "Cancel"
  context.localizedFallbackTitle = "Use Passcode"
  do {
    try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: promptMessage)
    return .confirmed
  } catch let error as LAError where error.code == .passcodeNotSet || error.code == .biometryNotEnrolled {
    return .unprotected
  } catch {
    return .denied
  }
}
