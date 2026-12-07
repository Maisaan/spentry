import Foundation

// Stored SMS bodies were trimmed of exactly this set and new bodies are deduped against them, so it must not drift:
// unlike `.whitespacesAndNewlines` it trims U+FEFF and keeps U+0085.
private let smsWhitespace = CharacterSet(charactersIn: "\t\n\u{0B}\u{0C}\r \u{A0}\u{1680}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}")
  .union(CharacterSet(charactersIn: "\u{2000}"..."\u{200A}"))

extension StringProtocol {
  func trimmingSmsWhitespace() -> String {
    trimmingCharacters(in: smsWhitespace)
  }
}
