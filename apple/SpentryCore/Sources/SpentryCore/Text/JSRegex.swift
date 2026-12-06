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
      return asciiEitherCase(character)
    }.joined()
  }

  /// `caseInsensitive` is JS's `/i` for an ASCII pattern: ICU's flag would also match ſ for s and the Kelvin sign
  /// for k, which JS (without `u`) never does, so each literal letter becomes a two-case class instead.
  /// Letters inside a character class are left as written.
  static func compile(_ pattern: String, caseInsensitive: Bool = false) -> NSRegularExpression {
    // The patterns are constants, so a failure here is a programming error caught by the tests.
    try! NSRegularExpression(pattern: caseInsensitive ? foldingLiteralLetters(pattern) : pattern)
  }

  private static func asciiEitherCase(_ letter: Character) -> String {
    "[\(letter.uppercased())\(letter.lowercased())]"
  }

  private static func foldingLiteralLetters(_ pattern: String) -> String {
    let characters = Array(pattern)
    var folded = ""
    var index = 0
    var isInClass = false
    func copy(_ count: Int) {
      let end = min(index + count, characters.count)
      folded += String(characters[index..<end])
      index = end
    }
    while index < characters.count {
      let character = characters[index]
      let rest = characters[index...]
      if character == "\\" {
        let escaped = rest.dropFirst().first
        copy(escaped == "u" ? 6 : escaped == "x" ? 4 : 2)
      } else if !isInClass, rest.starts(with: "(?<"), rest.dropFirst(3).first?.isLetter == true, let nameEnd = rest.firstIndex(of: ">") {
        copy(nameEnd - index + 1)
      } else if character == "[" && !isInClass || character == "]" && isInClass {
        isInClass.toggle()
        copy(1)
      } else if !isInClass && character.isASCII && character.isLetter {
        folded += asciiEitherCase(character)
        index += 1
      } else {
        copy(1)
      }
    }
    return folded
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
  /// `RegExp.prototype.test`.
  public func matches(_ text: String) -> Bool {
    firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
  }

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
