import Combine
import PDFKit
import SwiftUI

private var observer: AnyCancellable?

func smoke(_ app: App) {
  do {
    guard app.window.isVisible, app.hotkey != nil else {
      throw Failure("Window or shortcut unavailable")
    }
    let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let files = ["one.pdf", "two.pdf"].map { dir.appendingPathComponent($0) }
    for file in files {
      let pdf = PDFDocument()
      pdf.insert(PDFPage(), at: 0)
      guard pdf.write(to: file) else { throw Failure("Fixture failed") }
    }
    let model = app.m
    model.load(files)
    observer = model.$busy.filter { !$0 }.receive(on: DispatchQueue.main).sink { _ in
      do {
        if model.query.isEmpty {
          model.query = "병합"
          guard model.filtered == [merge] else { throw Failure(model.status) }
          let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: app.window.windowNumber, context: nil, characters: "\r",
            charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
          NSApp.sendEvent(event)
          guard model.busy else { throw Failure("Return key did not start conversion") }
        } else {
          guard let output = model.outputs.first, try openPDF(output).pageCount == 2 else {
            throw Failure(model.status)
          }
          try fm.removeItem(at: dir)
          print("PASS window, shortcut registration, search, Return, PDF merge")
          exit(0)
        }
      } catch {
        print(error)
        exit(1)
      }
    }
  } catch {
    print(error)
    exit(1)
  }
}
