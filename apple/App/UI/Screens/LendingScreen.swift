import SpentryCore
import SwiftUI

struct LendingScreen: View {
  @Environment(AppSession.self) private var session
  @State private var lendings = DatabaseQuery { try listTransactions($0, TransactionFilter(onlyLending: true)) }

  var body: some View {
    content
      .navigationTitle("Lending")
      .navigationBarTitleDisplayMode(.large)
      .task { await lendings.observe(session.database) }
  }

  @ViewBuilder
  private var content: some View {
    switch lendings.state {
    case .loading:
      Color.clear
    case .error(let message):
      ScreenMessage("Couldn't load lending: \(message)", isError: true)
        .frame(maxHeight: .infinity, alignment: .top)
    case .ready(let transactions):
      LendingList(transactions: transactions)
    }
  }
}

private struct LendingList: View {
  let transactions: [StoredTransaction]

  private var conversion: ConversionSettings { .shared }

  var body: some View {
    let owed = transactions.filter { ($0.lending?.owedMinor ?? 0) > 0 }
    let repaid = transactions.filter { $0.lending?.owedMinor == 0 }
    let homeOwed = homeCurrencyTotal(
      owed.map { CurrencyTotal(currency: $0.currency, amountMinor: $0.lending?.owedMinor ?? 0) },
      rates: conversion.rates
    )
    let today = maldivesToday(nowMs())
    let sections = [("Owed", owed), ("Repaid", repaid)].filter { !$0.1.isEmpty }

    ScrollView {
      LazyVStack(spacing: 0) {
        OwedSummary(homeOwedMinor: homeOwed)
        if sections.isEmpty {
          ScreenMessage("Nothing lent yet. Open a transaction and turn on Lent to track it here.")
        }
        ForEach(sections, id: \.0) { title, rows in
          ListSectionTitle(title: title)
          ForEach(Array(rows.enumerated()), id: \.element.id) { index, transaction in
            if index > 0 { RowSeparator() }
            TransactionRow(transaction: transaction, detail: lendingProgress(transaction, today: today))
          }
        }
      }
      .padding(.bottom, 24)
    }
  }
}

private struct OwedSummary: View {
  let homeOwedMinor: Int

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 0) {
        Text("\(homeCurrency) ")
          .appFont(size: 18, weight: .medium)
          .foregroundStyle(Colors.secondaryLabel)
        Text(formatAmount(homeOwedMinor))
          .appFont(size: 32, weight: .semibold)
          .tracking(-0.6)
          .monospacedDigit()
          .foregroundStyle(Colors.label)
      }
      .accessibilityElement(children: .combine)
      Text("owed back")
        .appFont(size: 15)
        .foregroundStyle(Colors.secondaryLabel)
        .padding(.top, 2)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 20)
    .padding(.top, 4)
  }
}

private func lendingProgress(_ transaction: StoredTransaction, today: LocalDate) -> String {
  let lentOn = dayTitle(String(transaction.occurredAt.prefix(10)), today: today)
  guard let lending = transaction.lending, lending.repaidMinor != 0 else { return "\(lentOn) · nothing back yet" }
  if lending.owedMinor == 0, let lastRepaidAt = lending.lastRepaidAt, !lastRepaidAt.isEmpty {
    let repaidOn = dayTitle(String(lastRepaidAt.prefix(10)), today: today)
    let isRelative = repaidOn == "Today" || repaidOn == "Yesterday"
    return "\(lentOn) · repaid \(isRelative ? repaidOn.lowercased() : repaidOn)"
  }
  return "\(lentOn) · \(formatAmount(lending.repaidMinor)) of \(formatAmount(transaction.amountMinor)) back"
}
