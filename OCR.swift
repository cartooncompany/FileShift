import Foundation
import Vision

struct Line: Encodable {
  let text: String
  let x, y, w, h: Double
}
do {
  let request = VNRecognizeTextRequest()
  request.recognitionLevel = .accurate
  request.recognitionLanguages = ["ko-KR", "en-US"]
  try VNImageRequestHandler(url: URL(fileURLWithPath: CommandLine.arguments[1])).perform([request])
  let lines = (request.results ?? []).compactMap { result -> Line? in
    guard let text = result.topCandidates(1).first?.string else { return nil }
    let box = result.boundingBox
    return Line(text: text, x: box.minX, y: 1 - box.maxY, w: box.width, h: box.height)
  }
  FileHandle.standardOutput.write(try JSONEncoder().encode(lines))
} catch {
  FileHandle.standardError.write(Data(error.localizedDescription.utf8))
  exit(1)
}
