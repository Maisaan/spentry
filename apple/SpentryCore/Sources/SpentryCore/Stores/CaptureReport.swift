import Foundation

// A run this soon after the app's process began means iOS launched Spentry to handle the SMS.
private let APP_JUST_LAUNCHED_SECONDS: Double = 10
// MIB states purchase times to the minute, so a purchase can read up to a minute before its SMS.
private let CAPTURE_PURCHASE_TIME_ROUNDING_MS: EpochMs = 60_000

/// Second counts are JS numbers: NaN when a purchase time can't be read, as in the TS report.
public struct ReportedRun: Equatable, Sendable, Identifiable {
  public struct SavedPurchase: Equatable, Sendable {
    public var merchant: String
    public var secondsAfterPurchase: Double

    public init(merchant: String, secondsAfterPurchase: Double) {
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
  public var nearestRunOffsetSeconds: Double

  public init(merchant: String, occurredAt: String, loggedBy: SmsPurchase.LoggedBy, nearestRunOffsetSeconds: Double) {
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
  runs.map(\.startedAt).min().map { $0 - CAPTURE_PURCHASE_TIME_ROUNDING_MS }
}

public func buildCaptureReport(_ runs: [CaptureRun], _ purchases: [SmsPurchase]) -> CaptureReport {
  let purchaseByReceivedAt = Dictionary(purchases.map { ($0.receivedAt, $0) }, uniquingKeysWith: { _, later in later })
  let reportedRuns = runs.map { reportRun($0, purchaseByReceivedAt) }
    .enumerated()
    .sorted { a, b in a.element.startedAt != b.element.startedAt ? a.element.startedAt > b.element.startedAt : a.offset < b.offset }
    .map(\.element)
  let logStart = captureLogStart(runs)
  let missed = purchases.flatMap { purchase -> [MissedPurchase] in
    let purchaseAt = jsDateParse(purchase.occurredAt)
    guard purchase.loggedBy != .automation, let logStart, !(purchaseAt < Double(logStart)) else { return [] }
    return [
      MissedPurchase(
        merchant: purchase.merchant,
        occurredAt: purchase.occurredAt,
        loggedBy: purchase.loggedBy,
        nearestRunOffsetSeconds: nearestRunOffsetSeconds(runs, purchaseAt)
      )
    ]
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

/// `Date.parse`, with NaN where JS gives NaN.
private func jsDateParse(_ text: String) -> Double {
  parseInstant(text).map(Double.init) ?? .nan
}

private func reportRun(_ run: CaptureRun, _ purchaseByReceivedAt: [String: SmsPurchase]) -> ReportedRun {
  let purchase = run.inboxReceivedAt.flatMap { purchaseByReceivedAt[isoString($0)] }
  return ReportedRun(
    id: run.id,
    startedAt: run.startedAt,
    problem: problemWith(run),
    deviceWasLocked: run.deviceWasLocked,
    wokeApp: run.processAgeSeconds.map { $0 < APP_JUST_LAUNCHED_SECONDS } ?? false,
    purchase: purchase.flatMap { purchase in
      guard purchase.loggedBy == .automation else { return nil }
      return ReportedRun.SavedPurchase(
        merchant: purchase.merchant,
        secondsAfterPurchase: jsRound((Double(run.startedAt) - jsDateParse(purchase.occurredAt)) / 1000)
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

private func nearestRunOffsetSeconds(_ runs: [CaptureRun], _ purchaseAt: Double) -> Double {
  let offsets = runs.map { Double($0.startedAt) - purchaseAt }
  let nearest = offsets.dropFirst().reduce(offsets[0]) { closest, offset in abs(offset) < abs(closest) ? offset : closest }
  return jsRound(nearest / 1000)
}
