import Foundation
import SpentryCore
import Vision

struct UnreadableImageError: LocalizedError {
  var errorDescription: String? { "The pasted image couldn't be read." }
}

/// The lines of text Vision finds in an image, placed from the top left for the slip parser.
func recognizeText(in imageData: Data) async throws -> [RecognizedLine] {
  // Vision's request blocks, so it runs off the main actor.
  try await Task.detached(priority: .userInitiated) {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // Correction "fixes" names and ids into dictionary words.
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(data: imageData).perform([request])

    return (request.results ?? []).compactMap { observation in
      guard let text = observation.topCandidates(1).first?.string else { return nil }
      // Vision measures from the bottom left; the slip parser reads from the top left.
      let box = observation.boundingBox
      return RecognizedLine(
        text: text, left: Double(box.minX), top: Double(1 - box.maxY), width: Double(box.width), height: Double(box.height)
      )
    }
  }.value
}
