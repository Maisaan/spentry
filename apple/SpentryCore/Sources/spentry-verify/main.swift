import Foundation
import SpentryCore

let usage = """
  Usage: spentry-verify <command> <db> [--now <ISO instant>] [--out <file>] [--work-dir <dir>]

  Every command works on a copy made with SQLite's backup API; the input and its -wal/-shm are never opened.
    fingerprint <db>         integrity, foreign keys, user_version, journal mode, per-table row counts and SHA-256
    launch <db>              runs the app's bootstrap (openAppDatabase) on a copy and reports every row it changed
    parity <db>              parses every stored SMS with the Swift parsers and compares with what is stored
    dump <db> --now <ISO>    golden JSON of what the Swift stores show; diff with src/db/golden-dump.verify.ts
    make-fixture <out.db>    writes a synthetic schema-v11 database through the Swift stores
  Exit status: 0 pass, 1 a check failed, 2 usage or runtime error.
  """

struct Options {
  var command = ""
  var path = ""
  var now: EpochMs?
  var out: String?
  var workDir: URL?
}

func parseOptions(_ arguments: [String]) throws -> Options {
  var options = Options()
  var positional: [String] = []
  var index = 0
  func value(after flag: String) throws -> String {
    index += 1
    guard index < arguments.count else { throw SpentryError("\(flag) needs a value.") }
    return arguments[index]
  }
  while index < arguments.count {
    let argument = arguments[index]
    switch argument {
    case "--now":
      let text = try value(after: argument)
      guard let now = parseInstant(text) else { throw SpentryError("--now must be an ISO instant, like 2026-12-07T06:00:00Z.") }
      options.now = now
    case "--out": options.out = try value(after: argument)
    case "--work-dir": options.workDir = URL(fileURLWithPath: try value(after: argument), isDirectory: true)
    default: positional.append(argument)
    }
    index += 1
  }
  guard positional.count == 2 else { throw SpentryError(usage) }
  options.command = positional[0]
  options.path = (positional[1] as NSString).expandingTildeInPath
  return options
}

func emit(_ json: JSONValue, to out: String?) throws {
  let text = json.printed()
  if let out {
    try text.write(toFile: out, atomically: true, encoding: .utf8)
  } else {
    FileHandle.standardOutput.write(Data(text.utf8))
  }
}

/// Runs `body` on a backup-API copy of the input, then proves the input files are byte-for-byte unchanged.
func withInputCopy(_ options: Options, _ body: (WorkFolder) throws -> (JSONValue, Bool)) throws -> Bool {
  let path = options.path
  let filesBefore = try InputFiles(path)
  let inputJournal = try headerJournalMode(path)
  let work = try WorkFolder(parent: options.workDir)
  defer { work.remove() }
  let (result, passed) = try body(work)
  let filesAfter = try InputFiles(path)
  let inputUnchanged = filesBefore == filesAfter
  try emit(
    .object([
      "command": .string(options.command),
      "input": .object([
        "path": .string(path),
        "headerJournalMode": .string(inputJournal),
        "sha256": filesBefore.json,
        "unchanged": .bool(inputUnchanged),
      ]),
      "result": result,
    ]),
    to: options.out
  )
  return passed && inputUnchanged
}

func run(_ options: Options) throws -> Bool {
  switch options.command {
  case "fingerprint":
    return try withInputCopy(options) { work in
      let copy = try safeCopy(options.path, to: try work.folder("copy"), work: work)
      let result = try fingerprint(copy.path)
      return (result.json, result.isHealthy)
    }
  case "launch":
    return try withInputCopy(options) { work in
      let report = try launch(options.path, work: work)
      return (report.json, report.passed)
    }
  case "parity":
    return try withInputCopy(options) { work in
      let copy = try safeCopy(options.path, to: try work.folder("copy"), work: work)
      let db = try SQLiteConnection(path: copy.path)
      defer { db.close() }
      let report = try parity(db)
      return (report.json, report.mismatchCount == 0)
    }
  case "dump":
    guard let now = options.now else { throw SpentryError("dump needs --now <ISO instant> so its output is deterministic.") }
    let filesBefore = try InputFiles(options.path)
    let work = try WorkFolder(parent: options.workDir)
    defer { work.remove() }
    let copy = try safeCopy(options.path, to: try work.folder("copy"), work: work)
    let db = try SQLiteConnection(path: copy.path)
    defer { db.close() }
    // The dump is only what the stores show, so the TS dump can print exactly the same text.
    try emit(try goldenDump(db, now: now), to: options.out)
    guard try InputFiles(options.path) == filesBefore else { throw SpentryError("The input files changed during the dump.") }
    return true
  case "make-fixture":
    try makeFixture(at: options.path, workDir: options.workDir)
    FileHandle.standardError.write(Data("Wrote \(options.path)\n".utf8))
    return true
  default:
    throw SpentryError(usage)
  }
}

do {
  let options = try parseOptions(Array(CommandLine.arguments.dropFirst()))
  exit(try run(options) ? 0 : 1)
} catch {
  FileHandle.standardError.write(Data("spentry-verify: \(describeError(error))\n".utf8))
  exit(2)
}
