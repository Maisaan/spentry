import SwiftUI

/// A borderless text field for a form row, with React Native's `autoFocus` and `selectTextOnFocus`. Style it, and set
/// its keyboard and submit behaviour, with modifiers outside it.
struct FormTextField: View {
  @Binding var text: String
  var placeholder: String?
  var autoFocus = false
  var selectsAllOnFocus = false

  @FocusState private var isFocused: Bool
  @State private var selection: TextSelection?

  var body: some View {
    TextField("", text: $text, selection: $selection, prompt: prompt)
      .focused($isFocused)
      .onChange(of: isFocused) { _, focused in
        guard focused, selectsAllOnFocus else { return }
        // After the tap that focused the field has placed its caret, which would replace the selection.
        Task { selection = TextSelection(range: text.startIndex..<text.endIndex) }
      }
      .onAppear {
        if autoFocus { isFocused = true }
      }
  }

  private var prompt: Text? {
    placeholder.map { Text($0).foregroundStyle(Colors.secondaryLabel) }
  }
}
