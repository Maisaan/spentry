import SwiftUI

/// `NativeSwitch`: a system switch whose label is read by VoiceOver but not shown.
struct NativeSwitch: View {
  let label: String
  @Binding var isOn: Bool
  var isDisabled = false

  init(label: String, isOn: Binding<Bool>, isDisabled: Bool = false) {
    self.label = label
    _isOn = isOn
    self.isDisabled = isDisabled
  }

  /// The TS shape, for a value that changes through a callback (like an async setting) rather than a binding.
  init(label: String, value: Bool, isDisabled: Bool = false, onValueChange: @escaping @MainActor (Bool) -> Void) {
    self.init(label: label, isOn: callbackBinding(value, onValueChange), isDisabled: isDisabled)
  }

  var body: some View {
    Toggle(label, isOn: $isOn)
      .labelsHidden()
      .disabled(isDisabled)
  }
}

/// `SwitchRow`: a labelled switch inside a grouped list, below another row (it draws the divider above itself).
struct SwitchRow: View {
  let label: String
  @Binding var isOn: Bool

  init(label: String, isOn: Binding<Bool>) {
    self.label = label
    _isOn = isOn
  }

  init(label: String, value: Bool, onValueChange: @escaping @MainActor (Bool) -> Void) {
    self.init(label: label, isOn: callbackBinding(value, onValueChange))
  }

  var body: some View {
    VStack(spacing: 0) {
      Hairline()
      HStack(spacing: 10) {
        Text(label)
          .appFont(size: 16)
          .foregroundStyle(Colors.secondaryLabel)
        Spacer(minLength: 0)
        NativeSwitch(label: label, isOn: $isOn)
      }
      .frame(minHeight: 46)
      .padding(.trailing, 14)
    }
  }
}

/// SwiftUI sets a control's binding on the main thread, where the callback lives.
private func callbackBinding(_ value: Bool, _ onValueChange: @escaping @MainActor (Bool) -> Void) -> Binding<Bool> {
  Binding(get: { value }, set: { newValue in MainActor.assumeIsolated { onValueChange(newValue) } })
}
