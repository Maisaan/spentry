import SwiftUI

// src/household/sheet-styles.ts as building blocks for the small form sheets.

extension View {
  func sheetPadding() -> some View {
    padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 24)
  }

  func sheetTitleStyle() -> some View {
    appFont(size: 17, weight: .semibold).foregroundStyle(Colors.label)
  }

  func sheetLabelStyle() -> some View {
    appFont(size: 16).foregroundStyle(Colors.secondaryLabel)
  }

  func sheetValueStyle() -> some View {
    appFont(size: 16)
      .foregroundStyle(Colors.label)
      .multilineTextAlignment(.trailing)
      .frame(maxWidth: .infinity, alignment: .trailing)
  }

  func sheetInputStyle() -> some View {
    appFont(size: 16)
      .foregroundStyle(Colors.label)
      .multilineTextAlignment(.trailing)
      .padding(.vertical, 12)
      .frame(maxWidth: .infinity)
  }

  func sheetUnitStyle() -> some View {
    appFont(size: 16).foregroundStyle(Colors.secondaryLabel)
  }
}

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

struct SheetField<Content: View>: View {
  @ViewBuilder let content: Content

  var body: some View {
    HStack(spacing: 12) { content }
      .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
      .padding(.trailing, 14)
  }
}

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
