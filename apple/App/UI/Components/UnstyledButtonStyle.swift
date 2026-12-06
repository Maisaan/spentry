import SwiftUI

/// A plain `Pressable`: no press feedback, and no dimming when disabled.
struct UnstyledButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
  }
}
