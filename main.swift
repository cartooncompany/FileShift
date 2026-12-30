import Carbon
import SwiftUI

final class Model: ObservableObject {
  @Published var files = [URL]()
  @Published var choices = [String]()
  @Published var query = "" {
    didSet {
      index = 0
      hover = nil
    }
  }
  @Published var index = 0
  @Published var hover: Int?
  @Published var failed = false
  @Published var status = "Finder에서 파일을 선택한 뒤 단축키를 누르세요."
  @Published var busy = false
  @Published var quality = 85.0
  @Published var shortcut = ""
  @Published var outputs = [URL]()
  var filtered: [String] {
    choices.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
  }
  var selected: String? { filtered.indices.contains(index) ? filtered[index] : nil }

  func load(_ urls: [URL]) {
    guard !busy else { return }
    files = urls
    choices = []
    failed = false
    outputs = []
    query = ""
    status = "선택한 파일을 확인하고 있어요."
    busy = true
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { try actions(urls) }
      DispatchQueue.main.async {
        self.busy = false
        do {
          self.choices = try result.get()
          self.status = self.choices.isEmpty ? "공통 작업이 없거나 지원하지 않는 형식입니다." : "원본 폴더에 새 파일로 저장합니다."
        } catch { self.status = error.localizedDescription }
      }
    }
  }
  func start(_ action: String) {
    guard !busy, choices.contains(action) else { return }
    let urls = files
    let value = Int(quality)
    busy = true
    failed = false
    outputs = []
    status = "변환 중 · " + action
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { try convert(urls, action, quality: value) }
      DispatchQueue.main.async {
        self.busy = false
        do {
          self.outputs = try result.get()
          self.status = "완료 · \(self.outputs.count)개 저장"
          controller.dismiss()
        } catch {
          self.failed = true
          self.status = error.localizedDescription + " · 이미 저장된 파일은 유지됩니다."
        }
      }
    }
  }
  func browse() {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    if panel.runModal() == .OK { load(panel.urls) }
  }
}

struct Wheel {
  static let radius = 218.0
  static let hub = 100.0
  static func hit(_ offset: CGPoint, count: Int) -> Int? {
    let distance = hypot(offset.x, offset.y)
    guard count > 0, distance > hub, distance <= radius else { return nil }
    let turns = atan2(offset.x, -offset.y) / (2 * .pi)
    return Int(floor((turns + 1) * Double(count) + 0.5)) % count
  }
  static func origin(_ point: CGPoint, in frame: CGRect) -> CGPoint {
    CGPoint(
      x: min(max(frame.minX, point.x - 230), frame.maxX - 460),
      y: min(max(frame.minY, point.y - 230), frame.maxY - 460))
  }
}

struct Slice: Shape {
  let i: Int
  let count: Int
  func path(in rect: CGRect) -> Path {
    let center = CGPoint(x: rect.midX, y: rect.midY)
    let step = 360.0 / Double(count)
    let angle = Double(i) * step - 90
    let a = Angle.degrees(angle - step / 2 + 0.5)
    let b = Angle.degrees(angle + step / 2 - 0.5)
    var p = Path()
    p.addArc(center: center, radius: Wheel.radius, startAngle: a, endAngle: b, clockwise: false)
    p.addArc(center: center, radius: Wheel.hub, startAngle: b, endAngle: a, clockwise: true)
    p.closeSubpath()
    return p
  }
}

