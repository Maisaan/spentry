import Foundation

// A run this soon after the app's process began means iOS launched Spentry to handle the SMS.
private let appJustLaunchedSeconds: Double = 10

public struct ReportedRun: Equatable, Sendable, Identifiable {
  public struct SavedPurchase: Equatable, Sendable {
    public var merchant: String
    public var secondsAfterPurchase: Int

    public init(merchant: String, secondsAfterPurchase: Int) {
      self.merchant = merchant
      self.secondsAfterPurchase = secondsAfterPurchase
    }
  }

  public var id: String
  public var startedAt: EpochMs
  public var problem: String?
  public var deviceWasLocked: Bool
  public var wokeApp: Bool
  public var purchase: SavedPurchase?

  public init(id: String, startedAt: EpochMs, problem: String?, deviceWasLocked: Bool, wokeApp: Bool, purchase: SavedPurchase?) {
    self.id = id
    self.startedAt = startedAt
    self.problem = problem
    self.deviceWasLocked = deviceWasLocked
    self.wokeApp = wokeApp
    self.purchase = purchase
  }
}

public struct MissedPurchase: Equatable, Sendable {
  public var merchant: String
  public var occurredAt: String
  /// `pasted` or `password`.
  public var loggedBy: SmsPurchase.LoggedBy
  /// Negative when the nearest run came before the purchase.
  public var nearestRunOffsetSeconds: Int

  public init(merchant: String, occurredAt: String, loggedBy: SmsPurchase.LoggedBy, nearestRunOffsetSeconds: Int) {
    self.merchant = merchant
    self.occurredAt = occurredAt
    self.loggedBy = loggedBy
    self.nearestRunOffsetSeconds = nearestRunOffsetSeconds
  }
}

public struct CaptureReport: Equatable, Sendable {
  public struct Totals: Equatable, Sendable {
    public var runs: Int
    public var whileLocked: Int
    public var wokeApp: Int
    public var withProblem: Int
    public var missed: Int

    public init(runs: Int, whileLocked: Int, wokeApp: Int, withProblem: Int, missed: Int) {
      self.runs = runs
      self.whileLocked = whileLocked
      self.wokeApp = wokeApp
      self.withProblem = withProblem
      self.missed = missed
    }
  }

  public var loggingSince: EpochMs?
  public var totals: Totals
  public var missed: [MissedPurchase]
  public var runs: [ReportedRun]

  public init(loggingSince: EpochMs?, totals: Totals, missed: [MissedPurchase], runs: [ReportedRun]) {
    self.loggingSince = loggingSince
    self.totals = totals
    self.missed = missed
    self.runs = runs
  }
}

public func captureLogStart(_ runs: [CaptureRun]) -> EpochMs? {
  runs.map(\.startedAt).min().map { $0 - minuteRoundingMs }
}

public func buildCaptureReport(_ runs: [CaptureRun], _ purchases: [SmsPurchase]) -> CaptureReport {
  let purchaseByReceivedAt = Dictionary(purchases.map { ($0.receivedAt, $0) }, uniquingKeysWith: { _, later in later })
  let reportedRuns = runs.map { reportRun($0, purchaseByReceivedAt) }
    .enumerated()
    .sorted { a, b in a.element.startedAt != b.element.startedAt ? a.element.startedAt > b.element.startedAt : a.offset < b.offset }
    .map(\.element)
  let logStart = captureLogStart(runs)
  let missed = purchases.compactMap { purchase -> MissedPurchase? in
    guard purchase.loggedBy != .automation, let logStart, let purchaseAt = parseInstant(purchase.occurredAt), purchaseAt >= logStart,
      let nearestRunOffset = nearestRunOffsetSeconds(runs, purchaseAt)
    else { return nil }
    return MissedPurchase(
      merchant: purchase.merchant, occurredAt: purchase.occurredAt, loggedBy: purchase.loggedBy, nearestRunOffsetSeconds: nearestRunOffset
    )
  }

  return CaptureReport(
    loggingSince: reportedRuns.last?.startedAt,
    totals: CaptureReport.Totals(
      runs: reportedRuns.count,
      whileLocked: reportedRuns.filter(\.deviceWasLocked).count,
      wokeApp: reportedRuns.filter(\.wokeApp).count,
      withProblem: reportedRuns.filter { $0.problem.map { !$0.isEmpty } ?? false }.count,
      missed: missed.count
    ),
    missed: missed,
    runs: reportedRuns
  )
}

private func reportRun(_ run: CaptureRun, _ purchaseByReceivedAt: [String: SmsPurchase]) -> ReportedRun {
  let purchase = run.inboxReceivedAt.flatMap { purchaseByReceivedAt[utcIsoTimestamp($0)] }
  return ReportedRun(
    id: run.id,
    startedAt: run.startedAt,
    problem: problemWith(run),
    deviceWasLocked: run.deviceWasLocked,
    wokeApp: run.processAgeSeconds.map { $0 < appJustLaunchedSeconds } ?? false,
    purchase: purchase.flatMap { purchase in
      guard purchase.loggedBy == .automation, let purchasedAt = parseInstant(purchase.occurredAt) else { return nil }
      return ReportedRun.SavedPurchase(
        merchant: purchase.merchant, secondsAfterPurchase: wholeSeconds(run.startedAt - purchasedAt)
      )
    }
  )
}

private func problemWith(_ run: CaptureRun) -> String? {
  if run.outcome == .failed { return "Couldn’t save the SMS: \(run.failure ?? "unknown error")" }
  if run.messageLength == 0 { return "The automation passed an empty message" }
  if run.outcome == .started { return "Stopped before the SMS was saved" }
  if run.outcome == .stored { return "Saved the SMS, but was stopped before finishing" }
  return nil
}

private func nearestRunOffsetSeconds(_ runs: [CaptureRun], _ purchaseAt: EpochMs) -> Int? {
  runs.map { $0.startedAt - purchaseAt }.min { abs($0) < abs($1) }.map(wholeSeconds)
}

private func wholeSeconds(_ milliseconds: EpochMs) -> Int {
  Int((Double(milliseconds) / 1000).roundedHalfUp())
}

/// `45 s`, `12 min`, `3 h`, `2 days`: a wait shown in the capture log.
public func durationText(seconds: Int) -> String {
  if seconds < 90 { return "\(seconds) s" }
  if seconds < 90 * 60 { return "\(wholeUnits(seconds, of: 60)) min" }
  if seconds < 48 * 3600 { return "\(wholeUnits(seconds, of: 3600)) h" }
  return "\(wholeUnits(seconds, of: 86_400)) days"
}

private func wholeUnits(_ seconds: Int, of unitSeconds: Int) -> Int {
  Int((Double(seconds) / Double(unitSeconds)).roundedHalfUp())
}
