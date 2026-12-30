import Combine
import PDFKit
import SwiftUI

private var observer: AnyCancellable?

@MainActor func smoke(_ app: App) {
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
    for n in 1...11 {
      for i in 0..<n {
        let a = Double(i) * 2 * Double.pi / Double(n)
        guard Wheel.hit(CGPoint(x: 155 * sin(a), y: -155 * cos(a)), count: n) == i else {
          throw Failure("Sector mapping")
        }
      }
    }
    guard Wheel.hit(.zero, count: 5) == nil, Wheel.hit(CGPoint(x: 225, y: 0), count: 5) == nil,
      Wheel.origin(.zero, in: CGRect(x: 0, y: 0, width: 900, height: 800)) == .zero
    else { throw Failure("Wheel limits") }
    let model = app.m
    let screen = app.window.screen!.visibleFrame
    app.position(at: CGPoint(x: screen.midX, y: screen.midY))
    let initial = app.window.frame.origin
    func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) {
      NSApp.sendEvent(
        NSEvent.mouseEvent(
          with: type, location: CGPoint(x: x, y: y), modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: app.window.windowNumber,
          context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!)
    }
    guard model.handle.contains(CGPoint(x: 230, y: 210)) else {
      throw Failure("Missing handle: \(model.handle)")
    }
    mouse(.leftMouseDown, 230, 250)
    mouse(.leftMouseDragged, 232, 251)
    guard app.window.frame.origin == initial else { throw Failure("Click jitter moved wheel") }
    mouse(.leftMouseDragged, 270, 270)
    mouse(.leftMouseUp, 230, 250)
    guard app.window.frame.origin == CGPoint(x: initial.x + 40, y: initial.y + 20), app.grab == nil,
      !model.busy
    else { throw Failure("Drag failed") }
    print("PASS drag, click threshold, release without conversion")
    var stage = 0
    model.load(files)
    observer = model.$busy.filter { !$0 }.receive(on: DispatchQueue.main).sink { _ in
      do {
        let center = CGPoint(x: app.window.frame.midX, y: app.window.frame.midY)
        let top = CGPoint(x: center.x, y: center.y + 157)
        if stage > 0 {
          guard let output = model.outputs.first, try openPDF(output).pageCount == 2,
            !app.window.isVisible
          else { throw Failure(model.status) }
          app.show()
        }
        stage += 1
        switch stage {
        case 1:
          guard model.pageCount > 1 else { throw Failure("Expected multiple pages") }
          var seen = Set<String>()
          for _ in 0..<model.pageCount {
            guard model.filtered.count <= 11 else { throw Failure("Crowded wheel") }
            seen.formUnion(model.filtered.dropLast())
            model.start("다음")
          }
          guard model.page == 0, seen == Set(model.choices) else { throw Failure("Hidden actions") }
          model.query = "워터마크"
          guard model.filtered == ["워터마크"] else { throw Failure("Cross-page search") }
          model.query = ""
          print("PASS wheel pages and cross-page search")
          app.pressed = center
          app.release(at: center)
          guard !model.busy else { throw Failure("Accidental release") }
          app.pressed = center
          app.release(at: top)
          guard model.busy else { throw Failure("Release did not merge") }
        case 2:
          app.position(at: CGPoint(x: screen.midX, y: screen.midY))
          mouse(.leftMouseDown, 230, 250)
          guard app.grab != nil else { throw Failure("File badge is not draggable") }
          mouse(.leftMouseDragged, 190, 230)
          mouse(.leftMouseUp, 230, 250)
          guard app.window.frame.origin == CGPoint(x: initial.x - 40, y: initial.y - 20),
            model.files == files
          else { throw Failure("File drag failed") }
          print("PASS drag with PDF selection")
          let move = NSEvent.mouseEvent(
            with: .mouseMoved, location: CGPoint(x: 230, y: 387), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: app.window.windowNumber,
            context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!
          NSApp.sendEvent(move)
          guard model.hover == 0 else { throw Failure("Hover did not highlight merge") }
          guard let image = ImageRenderer(content: Palette(m: model).background(Color.gray)).cgImage
          else { throw Failure("Menu render failed") }
          guard image.width == 460, image.height == 460 else {
            throw Failure("Unexpected wheel bounds")
          }
          let rep = NSBitmapImageRep(cgImage: image)
          guard let highlight = rep.colorAt(x: 245, y: 43)?.usingColorSpace(.sRGB),
            let idle = rep.colorAt(x: 245, y: 417)?.usingColorSpace(.sRGB),
            highlight.greenComponent > idle.greenComponent + 0.3
          else { throw Failure("Missing active sector contrast") }
          let log = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/FileShift")
          try fm.createDirectory(at: log, withIntermediateDirectories: true)
          try rep.representation(using: .png, properties: [:])!.write(
            to: log.appendingPathComponent("wheel.png"))
          for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = NSEvent.mouseEvent(
              with: type, location: CGPoint(x: 230, y: 387), modifierFlags: [],
              timestamp: ProcessInfo.processInfo.systemUptime,
              windowNumber: app.window.windowNumber, context: nil, eventNumber: 1, clickCount: 1,
              pressure: 1)!
            NSApp.sendEvent(event)
          }
          guard model.busy else { throw Failure("Click did not merge") }
        case 3:
          model.query = "병합"
          guard model.filtered == [merge] else { throw Failure(model.status) }
          let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: app.window.windowNumber, context: nil, characters: "\r",
            charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
          NSApp.sendEvent(event)
          guard model.busy else { throw Failure("Return key did not start conversion") }
        default:
          try fm.removeItem(at: dir)
          print(
            "PASS wheel hit testing, release, click, auto-dismiss, window, shortcut registration, search, Return, PDF merge"
          )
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
