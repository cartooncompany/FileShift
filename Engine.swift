import AppKit
import PDFKit
import UniformTypeIdentifiers

struct Failure: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

let fm = FileManager.default
let ff = ["/opt/homebrew/bin/", "/usr/local/bin/"].first {
  fm.isExecutableFile(atPath: $0 + "ffmpeg") && fm.isExecutableFile(atPath: $0 + "ffprobe")
}

@discardableResult
func run(_ path: String, _ args: [String], input: Data? = nil) throws -> Data {
  let task = Process()
  let pipe = Pipe()
  task.executableURL = URL(fileURLWithPath: path)
  task.arguments = args
  task.standardOutput = pipe
  let stdin = Pipe()
  if input != nil { task.standardInput = stdin }
  try task.run()
  if let input {
    try stdin.fileHandleForWriting.write(contentsOf: input)
    try stdin.fileHandleForWriting.close()
  }
  let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
  task.waitUntilExit()
  guard task.terminationStatus == 0 else {
    throw Failure("처리 실패 · \(task.executableURL!.lastPathComponent) (\(task.terminationStatus))")
  }
  return bytes
}

final class BodyText: NSObject, XMLParserDelegate {
  var output = ""
  var inside = false
  func parser(
    _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
    qualifiedName: String?, attributes: [String: String]
  ) {
    if name == "t" { inside = true }
    if name == "tab" { output += "\t" }
    if name == "lineBreak" { output += "\n" }
  }
  func parser(_ parser: XMLParser, foundCharacters string: String) {
    if inside { output += string }
  }
  func parser(
    _ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?
  ) {
    if name == "t" { inside = false }
    if name == "p" { output += "\n" }
  }
  func read(data: Data) throws -> String {
    let tmp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".hwpx")
    try data.write(to: tmp, options: .withoutOverwriting)
    let result = Result { try read(tmp) }
    try fm.removeItem(at: tmp)
    return try result.get()
  }
  func read(_ file: URL) throws -> String {
    let list = try run("/usr/bin/unzip", ["-Z1", file.path])
    let sections = String(decoding: list, as: UTF8.self).components(separatedBy: "\n")
      .filter {
        $0.range(of: #"^Contents/section[0-9]+\.xml$"#, options: .regularExpression) != nil
      }
      .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    guard !sections.isEmpty else { throw Failure("HWPX 본문이 없습니다.") }
    for entry in sections {
      let xml = XMLParser(data: try run("/usr/bin/unzip", ["-p", file.path, entry]))
      xml.shouldProcessNamespaces = true
      xml.delegate = self
      guard xml.parse() else { throw Failure("HWPX 본문을 읽을 수 없습니다.") }
    }
    return output
  }
}

let merge = "PDF 병합"
let split = "PDF 페이지별 분할"
let album = "이미지를 한 PDF로"
let pictures = ["PNG", "JPG", "TIFF"]
let sounds = ["MP3", "WAV", "FLAC", "M4A"]
let movies = ["MP4", "MOV"]
let documents: [String: NSAttributedString.DocumentType] = [
  "doc": .docFormat, "docx": .officeOpenXML, "rtf": .rtf, "txt": .plain, "md": .plain,
  "odt": .openDocument,
]

let hangulPython = fm.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Application Support/FileShift/documents/bin/python"
).path
let hangulScript =
  Bundle.main.url(forResource: "hangul", withExtension: "py")
  ?? URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("hangul.py")
let hasHangul =
  fm.isExecutableFile(atPath: hangulPython) && fm.isReadableFile(atPath: hangulScript.path)
let hangulFormats = hasHangul ? ["HWPX", "HWP"] : []
let exports = ["DOCX", "TXT", "RTF", "ODT", "HTML", "MD", "DOC"] + hangulFormats

func hangul(_ file: URL?, _ format: String, text: String? = nil) throws -> Data {
  let data = try run(
    hangulPython, ["-I", hangulScript.path, file?.path ?? "-", format.lowercased()],
    input: text.map { Data($0.utf8) })
  guard !data.isEmpty else { throw Failure("한글 문서 변환 실패") }
  return data
}

