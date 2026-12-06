import SwiftUI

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
