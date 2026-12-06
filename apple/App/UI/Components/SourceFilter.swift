import SpentryCore
import SwiftUI

/// "All" plus one chip per source; the selected one is prominent. `nil` means all sources.
struct SourceFilter: View {
  let sources: [Source]
  let selected: Source?
  let onChange: (Source?) -> Void

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 8) {
        GlassButton("All", prominent: selected == nil) { onChange(nil) }
        ForEach(sources, id: \.self) { source in
          GlassButton(source.rawValue, prominent: selected == source) { onChange(source) }
        }
      }
      .padding(.horizontal, 20)
      .padding(.top, 16)
    }
    .scrollIndicators(.hidden)
  }
}
