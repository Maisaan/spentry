import Foundation

@MainActor
func saveSetting(_ write: () throws -> Void) {
  do {
    try write()
  } catch {
    showAlert("Couldn’t save the setting", error.localizedDescription)
  }
}
