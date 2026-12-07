import SpentryCore
import UIKit
import os

struct AlertButton {
  let title: String
  var style: UIAlertAction.Style = .default
  var action: (@MainActor () -> Void)?

  static let ok = AlertButton(title: "OK")
}

/// A system alert above whatever is on screen, sheets included.
@MainActor
func showAlert(_ title: String, _ message: String? = nil, buttons: [AlertButton] = [.ok]) {
  let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
  for button in buttons {
    alert.addAction(UIAlertAction(title: button.title, style: button.style) { _ in
      MainActor.assumeIsolated { button.action?() }
    })
  }
  guard let presenter = AppServices.shared.topViewController() else {
    Logger(category: "Alerts")
      .error("No screen to show the alert on: \(title, privacy: .public)")
    return
  }
  presenter.present(alert, animated: true)
}
