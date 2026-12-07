import SwiftUI

/// A labelled switch inside a grouped list, below another row (it draws the divider above itself).
struct SwitchRow: View {
  let label: String
  @Binding var isOn: Bool

  init(label: String, isOn: Binding<Bool>) {
    self.label = label
    _isOn = isOn
  }

  init(label: String, value: Bool, onValueChange: @escaping @MainActor (Bool) -> Void) {
    self.init(label: label, isOn: Binding(get: { value }, set: { onValueChange($0) }))
  }

  var body: some View {
    VStack(spacing: 0) {
      Hairline()
      HStack(spacing: 10) {
        Text(label)
          .appFont(size: 16)
          .foregroundStyle(Colors.secondaryLabel)
        Spacer(minLength: 0)
        Toggle(label, isOn: $isOn)
          .labelsHidden()
      }
      .frame(minHeight: 46)
      .padding(.trailing, 14)
    }
  }
}
