import ExpoModulesCore
import Vision

public final class TextRecognitionModule: Module {
  public func definition() -> ModuleDefinition {
    Name("TextRecognition")

    // Expo runs async functions off the main thread, so Vision's blocking work doesn't freeze the UI.
    AsyncFunction("recognizeText") { (imageDataUri: String) throws -> [[String: Any]] in
      let base64 = imageDataUri.split(separator: ",", maxSplits: 1).last.map(String.init) ?? imageDataUri
      guard let imageData = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) else {
        throw UnreadableImageException()
      }

      let request = VNRecognizeTextRequest()
      request.recognitionLevel = .accurate
      // Correction "fixes" names and ids into dictionary words.
      request.usesLanguageCorrection = false
      try VNImageRequestHandler(data: imageData).perform([request])

      return (request.results ?? []).compactMap { observation in
        guard let text = observation.topCandidates(1).first?.string else { return nil }
        // Vision measures from the bottom left; the slip parser reads from the top left.
        let box = observation.boundingBox
        return ["text": text, "left": box.minX, "top": 1 - box.maxY, "width": box.width, "height": box.height]
      }
    }
  }
}

internal final class UnreadableImageException: Exception {
  override var reason: String {
    "The pasted image couldn't be read."
  }
}
