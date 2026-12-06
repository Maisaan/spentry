import SwiftUI
import UIKit

extension View {
  /// Screens pushed on top of this one show `title` on their back button, as react-native-screens set it.
  /// SwiftUI leaves `backButtonTitle` unset, and iOS then shows only the chevron.
  func backButtonTitle(_ title: String) -> some View {
    background(BackButtonTitleSetter(title: title).frame(width: 0, height: 0).accessibilityHidden(true))
  }
}

private struct BackButtonTitleSetter: UIViewControllerRepresentable {
  let title: String

  func makeUIViewController(context: Context) -> Controller {
    Controller()
  }

  func updateUIViewController(_ controller: Controller, context: Context) {
    controller.backTitle = title
  }

  final class Controller: UIViewController {
    var backTitle = "" {
      didSet { applyBackTitle() }
    }

    override func didMove(toParent parent: UIViewController?) {
      super.didMove(toParent: parent)
      applyBackTitle()
    }

    override func viewWillAppear(_ animated: Bool) {
      super.viewWillAppear(animated)
      applyBackTitle()
    }

    private func applyBackTitle() {
      guard let item = parent?.navigationItem else { return }
      item.backButtonTitle = backTitle
      item.backButtonDisplayMode = .default
    }
  }
}
