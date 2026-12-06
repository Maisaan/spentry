import SwiftUI

/// The centred secondary `message` text screens show in place of a list, red when it reports a problem.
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

/// `sectionTitle` above a list section: uppercase, semibold, secondary.
struct ListSectionTitle: View {
  let title: String

  var body: some View {
    Text(title.uppercased())
      .appFont(size: 13, weight: .semibold)
      .foregroundStyle(Colors.secondaryLabel)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 20)
      .padding(.top, 20)
      .padding(.bottom, 6)
  }
}
