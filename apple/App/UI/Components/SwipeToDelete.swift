import SwiftUI
import UIKit

// ReanimatedSwipeable as transaction-row.tsx configures it: friction 2, rightThreshold 40, no overshoot on the right.
private let actionWidth: CGFloat = 88
private let friction: CGFloat = 2
private let openThreshold: CGFloat = 40
private let dragToss: CGFloat = 0.05
private let settle = Animation.spring(response: 0.3, dampingFraction: 1)

/// A row that swipes left to reveal a red Delete button, which works in any scroll container, not only a `List`.
/// `onDelete` gets a `close` to call when the delete is cancelled. While open, a tap on the row closes it.
struct SwipeToDeleteRow<Content: View>: View {
  let onDelete: (_ close: @escaping @MainActor () -> Void) -> Void
  @ViewBuilder let content: Content

  @State private var offset: CGFloat = 0
  @State private var isOpen = false
  @State private var dragStartOffset: CGFloat = 0

  var body: some View {
    content
      .overlay {
        if isOpen {
          Color.clear
            .contentShape(Rectangle())
            .onTapGesture(perform: close)
            .accessibilityHidden(true)
        }
      }
      .offset(x: offset)
      .background(alignment: .trailing) { deleteButton.offset(x: actionWidth + offset) }
      .clipped()
      .gesture(HorizontalPan(onBegan: dragBegan, onChanged: dragChanged, onEnded: dragEnded))
  }

  private var deleteButton: some View {
    Button {
      onDelete(close)
    } label: {
      Text("Delete")
        .appFont(size: 16, weight: .semibold)
        .foregroundStyle(.white)
        .frame(width: actionWidth)
        .frame(maxHeight: .infinity)
        .background(Colors.destructive)
    }
    .buttonStyle(.plain)
    .accessibilityHidden(!isOpen)
  }

  private func dragBegan() {
    dragStartOffset = isOpen ? -actionWidth : 0
  }

  private func dragChanged(_ translation: CGFloat) {
    offset = min(0, max(-actionWidth, dragStartOffset + translation / friction))
  }

  private func dragEnded(_ translation: CGFloat, _ velocity: CGFloat) {
    let tossed = (translation + dragToss * velocity) / friction
    let opens = isOpen ? tossed < openThreshold : tossed < -openThreshold
    isOpen = opens
    withAnimation(settle) { offset = opens ? -actionWidth : 0 }
  }

  private func close() {
    isOpen = false
    withAnimation(settle) { offset = 0 }
  }
}

/// A UIKit pan that only starts when the finger moves more sideways than up or down, so vertical scrolling still wins.
private struct HorizontalPan: UIGestureRecognizerRepresentable {
  let onBegan: () -> Void
  let onChanged: (_ translation: CGFloat) -> Void
  let onEnded: (_ translation: CGFloat, _ velocity: CGFloat) -> Void

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
      guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
      let velocity = pan.velocity(in: pan.view)
      return abs(velocity.x) > abs(velocity.y)
    }
  }

  func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
    Coordinator()
  }

  func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
    let pan = UIPanGestureRecognizer()
    pan.delegate = context.coordinator
    return pan
  }

  func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
    let translation = recognizer.translation(in: recognizer.view).x
    switch recognizer.state {
    case .began:
      onBegan()
      onChanged(translation)
    case .changed:
      onChanged(translation)
    case .ended, .cancelled:
      onEnded(translation, recognizer.velocity(in: recognizer.view).x)
    default:
      break
    }
  }
}