func renderPDF(_ text: NSAttributedString) throws -> Data {
  let data = NSMutableData()
  var box = CGRect(x: 0, y: 0, width: 595, height: 842)
  guard let consumer = CGDataConsumer(data: data),
    let context = CGContext(consumer: consumer, mediaBox: &box, nil)
  else { throw Failure("PDF 생성 실패") }
  let layout = CTFramesetterCreateWithAttributedString(text)
  let path = CGPath(rect: box.insetBy(dx: 48, dy: 48), transform: nil)
  var start = 0
  while start < text.length {
    let frame = CTFramesetterCreateFrame(layout, CFRange(location: start, length: 0), path, nil)
    let count = CTFrameGetVisibleStringRange(frame).length
    guard count > 0 else { throw Failure("페이지에 담을 수 없는 문단이 있습니다.") }
    context.beginPDFPage(nil)
    CTFrameDraw(frame, context)
    context.endPDFPage()
    start += count
  }
  context.closePDF()
  return data as Data
}

func exportDocument(_ text: NSAttributedString, _ action: String) throws -> Data {
  guard text.length > 0 else { throw Failure("문서에 본문이 없습니다.") }
  switch action {
  case "PDF": return try renderPDF(text)
  case "HWP", "HWPX": return try hangul(nil, action, text: text.string)
  case "TXT": return Data(text.string.utf8)
  case "MD":
    let lines = text.string.components(separatedBy: "\n").map { line in
      line.replacingOccurrences(
        of: #"([\\`*_{}\[\]()<>#+.!|~-])"#, with: #"\\$1"#, options: .regularExpression)
    }
    return Data(lines.joined(separator: "  \n").utf8)
  case "HTML":
    let escaped = text.string.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(
      of: "<", with: "&lt;"
    ).replacingOccurrences(of: ">", with: "&gt;")
    return Data(
      "<!doctype html><meta charset=\"utf-8\"><title>FileShift</title><pre style=\"white-space:pre-wrap;font:16px/1.6 system-ui\">\(escaped)</pre>"
        .utf8)
  default:
    guard let type = documents[action.lowercased()] else { throw Failure("지원하지 않는 출력 형식") }
    return try text.data(
      from: NSRange(location: 0, length: text.length), documentAttributes: [.documentType: type])
  }
}

func plainDocument(_ text: String) -> NSAttributedString {
  NSAttributedString(
    string: text,
    attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.black])
}

func actions(_ files: [URL]) throws -> [String] {
  var common: [String]?
  for file in files {
    let ext = file.pathExtension.lowercased()
    let options: [String]
    if ext == "pdf" {
      options =
        (files.count > 1 ? [merge] : []) + [split, "PNG", "JPG"]
        + exports.filter { !["MD", "DOC"].contains($0) }
    } else if documents[ext] != nil || ext == "hwpx" || (ext == "hwp" && hasHangul) {
      options = ["PDF"] + exports
    } else if let type = UTType(filenameExtension: ext), type.conforms(to: .image),
      CGImageSourceCreateWithURL(file as CFURL, nil) != nil
    {
      options = (files.count > 1 ? [album] : []) + pictures + ["PDF"]
    } else if let ff,
      [
        "mp4", "mov", "mkv", "webm", "avi", "m4v", "mp3", "wav", "flac", "aac", "m4a", "ogg",
        "aiff", "opus",
      ].contains(ext)
    {
      let data = try run(
        ff + "ffprobe",
        [
          "-v", "error", "-protocol_whitelist", "file", "-show_entries",
          "stream=codec_type:stream_disposition=attached_pic", "-of", "csv=p=0", file.path,
        ])
      let streams = String(decoding: data, as: UTF8.self)
      options =
        (streams.contains("video,0") ? movies : []) + (streams.contains("audio") ? sounds : [])
    } else {
      return []
    }
    let valid = options.filter { $0.lowercased() != ext }
    common = common?.filter(valid.contains) ?? valid
  }
  return common ?? []
}

func openPDF(_ url: URL) throws -> PDFDocument {
  guard let pdf = PDFDocument(url: url), !pdf.isLocked, pdf.pageCount > 0 else {
    throw Failure("잠겨 있거나 읽을 수 없는 PDF · " + url.lastPathComponent)
  }
  return pdf
}

