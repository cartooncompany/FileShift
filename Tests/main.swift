import AppKit
import PDFKit

func check(_ value: Bool, _ label: String) throws {
  guard value else { throw Failure(label) }
  print("PASS", label)
}

func test() throws {
  let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try fm.createDirectory(at: dir, withIntermediateDirectories: true)
  func path(_ name: String) -> URL { dir.appendingPathComponent(name) }
  let pdfs = [path("A.pdf"), path("B.pdf")]
  for (index, url) in pdfs.enumerated() {
    let pdf = PDFDocument()
    let page = PDFPage()
    page.setBounds(CGRect(x: 0, y: 0, width: 200 + index, height: 300), for: .mediaBox)
    pdf.insert(page, at: 0)
    try check(pdf.write(to: url), "PDF fixture")
  }
  try check(
    actions(pdfs).contains(merge) && !actions([pdfs[0]]).contains(merge), "merge eligibility")
  let combined = try convert(pdfs.reversed(), merge)
  let doc = try openPDF(combined[0])
  try check(
    doc.pageCount == 2 && doc.page(at: 0)?.bounds(for: .mediaBox).width == 201, "merge order")
  let parts = try convert(combined, split)
  try check(parts.count == 2 && openPDF(parts[1]).pageCount == 1, "split")
  let png = try convert(combined, "PNG")
  try check(png.count == 2 && actions(png).contains(album), "PDF to PNG")
  try check(openPDF(convert(png, album)[0]).pageCount == 2, "image collection")
  try check(NSImage(contentsOf: convert(png, "JPG")[0]) != nil, "JPEG")
  let txt = path("문서.txt")
  try Data("서울".utf8).write(to: txt)
  let word = try convert([txt], "DOCX")
  let copy = try convert(word, "TXT")[0]
  try check(
    copy != txt && String(contentsOf: copy, encoding: .utf8).contains("서울")
      && Data(contentsOf: txt) == Data("서울".utf8), "DOCX and collision")
  let section = path("Contents/section0.xml")
  try fm.createDirectory(at: section.deletingLastPathComponent(), withIntermediateDirectories: true)
  try Data(#"<hp:p xmlns:hp="urn:h"><hp:t>안녕</hp:t></hp:p>"#.utf8).write(to: section)
  let hwpx = path("한글.hwpx")
  try run(
    "/bin/sh",
    ["-c", "cd \"$1\" && /usr/bin/zip -q 한글.hwpx Contents/section0.xml", "zip", dir.path])
  try check(String(contentsOf: convert([hwpx], "TXT")[0], encoding: .utf8) == "안녕\n", "HWPX")
  try check(actions([hwpx, pdfs[0]]) == ["TXT"], "intersection")
  guard let ff else { throw Failure("FFmpeg required for media tests") }
  let video = path("clip.mov")
  try run(
    ff + "ffmpeg",
    [
      "-v", "error", "-f", "lavfi", "-i", "color=size=64x64", "-f", "lavfi", "-i", "anullsrc", "-t",
      "0.2", video.path,
    ])
  try check(actions([video]).contains("MP4") && actions([video]).contains("MP3"), "media streams")
  let mp3 = try convert([video], "MP3")
  try check(actions(mp3).contains("WAV") && !actions(mp3).contains("MOV"), "audio extraction")
  try check(actions(convert([video], "MP4")).contains("MOV"), "transcode")
  try fm.removeItem(at: dir)
}
do { try test() } catch {
  print(error)
  exit(1)
}
