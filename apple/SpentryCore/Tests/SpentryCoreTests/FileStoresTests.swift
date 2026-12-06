import Foundation
import Testing
@testable import SpentryCore

private func temporaryFolder() throws -> URL {
  let url = FileManager.default.temporaryDirectory.appendingPathComponent("SpentryCoreTests-\(UUID().uuidString)", isDirectory: true)
  try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  return url
}

private func isExcludedFromBackup(_ folder: URL) throws -> Bool {
  try URL(fileURLWithPath: folder.path, isDirectory: true).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
}

private func includeInBackup(_ folder: URL) throws {
  var url = URL(fileURLWithPath: folder.path, isDirectory: true)
  var values = URLResourceValues()
  values.isExcludedFromBackup = false
  try url.setResourceValues(values)
}

private func jsonFiles(in folder: URL) throws -> [String] {
  try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".json") }.sorted()
}

private func jsonObject(_ file: URL) throws -> NSDictionary {
  try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? NSDictionary)
}

// The types the Expo build's Swift decodes these files with (app-intents/, modules/transfer-notifications/ios/).
private struct OldBankSmsInboxEntry: Codable, Equatable {
  let id: String
  let message: String
  let receivedAtMs: Double
}

private struct OldCaptureRun: Codable, Equatable {
  enum Outcome: String, Codable { case started, stored, completed, failed }
  let id: String
  let startedAtMs: Double
  let messageLength: Int
  let deviceWasLocked: Bool
  let processAgeSeconds: Double?
  var outcome: Outcome = .started
  var failure: String?
  var inboxReceivedAtMs: Double?
}

private struct OldTransferReply: Codable, Equatable {
  enum Action: String, Codable { case log, dismiss }
  var id: String
  let smsMessage: String
  let action: Action
  let text: String?
}

@Suite struct BankSmsInboxStoreTests {
  @Test func appendsListsOldestFirstAndRemoves() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let store = BankSmsInboxStore(applicationSupportDirectory: support)

    let later = try store.append(message: "second", receivedAt: 1_765_000_000_500)
    let earlier = try store.append(message: "first", receivedAt: 1_765_000_000_000)
    #expect(earlier.id.hasPrefix("1765000000000-"))
    #expect(UUID(uuidString: String(earlier.id.dropFirst("1765000000000-".count))) != nil)
    #expect(try store.entries() == [earlier, later])
    #expect(try jsonFiles(in: support.appendingPathComponent("BankSmsInbox")) == [earlier.id + ".json", later.id + ".json"].sorted())

    try store.removeEntry(id: earlier.id)
    try store.removeEntry(id: earlier.id)
    #expect(try store.entries() == [later])
  }

  @Test func writesTheShapeTheExpoBuildReads() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let entry = try BankSmsInboxStore(applicationSupportDirectory: support).append(message: "Transaction from 2207", receivedAt: 1_765_000_000_123)
    let file = support.appendingPathComponent("BankSmsInbox").appendingPathComponent(entry.id + ".json")

    #expect(try jsonObject(file) == ["id": entry.id, "message": "Transaction from 2207", "receivedAtMs": 1_765_000_000_123] as NSDictionary)
    #expect(try JSONDecoder().decode(OldBankSmsInboxEntry.self, from: Data(contentsOf: file))
      == OldBankSmsInboxEntry(id: entry.id, message: "Transaction from 2207", receivedAtMs: 1_765_000_000_123))
  }

  @Test func readsWhatTheExpoBuildWrote() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let folder = support.appendingPathComponent("BankSmsInbox")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let old = OldBankSmsInboxEntry(id: "1765000000123-4F1C6D52-0B7E-4E0B-9C61-2D1B5A1E2F30", message: "hello", receivedAtMs: 1_765_000_000_123)
    try JSONEncoder().encode(old).write(to: folder.appendingPathComponent(old.id + ".json"))

    #expect(try BankSmsInboxStore(applicationSupportDirectory: support).entries()
      == [BankSmsInboxEntry(id: old.id, message: "hello", receivedAt: 1_765_000_000_123)])
  }

  @Test func skipsAnUndecodableFileAndLeavesItInPlace() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let store = BankSmsInboxStore(applicationSupportDirectory: support)
    let entry = try store.append(message: "fine", receivedAt: 1_765_000_000_500)
    let folder = support.appendingPathComponent("BankSmsInbox")
    let broken = folder.appendingPathComponent("1765000000000-broken.json")
    try Data("{\"id\":".utf8).write(to: broken)
    try Data("not an entry".utf8).write(to: folder.appendingPathComponent("notes.txt"))

    #expect(try store.entries() == [entry])
    #expect(FileManager.default.fileExists(atPath: broken.path))
  }

  @Test func keepsTheFolderOutOfBackupsOnEveryAccess() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let store = BankSmsInboxStore(applicationSupportDirectory: support)
    let folder = support.appendingPathComponent("BankSmsInbox")
    _ = try store.entries()
    #expect(try isExcludedFromBackup(folder))

    try includeInBackup(folder)
    #expect(try !isExcludedFromBackup(folder))
    _ = try store.entries()
    #expect(try isExcludedFromBackup(folder))
  }

  @Test func protectsEntriesUntilFirstUnlock() {
    #expect(BankSmsInboxStore.writingProtection == .completeFileProtectionUntilFirstUserAuthentication)
  }
}

