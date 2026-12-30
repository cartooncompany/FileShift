import Carbon
import SwiftUI

final class Model: ObservableObject {
  var handle = CGRect.zero
  @Published var files = [URL]()
  @Published var choices = [String]()
  @Published var page = 0
  @Published var query = "" {
    didSet {
      index = 0
      page = 0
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
  var matches: [String] {
    choices.filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
  }
  var filtered: [String] {
    let all = matches
    guard all.count > 11 else { return all }
    return Array(all.dropFirst(page * 9).prefix(9)) + ["다음"]
  }
  var pageCount: Int { matches.count > 11 ? (matches.count + 8) / 9 : 1 }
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
    guard !busy else { return }
    if action == "다음" {
      page = (page + 1) % pageCount
      index = 0
      hover = nil
      return
    }
    guard choices.contains(action) else { return }
    let prompts = [
      "쪽 선택": "남길 페이지를 원하는 순서로 입력하세요. 예) 3,1-2", "쪽 삭제": "삭제할 페이지 번호 또는 범위 예) 1,3-5",
      "암호 설정": "PDF를 열 때 사용할 암호 (UTF-8 최대 40바이트)", "워터마크": "페이지 중앙에 표시할 문구", "크기 조절": "가로 길이 (픽셀)",
      "영상 자르기": "시작 초-종료 초 예) 5-15", "음원 자르기": "시작 초-종료 초 예) 5-15", "번역": "번역할 언어 예) 한국어, English",
    ]
    var input = ""
    if let prompt = prompts[action] {
      let alert = NSAlert()
      alert.messageText = action
      alert.informativeText = prompt
      let rect = NSRect(x: 0, y: 0, width: 280, height: 26)
      let field: NSTextField =
        action == "암호 설정" ? NSSecureTextField(frame: rect) : NSTextField(frame: rect)
      alert.accessoryView = field
      alert.window.level = .floating
      alert.window.initialFirstResponder = field
      alert.addButton(withTitle: "실행")
      alert.addButton(withTitle: "취소")
      guard alert.runModal() == .alertFirstButtonReturn else { return }
      input = field.stringValue
      guard !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        failed = true
        status = "값을 입력하세요."
        return
      }
    }
    let parameter = input
    let urls = files
    let value = Int(quality)
    busy = true
    failed = false
    outputs = []
    status = "변환 중 · " + action
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { try convert(urls, action, quality: value, value: parameter) }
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
    case "다음": return ("arrow.right.circle.fill", "다음 \(m.page+1)/\(m.pageCount)")
    case "요약", "번역": return ("sparkles", action)
    case "검색 PDF", "OCR": return ("text.viewfinder", action)
    case "쪽 선택", "쪽 삭제": return ("doc.on.doc", action)
    case "받아쓰기", "SRT": return ("captions.bubble", action)
    case "암호 설정": return ("lock", action)
    case merge: return ("square.stack", "PDF 병합")
    case split: return ("scissors", "페이지 분할")
    case album: return ("photo.stack", "PDF로 묶기")
    case "PNG": return ("square.on.square.dashed", action)
    case "TIFF", "JPG": return ("photo", action)
    case "HWP", "HWPX": return ("character.book.closed", action)
    case "DOC", "DOCX": return ("doc.richtext", action)
    case "HTML": return ("chevron.left.forwardslash.chevron.right", action)
    case "MD": return ("textformat", action)
    case "TXT": return ("text.alignleft", action)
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
  let mint = Color(red: 0.38, green: 1, blue: 0.87)
  let ink = Color(red: 0.035, green: 0.07, blue: 0.14)
  func badge(_ file: URL) -> some View {
    ZStack {
      if m.files.count > 1 {
        RoundedRectangle(cornerRadius: 6).fill(mint.opacity(0.52)).frame(width: 32, height: 40)
          .rotationEffect(.degrees(-14)).offset(x: -5, y: 1)
      }
      Image(systemName: "doc.fill").font(.system(size: 41)).foregroundStyle(.white.gradient)
      Text(file.pathExtension.uppercased()).font(
        .system(size: 10, weight: .black, design: .rounded)
      )
      .foregroundStyle(.white).padding(.horizontal, 5).padding(.vertical, 2)
      .background(
        file.pathExtension.lowercased() == "pdf" ? Color.red : Color.blue,
        in: RoundedRectangle(cornerRadius: 4)
      )
      .offset(y: 6)
    }.frame(height: 48)
  }
  func sector(_ wedge: Slice, active: Bool) -> some View {
    let colors =
      active
      ? [mint, Color(red: 0.18, green: 0.74, blue: 0.96)]
      : [Color.white.opacity(0.12), Color.white.opacity(0.025)]
    return wedge.fill(
      RadialGradient(colors: colors, center: .center, startRadius: 100, endRadius: 218)
    )
    .overlay(wedge.stroke(.white.opacity(active ? 0.7 : 0.14), lineWidth: 1))
    .shadow(color: mint.opacity(active ? 0.35 : 0), radius: 8)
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
              badge(first)
              Text(first.lastPathComponent).lineLimit(1).truncationMode(.middle).font(.headline)
              Text(m.files.count > 1 ? "총 \(m.files.count)개 · 다시 선택" : "파일 변경").font(.caption)
                .foregroundStyle(.secondary)
            } else {
              Image(systemName: "folder.badge.plus").font(.largeTitle).foregroundStyle(mint)
              Text("파일 선택").font(.title3.bold())
              Text(m.shortcut).font(.caption)
            }
          }.frame(width: 150).contentShape(Rectangle())
        }.buttonStyle(.plain)
          .help("드래그해서 메뉴 이동 · 클릭해서 파일 선택")
          .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
          } action: {
            m.handle = $0
          }
        if m.choices.isEmpty || m.failed {
          Text(m.status).font(.caption).lineLimit(3).help(m.status)
        } else if m.filtered.isEmpty {
          Button("검색 초기화") { m.query = "" }
        }
        HStack(spacing: 8) {
          if !m.choices.isEmpty {
            Button {
              settings = true
            } label: {
              Image(systemName: "slider.horizontal.3").frame(width: 27, height: 27).background(
                .white.opacity(0.1), in: Circle())
            }.help("검색 · JPG 품질 · 병합 순서").popover(isPresented: $settings) { options }
          }
          if !m.outputs.isEmpty {
            Button {
              NSWorkspace.shared.activateFileViewerSelecting(m.outputs)
            } label: {
              Image(systemName: "folder").frame(width: 27, height: 27).background(
                .white.opacity(0.1), in: Circle())
            }.help(m.status)
          }
          Button {
            controller.dismiss()
          } label: {
            Image(systemName: "xmark").frame(width: 27, height: 27).background(
              .white.opacity(0.1), in: Circle())
          }.help("닫기")
        }.buttonStyle(.plain).font(.system(size: 12, weight: .semibold)).padding(.top, 4)
      }
    }.multilineTextAlignment(.center).frame(width: 154).frame(width: 190, height: 190)
      .background(
        LinearGradient(
          colors: [Color(red: 0.13, green: 0.21, blue: 0.3), ink], startPoint: .topLeading,
          endPoint: .bottomTrailing), in: Circle()
      )
      .overlay(
        Circle().stroke(
          LinearGradient(
            colors: [mint.opacity(0.65), .white.opacity(0.08)], startPoint: .topLeading,
            endPoint: .bottomTrailing))
      )
      .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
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
            let dense = items.count > 8
            Button {
              m.start(action)
            } label: {
              ZStack {
                sector(wedge, active: active)
                VStack(spacing: dense ? 5 : 8) {
                  Image(systemName: info.0).font(.system(size: dense ? 20 : 24, weight: .medium))
                    .foregroundStyle(active ? ink : mint)
                  Text(info.1).font(.system(size: dense ? 12 : 14, weight: .bold, design: .rounded))
                }.foregroundStyle(active ? ink : Color.white).offset(
                  x: 157 * sin(angle), y: -157 * cos(angle))
                Capsule().fill(active ? ink : mint.opacity(0.45)).frame(
                  width: active ? 24 : 5, height: 3
                )
                .rotationEffect(.radians(angle)).offset(x: 203 * sin(angle), y: -203 * cos(angle))
              }.contentShape(wedge)
            }.buttonStyle(.plain).scaleEffect(active ? 1.025 : 1).animation(
              .easeOut(duration: 0.12), value: active)
          }
        }.frame(width: 436, height: 436).background(ink.opacity(0.68), in: Circle()).glassEffect(
          .regular, in: Circle()
        )
        .disabled(m.busy).opacity(m.busy ? 0.45 : 1)
        .transition(.scale(scale: 0.45).combined(with: .opacity))
      }
      hub
    }.environment(\.colorScheme, .dark).frame(width: 460, height: 460).animation(
      .spring(duration: 0.25), value: items.isEmpty)
  }
}

