import Foundation
import Testing
@testable import SpentryCore

private func at(_ time: String) -> EpochMs { parseInstant("2026-12-03T\(time)+05:00")! }

private func run(
  _ time: String, outcome: CaptureRun.Outcome = .completed, messageLength: Int = 120, deviceWasLocked: Bool = false,
  processAgeSeconds: Double? = 3600, failure: String? = nil, inboxReceivedAt: EpochMs?? = .none
) -> CaptureRun {
  CaptureRun(
    id: time, startedAt: at(time), messageLength: messageLength, deviceWasLocked: deviceWasLocked, processAgeSeconds: processAgeSeconds,
    outcome: outcome, failure: failure, inboxReceivedAt: inboxReceivedAt ?? at(time)
  )
}

private func purchase(_ merchant: String, _ time: String, _ loggedBy: SmsPurchase.LoggedBy, receivedTime: String? = nil) -> SmsPurchase {
  SmsPurchase(merchant: merchant, occurredAt: "2026-12-03T\(time)+05:00", receivedAt: utcIsoTimestamp(at(receivedTime ?? time)), loggedBy: loggedBy)
}

@Suite struct CaptureReportTests {
  @Test("is empty before the automation has run") func emptyBeforeRuns() {
    #expect(
      buildCaptureReport([], [purchase("FOODCO", "11:00:00", .pasted)])
        == CaptureReport(
          loggingSince: nil, totals: .init(runs: 0, whileLocked: 0, wokeApp: 0, withProblem: 0, missed: 0), missed: [], runs: []
        )
    )
    #expect(captureLogStart([]) == nil)
  }

  @Test("lists runs newest first with the purchase each one saved and how late it came") func listsRunsNewestFirst() {
    let report = buildCaptureReport(
      [run("10:00:25"), run("12:30:09", deviceWasLocked: true, processAgeSeconds: 1.4)],
      [purchase("STOCKMAN", "10:00:21", .automation, receivedTime: "10:00:25")]
    )

    #expect(
      report.runs == [
        ReportedRun(id: "12:30:09", startedAt: at("12:30:09"), problem: nil, deviceWasLocked: true, wokeApp: true, purchase: nil),
        ReportedRun(
          id: "10:00:25", startedAt: at("10:00:25"), problem: nil, deviceWasLocked: false, wokeApp: false,
          purchase: .init(merchant: "STOCKMAN", secondsAfterPurchase: 4)
        ),
      ]
    )
    #expect(report.loggingSince == at("10:00:25"))
    #expect(report.totals == .init(runs: 2, whileLocked: 1, wokeApp: 1, withProblem: 0, missed: 0))
  }

  @Test("rounds how late a purchase arrived to the second, halves up") func roundsHalfSecondsUp() {
    let lateRun = CaptureRun(
      id: "late", startedAt: at("10:00:22") + 500, messageLength: 120, deviceWasLocked: false, processAgeSeconds: 3600,
      outcome: .completed, failure: nil, inboxReceivedAt: at("10:00:25")
    )
    let report = buildCaptureReport([lateRun], [purchase("STOCKMAN", "10:00:20", .automation, receivedTime: "10:00:25")])
    #expect(report.runs.first?.purchase?.secondsAfterPurchase == 3)
  }

  @Test("names what went wrong with a run") func namesProblems() {
    let report = buildCaptureReport(
      [
        run("10:00:00", outcome: .failed, failure: "disk full", inboxReceivedAt: .some(nil)),
        run("10:01:00", messageLength: 0),
        run("10:02:00", outcome: .started, inboxReceivedAt: .some(nil)),
        run("10:03:00", outcome: .stored),
      ],
      []
    )

    #expect(
      report.runs.map(\.problem) == [
        "Saved the SMS, but was stopped before finishing",
        "Stopped before the SMS was saved",
        "The automation passed an empty message",
        "Couldn’t save the SMS: disk full",
      ]
    )
    #expect(report.totals.withProblem == 4)
  }

  @Test("places each missed purchase against the nearest run") func placesMissedPurchases() {
    let report = buildCaptureReport(
      [run("10:00:00"), run("11:14:52"), run("15:00:00")],
      [
        purchase("FOODCO", "11:15:00", .pasted, receivedTime: "18:00:00"),
        purchase("APPLE.COM/BILL", "14:00:00", .password),
        purchase("STOCKMAN", "10:00:00", .automation),
      ]
    )

    #expect(
      report.missed == [
        MissedPurchase(merchant: "FOODCO", occurredAt: "2026-12-03T11:15:00+05:00", loggedBy: .pasted, nearestRunOffsetSeconds: -8),
        MissedPurchase(merchant: "APPLE.COM/BILL", occurredAt: "2026-12-03T14:00:00+05:00", loggedBy: .password, nearestRunOffsetSeconds: 3600),
      ]
    )
    #expect(report.totals.missed == 2)
  }

  @Test("leaves out purchases missed before the log began, allowing for times rounded to the minute") func leavesOutEarlierPurchases() {
    let runs = [run("10:00:40")]
    let report = buildCaptureReport(runs, [purchase("ROUNDED DOWN", "10:00:00", .pasted), purchase("BEFORE THE LOG", "09:00:00", .pasted)])

    #expect(report.missed.map(\.merchant) == ["ROUNDED DOWN"])
    #expect(captureLogStart(runs) == at("09:59:40"))
  }
}