@Suite struct CaptureRunLogTests {
  @Test func beginsARunWithTheTrimmedLength() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let log = CaptureRunLog(applicationSupportDirectory: support)

    let run = log.begin(message: "  héllo\n", deviceWasLocked: true, startedAt: 1_765_000_000_000, processAgeSeconds: 2.5)
    #expect(run.id.hasPrefix("1765000000000-"))
    #expect(run == CaptureRun(id: run.id, startedAt: 1_765_000_000_000, messageLength: 5, deviceWasLocked: true, processAgeSeconds: 2.5))
    #expect(try log.runs() == [run])
  }

  @Test func savesTheOutcomeOverTheSameRun() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let log = CaptureRunLog(applicationSupportDirectory: support)
    var run = log.begin(message: "sms", deviceWasLocked: false, startedAt: 1_765_000_000_000, processAgeSeconds: nil)
    run.outcome = .failed
    run.failure = "Couldn't save"
    run.inboxReceivedAt = 1_765_000_000_001
    log.save(run)

    #expect(try log.runs() == [run])
  }

  @Test func keepsTheNewest500Runs() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let log = CaptureRunLog(applicationSupportDirectory: support)
    let firstStart: EpochMs = 1_765_000_000_000
    for offset in 0..<501 {
      log.save(CaptureRun(id: timestampedEntryId(atMs: firstStart + EpochMs(offset)), startedAt: firstStart + EpochMs(offset), messageLength: 1, deviceWasLocked: false, processAgeSeconds: nil))
    }
    let newest = log.begin(message: "sms", deviceWasLocked: false, startedAt: firstStart + 501, processAgeSeconds: nil)

    let runs = try log.runs()
    #expect(runs.count == 500)
    #expect(runs.first?.startedAt == firstStart + 2)
    #expect(runs.last == newest)
  }

  @Test func writesTheShapeTheExpoBuildReads() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let log = CaptureRunLog(applicationSupportDirectory: support)
    let started = log.begin(message: "sms", deviceWasLocked: true, startedAt: 1_765_000_000_000, processAgeSeconds: 0.75)
    var finished = started
    finished.outcome = .completed
    finished.inboxReceivedAt = 1_765_000_000_010
    log.save(finished)
    let file = support.appendingPathComponent("BankSmsCaptureRuns").appendingPathComponent(started.id + ".json")

    #expect(try jsonObject(file) == [
      "id": started.id, "startedAtMs": 1_765_000_000_000, "messageLength": 3, "deviceWasLocked": true,
      "processAgeSeconds": 0.75, "outcome": "completed", "inboxReceivedAtMs": 1_765_000_000_010,
    ] as NSDictionary)
    #expect(try JSONDecoder().decode(OldCaptureRun.self, from: Data(contentsOf: file)) == OldCaptureRun(
      id: started.id, startedAtMs: 1_765_000_000_000, messageLength: 3, deviceWasLocked: true, processAgeSeconds: 0.75,
      outcome: .completed, failure: nil, inboxReceivedAtMs: 1_765_000_000_010
    ))
  }

  @Test func leavesOutUnsetOptionalFields() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let run = CaptureRunLog(applicationSupportDirectory: support).begin(message: "", deviceWasLocked: false, startedAt: 1, processAgeSeconds: nil)
    let file = support.appendingPathComponent("BankSmsCaptureRuns").appendingPathComponent(run.id + ".json")
    #expect(try jsonObject(file) == ["id": run.id, "startedAtMs": 1, "messageLength": 0, "deviceWasLocked": false, "outcome": "started"] as NSDictionary)
  }

  @Test func readsWhatTheExpoBuildWrote() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let folder = support.appendingPathComponent("BankSmsCaptureRuns")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let old = OldCaptureRun(
      id: "1765000000000-4F1C6D52-0B7E-4E0B-9C61-2D1B5A1E2F30", startedAtMs: 1_765_000_000_000, messageLength: 120, deviceWasLocked: true,
      processAgeSeconds: 1.25, outcome: .stored, failure: "The file couldn't be saved.", inboxReceivedAtMs: 1_765_000_000_004
    )
    try JSONEncoder().encode(old).write(to: folder.appendingPathComponent(old.id + ".json"))

    #expect(try CaptureRunLog(applicationSupportDirectory: support).runs() == [CaptureRun(
      id: old.id, startedAt: 1_765_000_000_000, messageLength: 120, deviceWasLocked: true, processAgeSeconds: 1.25,
      outcome: .stored, failure: "The file couldn't be saved.", inboxReceivedAt: 1_765_000_000_004
    )])
  }

  @Test func skipsAnUndecodableFileAndLeavesItInPlace() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let log = CaptureRunLog(applicationSupportDirectory: support)
    let run = log.begin(message: "sms", deviceWasLocked: false, startedAt: 1_765_000_000_500, processAgeSeconds: nil)
    let broken = support.appendingPathComponent("BankSmsCaptureRuns").appendingPathComponent("1765000000000-broken.json")
    try Data("{\"id\":\"x\",\"outcome\":\"lost\"}".utf8).write(to: broken)

    #expect(try log.runs() == [run])
    #expect(FileManager.default.fileExists(atPath: broken.path))
  }

  @Test func keepsTheFolderOutOfBackupsOnEveryAccess() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let log = CaptureRunLog(applicationSupportDirectory: support)
    let folder = support.appendingPathComponent("BankSmsCaptureRuns")
    _ = try log.runs()
    try includeInBackup(folder)
    _ = try log.runs()
    #expect(try isExcludedFromBackup(folder))
  }

  @Test func writesRunsWithoutFileProtection() {
    #expect(CaptureRunLog.writingProtection == .noFileProtection)
    #expect(CaptureRunLog.keptRunCount == 500)
  }

  @Test func measuresThisProcessAge() throws {
    let age = try #require(currentProcessAgeSeconds())
    #expect(age >= 0)
  }
}

