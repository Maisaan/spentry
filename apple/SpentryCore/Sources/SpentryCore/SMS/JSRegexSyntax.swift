import Foundation

// ICU's \s, \b, `.` and case-insensitive matching are Unicode-aware; JS's (without the u flag) are not.
// These fragments spell out the JS meaning so ported patterns match exactly what the TS ones match.
enum JSRegex {
  static let spaceCharacters = #"\t\n\u000B\f\r \u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF"#
  static let space = "[\(spaceCharacters)]"
  static let nonSpace = "[^\(spaceCharacters)]"
  static let anyButLineTerminator = #"[^\n\r\u2028\u2029]"#
  static let wordBoundary = #"(?:(?<![A-Za-z0-9_])(?=[A-Za-z0-9_])|(?<=[A-Za-z0-9_])(?![A-Za-z0-9_]))"#

  /// A literal phrase matched like a JS `/phrase/i` regex: ASCII letters in either case, nothing else folded.
  static func caseInsensitive(_ phrase: String) -> String {
    phrase.map { character in
      guard character.isASCII, character.isLetter else { return NSRegularExpression.escapedPattern(for: String(character)) }
      return "[\(character.uppercased())\(character.lowercased())]"
    }.joined()
  }

  static func compile(_ pattern: String) -> NSRegularExpression {
    // The patterns are constants, so a failure here is a programming error caught by the tests.
    try! NSRegularExpression(pattern: pattern)
  }
}

struct RegexMatch {
  let text: String
  let result: NSTextCheckingResult

  subscript(index: Int) -> String? { substring(result.range(at: index)) }
  subscript(name: String) -> String? { substring(result.range(withName: name)) }

  private func substring(_ range: NSRange) -> String? {
    guard range.location != NSNotFound, let swiftRange = Range(range, in: text) else { return nil }
    return String(text[swiftRange])
  }
}

extension NSRegularExpression {
  func firstMatch(in text: String) -> RegexMatch? {
    firstMatch(in: text, range: NSRange(text.startIndex..., in: text)).map { RegexMatch(text: text, result: $0) }
  }

  /// `String.prototype.replace` with this regex: every match when `all` (the `g` flag), otherwise the first.
  func replacing(in text: String, all: Bool, with replacement: String = "") -> String {
    let wholeText = NSRange(text.startIndex..., in: text)
    if all {
      return stringByReplacingMatches(in: text, range: wholeText, withTemplate: NSRegularExpression.escapedTemplate(for: replacement))
    }
    guard let match = firstMatch(in: text, range: wholeText), let matchRange = Range(match.range, in: text) else { return text }
    return text.replacingCharacters(in: matchRange, with: replacement)
  }

  /// `String.prototype.split` with this regex, for patterns that never match the empty string.
  func split(_ text: String) -> [String] {
    var pieces: [String] = []
    var pieceStart = text.startIndex
    for match in matches(in: text, range: NSRange(text.startIndex..., in: text)) {
      let matchRange = Range(match.range, in: text)!
      pieces.append(String(text[pieceStart..<matchRange.lowerBound]))
      pieceStart = matchRange.upperBound
    }
    pieces.append(String(text[pieceStart...]))
    return pieces
  }
}