final class WheelWindow: NSWindow {
  override var canBecomeKey: Bool { true }
}

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
  var pressed: CGPoint?
  var clicked: Int?
  var grab: CGPoint?
  var moving = false
  func dismiss() {
    grab = nil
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
      let inHandle = m.handle.contains(CGPoint(x: p.x, y: window.frame.height - p.y))
      if let grab, e.type == .leftMouseDragged || e.type == .leftMouseUp {
        let dx = p.x - grab.x
        let dy = p.y - grab.y
        if moving || hypot(dx, dy) >= 4 {
          moving = true
          position(at: CGPoint(x: window.frame.midX + dx, y: window.frame.midY + dy))
        }
        if e.type == .leftMouseUp {
          self.grab = nil
          if !moving && inHandle && !m.busy { m.browse() }
        }
        return nil
      }
      switch e.type {
      case .mouseMoved, .leftMouseDragged:
        m.hover = hit
        if let hit { m.index = hit }
      case .leftMouseUp:
        if let clicked {
          self.clicked = nil
          if clicked == hit, m.filtered.indices.contains(clicked) { m.start(m.filtered[clicked]) }
          return nil
        }
      default:
        pressed = nil
        if hypot(offset.x, offset.y) > (m.filtered.isEmpty ? 95 : Wheel.radius) {
          dismiss()
          return nil
        }
        if e.type == .leftMouseDown, inHandle, hit == nil, !m.busy {
          grab = p
          moving = false
          m.hover = nil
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
  func position(at point: CGPoint) {
    if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main {
      window.setFrameOrigin(Wheel.origin(point, in: screen.visibleFrame))
    }
  }
  @objc func show() {
    position(at: pressed ?? NSEvent.mouseLocation)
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