struct Palette: View {
  @ObservedObject var m: Model
  @State private var settings = false
  func label(_ action: String) -> (String, String) {
    switch action {
    case merge: return ("square.stack", "PDF 병합")
    case split: return ("scissors", "페이지 분할")
    case album: return ("photo.stack", "PDF로 묶기")
    case "PNG", "TIFF", "JPG": return ("photo", action)
    case "PDF": return ("doc.richtext", action)
    case let a where movies.contains(a): return ("film", a)
    case let a where sounds.contains(a): return ("waveform", a)
    default: return ("doc.text", action)
    }
  }
  var options: some View {
    VStack(spacing: 12) {
      Text("변환 설정").font(.headline)
      TextField("작업 검색", text: $m.query)
      if m.choices.contains("JPG") {
        HStack {
          Text("JPG 품질")
          Slider(value: $m.quality, in: 10...100, step: 1)
          Text("\(Int(m.quality))%")
        }
      }
      if m.files.count > 1 {
        Text("병합 순서").font(.headline)
        ScrollView {
          ForEach(m.files.indices, id: \.self) { i in
            HStack {
              Text("\(i+1)").foregroundStyle(.secondary)
              Text(m.files[i].lastPathComponent).lineLimit(1).truncationMode(.middle)
              Spacer()
              Button {
                m.files.swapAt(i, i - 1)
              } label: {
                Image(systemName: "arrow.up")
              }.disabled(i == 0)
            }
          }
        }.frame(height: min(200, CGFloat(m.files.count) * 32))
      }
      Button("완료") { settings = false }.keyboardShortcut(.defaultAction)
    }.padding(18).frame(width: 300)
  }
  func icon(_ file: URL) -> Image {
    let icon = NSWorkspace.shared.icon(forFile: file.path)
    icon.size = NSSize(width: 64, height: 64)
    return Image(nsImage: icon)
  }
  var hub: some View {
    VStack(spacing: 5) {
      if m.busy {
        ProgressView()
        Text(m.status).font(.callout)
      } else {
        Button {
          m.browse()
        } label: {
          VStack(spacing: 4) {
            if let first = m.files.first {
              icon(first).resizable().frame(width: 42, height: 42)
              Text(first.lastPathComponent).lineLimit(1).truncationMode(.middle).font(.headline)
              Text(m.files.count > 1 ? "총 \(m.files.count)개 · 다시 선택" : "파일 변경").font(.caption)
                .foregroundStyle(.secondary)
            } else {
              Image(systemName: "folder.badge.plus").font(.largeTitle).foregroundStyle(.indigo)
              Text("파일 선택").font(.title3.bold())
              Text(m.shortcut).font(.caption)
            }
          }.frame(width: 150).contentShape(Rectangle())
        }.buttonStyle(.plain)
        if m.choices.isEmpty || m.failed {
          Text(m.status).font(.caption).lineLimit(3).help(m.status)
        } else if m.filtered.isEmpty {
          Button("검색 초기화") { m.query = "" }
        }
        HStack(spacing: 16) {
          if !m.choices.isEmpty {
            Button {
              settings = true
            } label: {
              Image(systemName: "slider.horizontal.3")
            }.help("검색 · JPG 품질 · 병합 순서").popover(isPresented: $settings) { options }
          }
          if !m.outputs.isEmpty {
            Button {
              NSWorkspace.shared.activateFileViewerSelecting(m.outputs)
            } label: {
              Image(systemName: "folder")
            }.help(m.status)
          }
          Button {
            controller.dismiss()
          } label: {
            Image(systemName: "xmark")
          }.help("닫기")
        }.buttonStyle(.plain).padding(.top, 3)
      }
    }.multilineTextAlignment(.center).frame(width: 154).frame(width: 190, height: 190)
      .glassEffect(.regular, in: Circle())
  }
  var body: some View {
    let items = m.filtered
    ZStack {
      if !items.isEmpty {
        ZStack {
          ForEach(Array(items.enumerated()), id: \.element) { i, action in
            let wedge = Slice(i: i, count: items.count)
            let active = m.hover == i
            let angle = 2 * Double.pi * Double(i) / Double(items.count)
            let info = label(action)
            Button {
              m.start(action)
            } label: {
              ZStack {
                wedge.fill(active ? Color.indigo.opacity(0.87) : Color.white.opacity(0.06))
                wedge.stroke(.white.opacity(0.35), lineWidth: 1)
                VStack(spacing: 6) {
                  Image(systemName: info.0).font(.system(size: 22, weight: .medium))
                  Text(info.1).font(.system(size: 14, weight: .semibold))
                }.foregroundStyle(active ? Color.white : .primary).offset(
                  x: 157 * sin(angle), y: -157 * cos(angle))
              }.contentShape(wedge)
            }.buttonStyle(.plain).scaleEffect(active ? 1.025 : 1).animation(
              .easeOut(duration: 0.12), value: active)
          }
        }.frame(width: 436, height: 436).glassEffect(.regular, in: Circle())
          .disabled(m.busy).opacity(m.busy ? 0.45 : 1)
          .transition(.scale(scale: 0.45).combined(with: .opacity))
      }
      hub
    }.frame(width: 460, height: 460).animation(.spring(duration: 0.25), value: items.isEmpty)
  }
}