@Suite struct TransferReplyStoreTests {
  @Test func appendsListsOldestFirstAndRemoves() throws {
    let container = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: container) }
    let store = TransferReplyStore(appGroupContainer: container)
    let dismiss = TransferReplyEntry(id: "1765000000500-B", smsMessage: "otp 2", action: .dismiss, text: nil)
    let log = TransferReplyEntry(id: "1765000000000-A", smsMessage: "otp 1", action: .log, text: "Ali, 100")
    try store.append(dismiss)
    try store.append(log)

    #expect(try store.entries() == [log, dismiss])
    try store.removeEntry(id: log.id)
    try store.removeEntry(id: log.id)
    #expect(try store.entries() == [dismiss])
  }

  @Test func givesANewReplyATimestampedId() throws {
    let reply = TransferReplyEntry(smsMessage: "otp", action: .dismiss, text: nil)
    let parts = reply.id.split(separator: "-", maxSplits: 1)
    let ms = try #require(EpochMs(parts[0]))
    #expect(abs(ms - roundedNowMs()) < 60_000)
    #expect(UUID(uuidString: String(parts[1])) != nil)
  }

  @Test func writesTheShapeTheExpoBuildReads() throws {
    let container = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: container) }
    let store = TransferReplyStore(appGroupContainer: container)
    let log = TransferReplyEntry(id: "1765000000000-A", smsMessage: "otp 1", action: .log, text: "Ali, 100")
    let dismiss = TransferReplyEntry(id: "1765000000500-B", smsMessage: "otp 2", action: .dismiss, text: nil)
    try store.append(log)
    try store.append(dismiss)
    let folder = container.appendingPathComponent("TransferReplies")

    #expect(try jsonObject(folder.appendingPathComponent("1765000000000-A.json"))
      == ["id": "1765000000000-A", "smsMessage": "otp 1", "action": "log", "text": "Ali, 100"] as NSDictionary)
    #expect(try jsonObject(folder.appendingPathComponent("1765000000500-B.json"))
      == ["id": "1765000000500-B", "smsMessage": "otp 2", "action": "dismiss"] as NSDictionary)
    #expect(try JSONDecoder().decode(OldTransferReply.self, from: Data(contentsOf: folder.appendingPathComponent("1765000000000-A.json")))
      == OldTransferReply(id: "1765000000000-A", smsMessage: "otp 1", action: .log, text: "Ali, 100"))
  }

  @Test func readsWhatTheOldExtensionWrote() throws {
    let container = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: container) }
    let folder = container.appendingPathComponent("TransferReplies")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let written: [String: String] = ["id": "1765000000000-A", "smsMessage": "otp", "action": "log", "text": "Ali, 100"]
    try JSONSerialization.data(withJSONObject: written).write(to: folder.appendingPathComponent("1765000000000-A.json"))

    #expect(try TransferReplyStore(appGroupContainer: container).entries()
      == [TransferReplyEntry(id: "1765000000000-A", smsMessage: "otp", action: .log, text: "Ali, 100")])
  }

  @Test func skipsAnUndecodableFileAndLeavesItInPlace() throws {
    let container = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: container) }
    let store = TransferReplyStore(appGroupContainer: container)
    let reply = TransferReplyEntry(id: "1765000000500-B", smsMessage: "otp", action: .dismiss, text: nil)
    try store.append(reply)
    let broken = container.appendingPathComponent("TransferReplies").appendingPathComponent("1765000000000-A.json")
    try Data("{\"id\":\"1765000000000-A\",\"smsMessage\":\"otp\",\"action\":\"ignore\"}".utf8).write(to: broken)

    #expect(try store.entries() == [reply])
    #expect(FileManager.default.fileExists(atPath: broken.path))
  }

  @Test func keepsTheFolderOutOfBackupsOnEveryAccess() throws {
    let container = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: container) }
    let store = TransferReplyStore(appGroupContainer: container)
    let folder = container.appendingPathComponent("TransferReplies")
    _ = try store.entries()
    try includeInBackup(folder)
    _ = try store.entries()
    #expect(try isExcludedFromBackup(folder))
  }

  @Test func failsWithoutTheAppGroupContainer() {
    let store = TransferReplyStore(appGroupContainer: nil)
    #expect(throws: CocoaError(.fileNoSuchFile)) { try store.entries() }
    #expect(throws: CocoaError(.fileNoSuchFile)) { try store.append(TransferReplyEntry(smsMessage: "otp", action: .dismiss, text: nil)) }
  }

  @Test func protectsRepliesUntilFirstUnlock() {
    #expect(TransferReplyStore.writingProtection == .completeFileProtectionUntilFirstUserAuthentication)
    #expect(TransferReplyStore.appGroup == "group.com.maisaan.spentry")
  }
}

@Suite struct JsonFileFolderTests {
  @Test func readsOneEntryByIdAndRemovesAll() throws {
    let support = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: support) }
    let folder = JsonFileFolder<[String: Int]>(name: "HouseholdSync", in: support)
    #expect(try folder.entry(id: "config") == nil)
    try folder.write(["revision": 3], id: "config", protection: .completeFileProtectionUntilFirstUserAuthentication)
    #expect(try folder.entry(id: "config") == ["revision": 3])
    try folder.removeAll()
    #expect(try folder.files().isEmpty)
  }
}
