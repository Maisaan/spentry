import SpentryCore
import SwiftUI
import UIKit

struct CaptureLogScreen: View {
  @Environment(AppSession.self) private var session
  @State private var report: DatabaseQuery<CaptureReport>

  init() {
    let runLog = CaptureRunLog(applicationSupportDirectory: AppServices.shared.directories.applicationSupport)
    _report = State(initialValue: DatabaseQuery { db in
      let runs = try runLog.runs()
      let purchases = try captureLogStart(runs).map { try listSmsPurchasesSince(db, $0) } ?? []
      return buildCaptureReport(runs, purchases)
    })
  }

  var body: some View {
    content
      .navigationTitle("Capture log")
      .navigationBarTitleDisplayMode(.large)
      .task { await report.observe(session.database) }
  }

  @ViewBuilder
  private var content: some View {
    switch report.state {
    case .loading:
      Color.clear
    case .error(let message):
      ScreenMessage("Couldn't load the capture log: \(message)", isError: true)
        .frame(maxHeight: .infinity, alignment: .top)
    case .ready(let report):
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 10) {
          CaptureSummary(report: report)
          ForEach(report.runs) { RunRow(run: $0) }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 40)
      }
    }
  }
}

private let runTimeFormat = englishGBFormatter(date: .medium, time: .medium)
private let logStartFormat = englishGBFormatter(date: .medium, time: .short)

/// `new Intl.DateTimeFormat('en-GB', { dateStyle, timeStyle })`, in the phone's own time zone.
private func englishGBFormatter(date: DateFormatter.Style, time: DateFormatter.Style) -> DateFormatter {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_GB")
  formatter.dateStyle = date
  formatter.timeStyle = time
  return formatter
}

private func formatted(_ formatter: DateFormatter, _ instant: EpochMs) -> String {
  formatter.string(from: date(fromEpochMs: instant))
}

private struct CaptureSummary: View {
  let report: CaptureReport

  var body: some View {
    if let loggingSince = report.loggingSince {
      VStack(alignment: .leading, spacing: 16) {
        IntroText(
          "Every text the Shortcuts automation has handed to Spentry since \(formatted(logStartFormat, loggingSince)). A purchase you pasted in, or logged from its payment password, counts as missed."
        )
        Totals(totals: report.totals)
        GlassButton("Copy log", fullWidth: true, icon: .documentCopy) {
          UIPasteboard.general.string = prettyCaptureReportJSON(report)
        }
        if !report.missed.isEmpty {
          SectionHeading(title: "Missed purchases")
        }
        ForEach(Array(report.missed.enumerated()), id: \.offset) { _, purchase in
          MissedRow(purchase: purchase)
        }
        SectionHeading(title: "Automation runs")
      }
    } else {
      IntroText(
        "The Shortcuts automation hasn't handed Spentry a text since this log was added. Each one will be noted here, with whether the phone was locked and whether Spentry had to be woken for it."
      )
    }
  }
}

private struct IntroText: View {
  let text: String

  init(_ text: String) {
    self.text = text
  }

  var body: some View {
    Text(text)
      .appFont(size: 16, lineHeight: 22)
      .foregroundStyle(Colors.secondaryLabel)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct SectionHeading: View {
  let title: String

  var body: some View {
    Text(title)
      .appFont(size: 20, weight: .semibold)
      .foregroundStyle(Colors.label)
      .padding(.top, 8)
      .accessibilityAddTraits(.isHeader)
  }
}

private struct Totals: View {
  let totals: CaptureReport.Totals

  var body: some View {
    VStack(spacing: 0) {
      TotalRow(label: "Automation runs", value: totals.runs)
      TotalRow(label: "While the phone was locked", value: totals.whileLocked)
      TotalRow(label: "Had to wake Spentry", value: totals.wokeApp)
      TotalRow(label: "Runs with a problem", value: totals.withProblem)
      TotalRow(label: "Missed purchases", value: totals.missed)
    }
    .padding(.leading, 14)
    .background(Colors.groupedFill, in: RoundedRectangle(cornerRadius: 12))
  }
}

private struct TotalRow: View {
  let label: String
  let value: Int

  var body: some View {
    HStack(spacing: 12) {
      Text(label)
        .appFont(size: 16)
        .foregroundStyle(Colors.label)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(String(value))
        .appFont(size: 16)
        .monospacedDigit()
        .foregroundStyle(Colors.secondaryLabel)
    }
    .frame(minHeight: 44)
    .padding(.trailing, 14)
    .accessibilityElement(children: .combine)
  }
}

private struct LogCard<Lines: View>: View {
  let title: String
  @ViewBuilder let lines: Lines

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title)
        .appFont(size: 16, weight: .semibold)
        .foregroundStyle(Colors.label)
      lines
        .appFont(size: 14, lineHeight: 19)
        .foregroundStyle(Colors.secondaryLabel)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(Colors.groupedFill, in: RoundedRectangle(cornerRadius: 12))
    .accessibilityElement(children: .combine)
  }
}

private struct MissedRow: View {
  let purchase: MissedPurchase

  var body: some View {
    let offset = purchase.nearestRunOffsetSeconds
    let loggedBy = purchase.loggedBy == .pasted ? "Pasted in" : "Logged from its password"
    LogCard(title: purchase.merchant) {
      Text(fullDateTime(purchase.occurredAt))
      Text("\(loggedBy) · nearest automation run \(formatDuration(abs(offset))) \(offset < 0 ? "before" : "after")")
    }
  }
}

private struct RunRow: View {
  let run: ReportedRun

  var body: some View {
    let circumstances = [run.deviceWasLocked ? "Phone locked" : nil, run.wokeApp ? "Woke Spentry" : nil].compactMap { $0 }
    LogCard(title: formatted(runTimeFormat, run.startedAt)) {
      Text(run.purchase.map(describeSavedPurchase) ?? "No purchase logged from it")
      if !circumstances.isEmpty {
        Text(circumstances.joined(separator: " · "))
      }
      if let problem = run.problem, !problem.isEmpty {
        Text(problem).foregroundStyle(Colors.destructive)
      }
    }
  }
}

private func describeSavedPurchase(_ purchase: ReportedRun.SavedPurchase) -> String {
  if purchase.secondsAfterPurchase <= 0 { return "\(purchase.merchant) · arrived right away" }
  return "\(purchase.merchant) · arrived \(formatDuration(purchase.secondsAfterPurchase)) after the purchase"
}

private func formatDuration(_ seconds: Int) -> String {
  if seconds < 90 { return "\(seconds) s" }
  if seconds < 90 * 60 { return "\(wholeUnits(seconds, of: 60)) min" }
  if seconds < 48 * 3600 { return "\(wholeUnits(seconds, of: 3600)) h" }
  return "\(wholeUnits(seconds, of: 86_400)) days"
}

private func wholeUnits(_ seconds: Int, of unitSeconds: Int) -> Int {
  Int((Double(seconds) / Double(unitSeconds)).roundedHalfUp())
}
