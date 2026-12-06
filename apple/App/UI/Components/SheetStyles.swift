import SwiftUI

// src/household/sheet-styles.ts as building blocks for the small form sheets.

extension View {
  /// `sheetStyles.sheet`: the sheet's content padding.
  func sheetPadding() -> some View {
    padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 24)
  }

  /// `sheetStyles.title`
  func sheetTitleStyle() -> some View {
    appFont(size: 17, weight: .semibold).foregroundStyle(Colors.label)
  }

  /// `sheetStyles.label`: a field's name on the left.
  func sheetLabelStyle() -> some View {
    appFont(size: 16).foregroundStyle(Colors.secondaryLabel)
  }

  /// `sheetStyles.value`: a read-only value filling the rest of the field, right-aligned.
  func sheetValueStyle() -> some View {
    appFont(size: 16)
      .foregroundStyle(Colors.label)
      .multilineTextAlignment(.trailing)
      .frame(maxWidth: .infinity, alignment: .trailing)
  }

  /// `sheetStyles.input`: a text field filling the rest of the field, right-aligned.
  func sheetInputStyle() -> some View {
    appFont(size: 16)
      .foregroundStyle(Colors.label)
      .multilineTextAlignment(.trailing)
      .padding(.vertical, 12)
      .frame(maxWidth: .infinity)
  }

  /// `sheetStyles.unit`: a unit after an input, like "%".
  func sheetUnitStyle() -> some View {
    appFont(size: 16).foregroundStyle(Colors.secondaryLabel)
  }
}

/// `sheetStyles.message`: what a sheet shows instead of its form when there is nothing to edit.
struct SheetMessage: View {
  let text: String

  init(_ text: String) {
    self.text = text
  }

  var body: some View {
    Text(text)
      .appFont(size: 15)
      .foregroundStyle(Colors.secondaryLabel)
      .multilineTextAlignment(.center)
      .frame(maxWidth: .infinity)
      .padding(32)
  }
}

/// `sheetStyles.topBar`: a leading button, the title, a trailing button, spread across the top.
struct SheetTopBar<Leading: View, Trailing: View>: View {
  let title: String
  @ViewBuilder let leading: Leading
  @ViewBuilder let trailing: Trailing

  var body: some View {
    HStack(spacing: 0) {
      leading
      Spacer(minLength: 0)
      Text(title).sheetTitleStyle()
      Spacer(minLength: 0)
      trailing
    }
    .frame(minHeight: 32)
  }
}

/// `sheetStyles.group`: rounded fields with a divider above every field but the first.
struct SheetGroup<Fields: View>: View {
  @ViewBuilder let fields: Fields

  var body: some View {
    VStack(spacing: 0) {
      Group(subviews: fields) { subviews in
        ForEach(subviews.indices, id: \.self) { index in
          if index > 0 { Hairline() }
          subviews[index]
        }
      }
    }
    .padding(.leading, 14)
    .background(Colors.groupedFill, in: RoundedRectangle(cornerRadius: 12))
    .padding(.top, 16)
  }
}

/// `sheetStyles.field`: one row of a `SheetGroup`, usually a label then a value or input.
struct SheetField<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    HStack(spacing: 12) { content }
      .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
      .padding(.trailing, 14)
  }
}

/// `sheetStyles.footnote`, red when it reports a problem.
struct SheetFootnote: View {
  let text: String
  var isError = false

  init(_ text: String, isError: Bool = false) {
    self.text = text
    self.isError = isError
  }

  var body: some View {
    Text(text)
      .appFont(size: 13, lineHeight: 18)
      .foregroundStyle(isError ? Colors.destructive : Colors.secondaryLabel)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.top, 8)
      .padding(.horizontal, 4)
  }
}
