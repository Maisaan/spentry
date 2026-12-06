import SwiftUI

struct CategoryScreen: View {
  let id: String
  let month: String?
  let source: String?

  var body: some View {
    Text("Category")
      .navigationBarTitleDisplayMode(.large)
  }
}
