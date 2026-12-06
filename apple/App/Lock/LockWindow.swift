import SpentryCore
import SwiftUI
import UIKit

/// A window above the app's own, so the lock also covers sheets and alerts, which UIKit presents over any view.
@MainActor
final class LockWindow {
  private let window: UIWindow
  private weak var appWindow: UIWindow?

  init(windowScene: UIWindowScene, appLock: AppLock, appWindow: UIWindow) {
    window = UIWindow(windowScene: windowScene)
    window.windowLevel = .alert + 1
    window.rootViewController = UIHostingController(rootView: LockScreen(appLock: appLock))
    self.appWindow = appWindow
    appLock.onModeChange = { [weak self] mode in self?.show(mode) }
    show(appLock.mode)
  }

  private func show(_ mode: LockScreenMode) {
    window.isHidden = mode == .hidden
    appWindow?.accessibilityElementsHidden = mode != .hidden
    // The keyboard lives in its own window, above this one.
    if mode == .locked { appWindow?.endEditing(true) }
  }
}

struct LockScreen: View {
  let appLock: AppLock

  var body: some View {
    VStack(spacing: 20) {
      Image(systemName: "lock")
        .font(.system(size: 48))
        .foregroundStyle(Color(uiColor: .secondaryLabel))
      if appLock.mode == .locked {
        Text("Spentry is locked")
          .font(.system(size: 20, weight: .semibold))
          .foregroundStyle(Color(uiColor: .label))
        Button {
          appLock.unlock()
        } label: {
          Label("Unlock", systemImage: "viewfinder")
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .disabled(appLock.state.isAuthenticating)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(uiColor: .systemBackground))
  }
}