final class WheelWindow: NSWindow {
  override var canBecomeKey: Bool { true }
}

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
  var pressed: CGPoint?
  var clicked: Int?
  func dismiss() {
    pressed = nil
    clicked = nil
    window.orderOut(nil)
  }
  func windowDidResignKey(_ notification: Notification) {
    pressed = nil
    if !NSApp.isActive { dismiss() }
  }
  func applicationDidResignActive(_ notification: Notification) { dismiss() }
  func release(at point: CGPoint) {
    defer { pressed = nil }
    guard let start = pressed, window.isKeyWindow, !m.busy,
      hypot(point.x - start.x, point.y - start.y) > 16,
      let i = Wheel.hit(
        CGPoint(x: point.x - window.frame.midX, y: window.frame.midY - point.y),
        count: m.filtered.count)
    else { return }
    m.start(m.filtered[i])
  }
  let m = Model()
  var window: NSWindow!
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  var hotkey: EventHotKeyRef?
  let keys = [
    ("⌃⌥Space", kVK_Space, controlKey | optionKey), ("⌥Space", kVK_Space, optionKey),
    ("⌘⇧K", kVK_ANSI_K, cmdKey | shiftKey),
  ]
  var keyItems = [NSMenuItem]()
  func applicationDidFinishLaunching(_ notification: Notification) {
    window = WheelWindow(
      contentRect: NSRect(x: 0, y: 0, width: 460, height: 460), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = false
    window.delegate = self
    window.acceptsMouseMovedEvents = true
    window.isReleasedWhenClosed = false
    window.level = .floating
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    window.contentView = NSHostingView(rootView: Palette(m: m))
    item.button?.image = NSImage(
      systemSymbolName: "arrow.triangle.2.circlepath", accessibilityDescription: "FileShift")
    let menu = NSMenu()
    func add(_ label: String, _ selector: Selector) -> NSMenuItem {
      let row = menu.addItem(withTitle: label, action: selector, keyEquivalent: "")
      row.target = self
      return row
    }
    _ = add("FileShift 열기", #selector(show))
    _ = add("Finder 선택 불러오기", #selector(finder))
    menu.addItem(.separator())
    for (i, key) in keys.enumerated() {
      let row = add("단축키  " + key.0, #selector(change(_:)))
      row.tag = i
      keyItems.append(row)
    }
    menu.addItem(.separator())
    _ = add("종료", #selector(quit))
    item.menu = menu
    InstallEventHandler(
      GetApplicationEventTarget(),
      { _, event, _ in
        let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
        let point = NSEvent.mouseLocation
        DispatchQueue.main.async {
          if down {
            guard controller.pressed == nil, NSApp.modalWindow == nil, !controller.m.busy else {
              return
            }
            controller.pressed = point
            controller.finder()
          } else {
            controller.release(at: point)
          }
        }
        return noErr
      }, 2,
      [
        EventTypeSpec(
          eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        EventTypeSpec(
          eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
      ], nil, nil)
    change(keyItems[UserDefaults.standard.integer(forKey: "shortcut")])
    NSEvent.addLocalMonitorForEvents(matching: [
      .leftMouseDown, .rightMouseDown, .leftMouseUp, .mouseMoved, .leftMouseDragged,
    ]) { [self] e in
      guard e.window === window else { return e }
      let p = e.locationInWindow
      let offset = CGPoint(x: p.x - 230, y: 230 - p.y)
      let hit = Wheel.hit(offset, count: m.filtered.count)
      switch e.type {
      case .mouseMoved, .leftMouseDragged:
        m.hover = hit
        if let hit { m.index = hit }
      case .leftMouseUp:
        if let clicked {
          self.clicked = nil
          if clicked == hit { m.start(m.filtered[clicked]) }
          return nil
        }
      default:
        pressed = nil
        if hypot(offset.x, offset.y) > (m.filtered.isEmpty ? 95 : Wheel.radius) {
          dismiss()
          return nil
        }
        if e.type == .leftMouseDown, let hit, !m.busy {
          clicked = hit
          return nil
        }
      }
      return e
    }
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [self] e in
      guard e.window === window, NSApp.modalWindow == nil else { return e }
      switch Int(e.keyCode) {
      case kVK_Escape: dismiss()
      case kVK_UpArrow:
        m.index = max(0, m.index - 1)
        m.hover = m.index
      case kVK_DownArrow:
        m.index = max(0, min(m.filtered.count - 1, m.index + 1))
        m.hover = m.index
      case kVK_Return, kVK_ANSI_KeypadEnter:
        if !e.isARepeat, let selected = m.selected { m.start(selected) }
      default: return e
      }
      return nil
    }
    #if SMOKE
      NotificationCenter.default.addObserver(
        self, selector: #selector(runSmoke), name: NSWindow.didBecomeKeyNotification, object: window
      )
    #endif
    show()
  }
  #if SMOKE
    @objc func runSmoke() {
      NotificationCenter.default.removeObserver(
        self, name: NSWindow.didBecomeKeyNotification, object: window)
      DispatchQueue.main.async { smoke(self) }
    }
  #endif
  @objc func quit() { if !m.busy { NSApp.terminate(nil) } else { show() } }
  @objc func change(_ sender: NSMenuItem) {
    let key = keys[sender.tag]
    if sender.state == .on { return }
    var next: EventHotKeyRef?
    let code = RegisterEventHotKey(
      UInt32(key.1), UInt32(key.2), EventHotKeyID(signature: 0x4653_4846, id: 1),
      GetApplicationEventTarget(), 0, &next)
    guard code == noErr else {
      m.status = "단축키 등록 실패 (\(code)) · 메뉴 막대에서 다른 키를 선택하세요."
      show()
      return
    }
    if let hotkey { UnregisterEventHotKey(hotkey) }
    hotkey = next
    keyItems.forEach { $0.state = .off }
    sender.state = .on
    m.shortcut = key.0
    UserDefaults.standard.set(sender.tag, forKey: "shortcut")
  }
  @objc func show() {
    let point = pressed ?? NSEvent.mouseLocation
    if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main {
      window.setFrameOrigin(Wheel.origin(point, in: screen.visibleFrame))
    }
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
  @objc func finder() {
    guard !m.busy else {
      show()
      return
    }
    let source = """
      tell application "Finder"
          set paths to {}
          repeat with f in (get selection)
              set end of paths to POSIX path of (f as alias)
          end repeat
          return paths
      end tell
      """
    var error: NSDictionary?
    let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
    show()
    if let result, result.numberOfItems > 0 {
      m.load(
        (1...result.numberOfItems).compactMap {
          result.atIndex($0)?.stringValue.map { URL(fileURLWithPath: $0) }
        })
    } else {
      m.failed = false
      m.files = []
      m.choices = []
      m.outputs = []
      m.query = ""
      m.status =
        error == nil
        ? "Finder에서 파일을 선택하거나 파일 선택을 누르세요."
        : "시스템 설정 → 개인정보 보호 및 보안 → 자동화에서 Finder 접근을 확인하세요. \(error?[NSAppleScript.errorNumber] ?? "")"
    }
  }
}
let application = NSApplication.shared
#if SMOKE
  application.setActivationPolicy(.accessory)
#endif
let controller = App()
application.delegate = controller
application.run()
