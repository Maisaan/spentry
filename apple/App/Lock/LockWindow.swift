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

/// The launch screen's mark on a dark ink wash, with Unlock in thumb reach. Shows nothing of the user's data.
struct LockScreen: View {
  let appLock: AppLock

  var body: some View {
    ZStack {
      LinearGradient(stops: lockWashStops, startPoint: .top, endPoint: .bottom)
      // At its own size and dead centre, like the launch screen, so a cold start lands here without a jump.
      Image("SplashIcon")
        .accessibilityHidden(true)
    }
    .ignoresSafeArea()
    .overlay(alignment: .bottom) {
      if appLock.mode == .locked {
        GlassButton("Unlock", size: .large, isDisabled: appLock.state.isAuthenticating, icon: .scan) {
          appLock.unlock()
        }
        .padding(.bottom, 24)
      }
    }
    .environment(\.colorScheme, .dark)
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Spentry is locked")
  }
}

private let lockWashStops: [Gradient.Stop] = [
  .init(color: Color(uiColor: UIColor(hex: "#13201F")), location: 0),
  .init(color: Color(uiColor: UIColor(hex: "#111418")), location: 0.3),
  .init(color: Color(uiColor: UIColor(hex: "#0E1114")), location: 1),
]
