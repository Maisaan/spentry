import SwiftUI

private let tileSize: CGFloat = 29
private let rowInset: CGFloat = 14

/// `SettingsSection`: an uppercase title, a rounded group of rows with dividers between them, and an optional footer.
struct SettingsSection<Rows: View>: View {
  var title: String?
  var footer: String?
  var isFooterError = false
  @ViewBuilder let rows: Rows

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if let title {
        Text(title.uppercased())
          .appFont(size: 13)
          .foregroundStyle(Colors.secondaryLabel)
          .padding(.leading, rowInset + 4)
          .padding(.bottom, 7)
      }
      VStack(spacing: 0) {
        Group(subviews: rows) { subviews in
          ForEach(subviews.indices, id: \.self) { index in
            if index > 0 {
              Hairline().padding(.leading, rowInset + tileSize + 12)
            }
            subviews[index]
          }
        }
      }
      .background(Colors.groupedFill)
      .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
      if let footer {
        Text(footer)
          .appFont(size: 13, lineHeight: 18)
          .foregroundStyle(isFooterError ? Colors.destructive : Colors.secondaryLabel)
          .padding(.top, 7)
          .padding(.horizontal, rowInset + 4)
      }
    }
    .padding(.bottom, 32)
  }
}

/// `SettingsRow`. With `onPress` and no `role` it is a navigation row with a chevron; `control` sits after the label.
struct SettingsRow<Control: View>: View {
  enum TileColor {
    case green, blue, teal, gray

    var color: Color {
      switch self {
      case .green: Color(uiColor: .systemGreen)
      case .blue: Color(uiColor: .systemBlue)
      case .teal: Color(uiColor: .systemTeal)
      case .gray: Color(uiColor: .systemGray)
      }
    }
  }

  enum Role {
    case action, destructive
  }

  let label: String
  var icon: IconsaxIconName?
  var iconColor: TileColor = .gray
  var value: String?
  var isDisabled = false
  var role: Role?
  var onPress: (() -> Void)?
  @ViewBuilder let control: Control

  init(
    _ label: String,
    icon: IconsaxIconName? = nil,
    iconColor: TileColor = .gray,
    value: String? = nil,
    isDisabled: Bool = false,
    role: Role? = nil,
    onPress: (() -> Void)? = nil,
    @ViewBuilder control: () -> Control
  ) {
    self.label = label
    self.icon = icon
    self.iconColor = iconColor
    self.value = value
    self.isDisabled = isDisabled
    self.role = role
    self.onPress = onPress
    self.control = control()
  }

  var body: some View {
    if let onPress {
      Button(action: onPress) { content }
        .buttonStyle(PressHighlightButtonStyle(pressed: Colors.fill))
        .disabled(isDisabled)
    } else {
      content
    }
  }

  private var isNavigation: Bool { onPress != nil && role == nil }

  private var content: some View {
    HStack(spacing: 12) {
      if let icon {
        IconsaxIcon(name: icon, size: 20, color: iconColor.color)
          .frame(width: tileSize, height: tileSize)
          .background(iconColor.color.opacity(0.16))
          .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
      }
      Text(label)
        .appFont(size: 17)
        .foregroundStyle(role == .destructive ? Colors.destructive : Colors.label)
        .opacity(isDisabled ? 0.4 : 1)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
      control
      if let value {
        Text(value)
          .appFont(size: 17)
          .foregroundStyle(Colors.secondaryLabel)
          .lineLimit(1)
          .layoutPriority(1)
      }
      if isNavigation {
        Chevron()
      }
    }
    .frame(minHeight: 52)
    .padding(.horizontal, rowInset)
  }
}

extension SettingsRow where Control == EmptyView {
  init(
    _ label: String,
    icon: IconsaxIconName? = nil,
    iconColor: TileColor = .gray,
    value: String? = nil,
    isDisabled: Bool = false,
    role: Role? = nil,
    onPress: (() -> Void)? = nil
  ) {
    self.init(label, icon: icon, iconColor: iconColor, value: value, isDisabled: isDisabled, role: role, onPress: onPress) {
      EmptyView()
    }
  }
}