func convert(_ files: [URL], _ action: String, quality: Int = 85) throws -> [URL] {
  var results = [URL]()
  func save(_ file: URL, _ suffix: String, _ ext: String, _ data: Data?) throws {
    guard let data, !data.isEmpty else { throw Failure("출력 데이터가 없습니다.") }
    let stem = file.deletingPathExtension().path + suffix
    for i in 1...10000 {
      let url = URL(fileURLWithPath: stem + (i == 1 ? "" : " (\(i))") + "." + ext.lowercased())
      do {
        try data.write(to: url, options: .withoutOverwriting)
        results.append(url)
        return
      } catch CocoaError.fileWriteFileExists { continue }
    }
    throw Failure("사용 가능한 파일 이름이 없습니다.")
  }
  func bitmap(_ image: NSImage, _ file: URL, _ suffix: String) throws {
    guard let raw = image.tiffRepresentation, let rep = NSBitmapImageRep(data: raw) else {
      throw Failure("이미지를 읽지 못했습니다.")
    }
    let kind: NSBitmapImageRep.FileType = action == "JPG" ? .jpeg : action == "PNG" ? .png : .tiff
    try save(
      file, suffix, action,
      rep.representation(using: kind, properties: [.compressionFactor: Double(quality) / 100]))
  }
  let joined = PDFDocument()
  for file in files {
    try autoreleasepool {
      let ext = file.pathExtension.lowercased()
      if ext == "pdf" {
        let pdf = try openPDF(file)
        if exports.contains(action) {
          guard pdf.allowsCopying, let text = pdf.string,
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          else {
            throw Failure("추출할 수 있는 텍스트가 없습니다. 스캔본은 OCR이 필요합니다.")
          }
          try save(file, "", action, exportDocument(plainDocument(text), action))
          return
        }
        for i in 0..<pdf.pageCount {
          try autoreleasepool {
            guard let page = pdf.page(at: i) else { throw Failure("페이지 읽기 실패") }
            let suffix = "-\(i+1)"
            if action == merge {
              joined.insert(page, at: joined.pageCount)
            } else if action == split {
              try save(file, suffix, "pdf", page.dataRepresentation)
            } else {
              let size = page.bounds(for: .cropBox).size
              let side = min(8192, max(size.width, size.height) * 2)
              try bitmap(
                page.thumbnail(of: NSSize(width: side, height: side), for: .cropBox), file, suffix)
            }
          }
        }
      } else if ext == "hwpx" || ext == "hwp" {
        if hangulFormats.contains(action) {
          try save(file, "", action, hangul(file, action))
        } else {
          let text =
            try ext == "hwp" ? BodyText().read(data: hangul(file, "HWPX")) : BodyText().read(file)
          try save(file, "", action, exportDocument(plainDocument(text), action))
        }
      } else if let type = documents[ext] {
        let text = try NSAttributedString(
          url: file, options: [.documentType: type], documentAttributes: nil)
        try save(file, "", action, exportDocument(text, action))
      } else if let ff, (movies + sounds).contains(action) {
        let tmp = fm.temporaryDirectory.appendingPathComponent(
          UUID().uuidString + "." + action.lowercased())
        var args = ["-nostdin", "-v", "error", "-protocol_whitelist", "file", "-i", file.path]
        args +=
          movies.contains(action)
          ? [
            "-map", "0:V:0", "-map", "0:a:0?", "-c:v", "libx264", "-vf",
            "pad=ceil(iw/2)*2:ceil(ih/2)*2", "-pix_fmt", "yuv420p", "-c:a", "aac",
          ] : ["-map", "0:a:0", "-vn"]
        do {
          try run(ff + "ffmpeg", args + [tmp.path])
          try save(file, "", action, Data(contentsOf: tmp, options: .alwaysMapped))
        } catch {
          if fm.fileExists(atPath: tmp.path) { try fm.removeItem(at: tmp) }
          throw error
        }
        try fm.removeItem(at: tmp)
      } else {
        guard let image = NSImage(contentsOf: file) else { throw Failure("이미지 열기 실패") }
        if pictures.contains(action) {
          try bitmap(image, file, "")
        } else {
          guard let page = PDFPage(image: image) else { throw Failure("PDF 생성 실패") }
          let pdf = action == album ? joined : PDFDocument()
          pdf.insert(page, at: pdf.pageCount)
          if action != album { try save(file, "", "pdf", pdf.dataRepresentation()) }
        }
      }
    }
  }
  if joined.pageCount > 0 { try save(files[0], "-병합", "pdf", joined.dataRepresentation()) }
  return results
}
