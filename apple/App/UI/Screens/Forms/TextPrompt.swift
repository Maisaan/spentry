import UIKit

/// React Native's `Alert.prompt(title, message, onSubmit, 'plain-text', defaultValue)`: Cancel and OK, with OK
/// handing over the typed text.
@MainActor
func showTextPrompt(
  _ title: String, _ message: String, defaultValue: String, onSubmit: @escaping @MainActor (String) -> Void
) {
  let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
  alert.addTextField { $0.text = defaultValue }
  alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
  alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak alert] _ in
    let text = alert?.textFields?.first?.text ?? ""
    MainActor.assumeIsolated { onSubmit(text) }
  })
  AppServices.shared.topViewController()?.present(alert, animated: true)
}
