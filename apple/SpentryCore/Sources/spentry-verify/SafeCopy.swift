import CryptoKit
import Foundation
import SpentryCore

let sidecarSuffixes = ["-wal", "-shm", "-journal"]

/// A temp folder for one command, removed when the command ends.
final class WorkFolder {
  let url: URL

  init(parent: URL?) throws {
    let base = parent ?? FileManager.default.temporaryDirectory
    url = base.appendingPathComponent("spentry-verify-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }

  func folder(_ name: String) throws -> URL {
    let folder = url.appendingPathComponent(name, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  func remove() {
    try? FileManager.default.removeItem(at: url)
  }
}

/// SHA-256 of the input file and each sidecar beside it, to prove a command left them byte-for-byte alone.
struct InputFiles: Equatable {
  let digests: [String: String]

  init(_ path: String) throws {
    var digests: [String: String] = [:]
    for suffix in [""] + sidecarSuffixes {
      let file = path + suffix
      guard FileManager.default.fileExists(atPath: file) else { continue }
      digests[(file as NSString).lastPathComponent] = try sha256Hex(ofFile: file)
    }
    guard digests[(path as NSString).lastPathComponent] != nil else { throw VerifyError("No database at \(path).") }
    self.digests = digests
  }

  var json: JSONValue { .object(digests.mapValues(JSONValue.string)) }
}

func sha256Hex(ofFile path: String) throws -> String {
  let data = try Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe)
  return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

/// Copies `input` to `<destination>/<name>` without ever opening the input itself: the file and its WAL sidecars are
/// cloned together into a scratch folder (reading them changes nothing), the clone is opened, and SQLite's backup API
/// writes the consistent copy, folding in whatever the WAL still held.
func safeCopy(_ input: String, to destination: URL, name: String = databaseFileName, work: WorkFolder) throws -> URL {
  let clone = try work.folder("clone-\(UUID().uuidString)")
  defer { try? FileManager.default.removeItem(at: clone) }
  let inputName = (input as NSString).lastPathComponent
  for suffix in [""] + sidecarSuffixes where FileManager.default.fileExists(atPath: input + suffix) {
    try FileManager.default.copyItem(
      at: URL(fileURLWithPath: input + suffix), to: clone.appendingPathComponent(inputName + suffix)
    )
  }
  let copy = destination.appendingPathComponent(name)
  let source = try SQLiteConnection(path: clone.appendingPathComponent(inputName).path)
  defer { source.close() }
  try source.backup(to: copy.path)
  return copy
}

struct VerifyError: LocalizedError, CustomStringConvertible {
  let description: String
  init(_ description: String) { self.description = description }

  var errorDescription: String? { description }
}

/// The first 100 bytes of the file: bytes 18 and 19 are 2 for a WAL-mode database.
func headerJournalMode(_ path: String) throws -> String {
  guard let handle = FileHandle(forReadingAtPath: path) else { throw VerifyError("Can't read \(path).") }
  defer { try? handle.close() }
  let header = try handle.read(upToCount: 100) ?? Data()
  guard header.count == 100, header.starts(with: Array("SQLite format 3\u{0}".utf8)) else { return "not-a-database" }
  return header[18] == 2 && header[19] == 2 ? "wal" : "rollback"
}
