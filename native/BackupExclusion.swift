internal import ExpoModulesCore
import Foundation

final class BackupExclusion: Module {
  public func definition() -> ExpoModulesCore.ModuleDefinition {
    Name("BackupExclusion")

    AsyncFunction("excludeDirectoryFromBackup") { (path: String) throws in
      var directory = URL(fileURLWithPath: path, isDirectory: true)
      try directory.excludeFromBackup()
    }
  }
}
