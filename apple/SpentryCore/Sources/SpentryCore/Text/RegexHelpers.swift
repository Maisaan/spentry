import Foundation

extension NSRegularExpression {
  /// `RegExp.prototype.test`.
  public func matches(_ text: String) -> Bool {
    firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
  }

  /// `String.prototype.match` without the `g` flag: the whole match then each group, nil for groups that didn't take part.
  public func groups(in text: String) -> [String?]? {
    guard let match = firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
    return (0..<match.numberOfRanges).map { index in
      let range = match.range(at: index)
      guard range.location != NSNotFound, let swiftRange = Range(range, in: text) else { return nil }
      return String(text[swiftRange])
    }
  }
}
