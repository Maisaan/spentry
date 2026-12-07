import SwiftUI

/// A row whose background switches to `pressed` while a finger is down.
struct PressHighlightButtonStyle: ButtonStyle {
  var normal: Color = .clear
  let pressed: Color

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .contentShape(Rectangle())
      .background(configuration.isPressed ? pressed : normal)
  }
}

struct PressDimButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .contentShape(Rectangle())
      .opacity(configuration.isPressed ? 0.6 : 1)
  }
}
