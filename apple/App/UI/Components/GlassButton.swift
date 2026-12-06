import SwiftUI

/// `GlassButton`: a Liquid Glass button, prominent (tinted) or plain, optionally full width with an icon.
struct GlassButton: View {
  enum Size {
    case small, regular, large

    var controlSize: ControlSize {
      switch self {
      case .small: .small
      case .regular: .regular
      case .large: .large
      }
    }
  }

  let label: String
  var role: ButtonRole?
  var prominent = false
  var fullWidth = false
  var size: Size
  var isDisabled = false
  var icon: IconsaxSymbol?
  let action: () -> Void

  init(
    _ label: String,
    role: ButtonRole? = nil,
    prominent: Bool = false,
    fullWidth: Bool = false,
    size: Size? = nil,
    isDisabled: Bool = false,
    icon: IconsaxSymbol? = nil,
    action: @escaping () -> Void
  ) {
    self.label = label
    self.role = role
    self.prominent = prominent
    self.fullWidth = fullWidth
    self.size = size ?? (fullWidth ? .large : .regular)
    self.isDisabled = isDisabled
    self.icon = icon
    self.action = action
  }

  var body: some View {
    Button(role: role, action: action) {
      Group {
        if let icon {
          // Expo's @expo/ui Label drew its slotted icon a size up from the label text.
          Label { Text(label) } icon: { Image(icon).imageScale(.large) }
        } else {
          Text(label)
        }
      }
      .frame(maxWidth: fullWidth ? .infinity : nil)
    }
    .glassStyle(prominent: prominent)
    .controlSize(size.controlSize)
    .disabled(isDisabled)
    .destructiveTint(role == .destructive)
  }
}

private extension View {
  @ViewBuilder
  func glassStyle(prominent: Bool) -> some View {
    if prominent {
      buttonStyle(.glassProminent)
    } else {
      buttonStyle(.glass)
    }
  }

  @ViewBuilder
  func destructiveTint(_ isDestructive: Bool) -> some View {
    if isDestructive {
      tint(.red)
    } else {
      self
    }
  }
}
