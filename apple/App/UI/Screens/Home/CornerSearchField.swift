import SwiftUI

/// A glass search button in the bottom-trailing corner that morphs into a search field when tapped.
struct CornerSearchField: View {
  @Binding var text: String
  @State private var isOpened = false
  @FocusState private var isFocused: Bool
  @Namespace private var glass

  private var hasQuery: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  // A query outlives this view (the selection bar replaces it), so the field reopens around it.
  private var isExpanded: Bool { isOpened || hasQuery }

  var body: some View {
    GlassEffectContainer(spacing: 8) {
      HStack(spacing: 8) {
        Spacer(minLength: 0)
        if isExpanded {
          field
          closeButton
        } else {
          openButton
        }
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 8)
    .onChange(of: isFocused) { _, isFocused in
      if !isFocused && !hasQuery { collapse() }
    }
  }

  private var openButton: some View {
    Button(action: expand) {
      Image(ToolbarIcon.searchNormal)
        .frame(width: 48, height: 48)
        .contentShape(.circle)
    }
    .buttonStyle(.plain)
    .glassEffect(.regular.interactive(), in: .circle)
    .glassEffectID("search", in: glass)
    .accessibilityLabel("Search transactions")
  }

  private var field: some View {
    HStack(spacing: 8) {
      Image(ToolbarIcon.searchNormal)
        .foregroundStyle(.secondary)
      TextField("Search transactions", text: $text)
        .focused($isFocused)
        .submitLabel(.search)
        .onAppear { if !hasQuery { isFocused = true } }
    }
    .padding(.horizontal, 14)
    .frame(height: 48)
    .glassEffect(.regular.interactive(), in: .capsule)
    .glassEffectID("search", in: glass)
  }

  private var closeButton: some View {
    Button(action: collapse) {
      Image(ToolbarIcon.close)
        .frame(width: 48, height: 48)
        .contentShape(.circle)
    }
    .buttonStyle(.plain)
    .glassEffect(.regular.interactive(), in: .circle)
    .glassEffectID("close", in: glass)
    .accessibilityLabel("Close search")
  }

  private func expand() {
    withAnimation(.smooth(duration: 0.35)) { isOpened = true }
  }

  private func collapse() {
    isFocused = false
    withAnimation(.smooth(duration: 0.35)) {
      text = ""
      isOpened = false
    }
  }
}
