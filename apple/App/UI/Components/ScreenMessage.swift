import SwiftUI

struct ScreenMessage: View {
  let text: String
  var isError = false

  init(_ text: String, isError: Bool = false) {
    self.text = text
    self.isError = isError
  }

  var body: some View {
    Text(text)
      .appFont(size: 15)
      .foregroundStyle(isError ? Colors.destructive : Colors.secondaryLabel)
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)
      .padding(32)
  }
}
