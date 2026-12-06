import SpentryCore
import SwiftUI

struct LentSwitchRow: View {
  let transaction: TransactionDetail
  @Environment(AppSession.self) private var session

  var body: some View {
    SwitchRow(label: "Lent", value: transaction.lending != nil, onValueChange: toggle)
  }

  private func toggle(_ isOn: Bool) {
    let id = transaction.id
    if isOn { return change { try markAsLent($0, id) } }
    if (transaction.lending?.repaidMinor ?? 0) == 0 { return change { try unmarkLent($0, id) } }
    showAlert(
      "Turn off Lent?",
      "The repayments logged against it are deleted too.",
      buttons: [
        AlertButton(title: "Cancel", style: .cancel),
        AlertButton(title: "Delete Repayments", style: .destructive) { change { try unmarkLent($0, id) } },
      ]
    )
  }

  private func change(_ write: @escaping @Sendable (SQLiteConnection) throws -> Void) {
    let database = session.database
    Task {
      do {
        try await database.run(write)
      } catch {
        showAlert("Couldn’t change Lent", describeError(error))
      }
    }
  }
}

struct LendingRepayments: View {
  let transaction: TransactionDetail

  @Environment(AppSession.self) private var session
  @Environment(Router.self) private var router
  @State private var repayments = DatabaseQuery<[Repayment]> { _ in [] }

  // The task sits on a stack that is always there: SwiftUI never starts one on a view with nothing in it.
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if let lending = transaction.lending { section(lending) }
    }
    .task(id: transaction.id) {
      let id = transaction.id
      await repayments.observe(session.database) { try listRepayments($0, id) }
    }
  }

  private func section(_ lending: Lending) -> some View {
    let isRepaid = lending.owedMinor == 0
    let progress = min(1, Double(lending.repaidMinor) / Double(transaction.amountMinor))
    return VStack(alignment: .leading, spacing: 0) {
      Text("Paid back".uppercased())
        .appFont(size: 13)
        .foregroundStyle(Colors.secondaryLabel)
        .padding(.top, 20)
        .padding(.bottom, 6)
        .padding(.leading, 18)

      DetailGroup {
        DetailField(spacing: 10) {
          Text(isRepaid ? "Repaid" : "Still owed").appFont(size: 16).foregroundStyle(Colors.secondaryLabel)
          Text(formatAmount(isRepaid ? transaction.amountMinor : lending.owedMinor))
            .appFont(size: 16)
            .monospacedDigit()
            .foregroundStyle(isRepaid ? Colors.success : Colors.warning)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        RepaymentProgress(progress: progress)
        repaymentRows
        if !isRepaid { addRepaymentRow }
      }
    }
  }

  @ViewBuilder
  private var repaymentRows: some View {
    switch repayments.state {
    case .loading:
      EmptyView()
    case .ready(let rows):
      ForEach(rows) { RepaymentRow(repayment: $0) }
    case .error(let message):
      DetailField(hasDivider: true, spacing: 10) {
        Text(message).appFont(size: 16).foregroundStyle(Colors.warning)
      }
    }
  }

  private var addRepaymentRow: some View {
    Button {
      router.present(.addRepayment(lendingId: transaction.id))
    } label: {
      DetailField(hasDivider: true, spacing: 10) {
        IconsaxIcon(name: .addCircle, size: 20, color: Colors.IconHex.tint)
        Text("Add Repayment").appFont(size: 16).foregroundStyle(Colors.tint)
      }
    }
    .buttonStyle(PressDimButtonStyle())
    .accessibilityElement(children: .combine)
  }
}

/// `styles.track` with its `styles.fill`; VoiceOver skips it, since the row above says what's owed.
private struct RepaymentProgress: View {
  let progress: Double

  var body: some View {
    Capsule()
      .fill(Colors.fill)
      .frame(height: 6)
      .overlay(alignment: .leading) {
        GeometryReader { geometry in
          Rectangle().fill(Colors.success).frame(width: geometry.size.width * progress)
        }
      }
      .clipShape(Capsule())
      .padding(.trailing, 14)
      .padding(.bottom, 12)
      .accessibilityHidden(true)
  }
}

private struct RepaymentRow: View {
  let repayment: Repayment
  @Environment(AppSession.self) private var session

  var body: some View {
    let when = dayTitle(String(repayment.repaidAt.prefix(10)), today: maldivesToday(nowMs()))
    let amount = formatAmount(repayment.amountMinor)
    Button {
      confirmDelete(amount: amount)
    } label: {
      DetailField(hasDivider: true, spacing: 10) {
        Text(when).appFont(size: 16).foregroundStyle(Colors.label)
        Text(amount)
          .appFont(size: 16)
          .monospacedDigit()
          .foregroundStyle(Colors.label)
          .frame(maxWidth: .infinity, alignment: .trailing)
      }
    }
    .buttonStyle(PressDimButtonStyle())
    .accessibilityLabel("\(amount) repaid \(when)")
    .accessibilityHint("Deletes this repayment")
  }

  private func confirmDelete(amount: String) {
    let database = session.database
    let id = repayment.id
    showAlert(
      "Delete the \(amount) repayment?",
      nil,
      buttons: [
        AlertButton(title: "Cancel", style: .cancel),
        AlertButton(title: "Delete", style: .destructive) {
          Task {
            do {
              try await database.run { try deleteRepayment($0, id) }
            } catch {
              showAlert("Couldn’t delete the repayment", describeError(error))
            }
          }
        },
      ]
    )
  }
}
