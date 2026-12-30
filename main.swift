import Carbon
import SwiftUI

final class Model: ObservableObject {
  @Published var files = [URL]()
  @Published var choices = [String]()
  @Published var query = "" { didSet { index = 0 } }
  @Published var index = 0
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
    outputs = []
    status = "변환 중 · " + action
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { try convert(urls, action, quality: value) }
      DispatchQueue.main.async {
        self.busy = false
        do {
          self.outputs = try result.get()
          self.status = "완료 · \(self.outputs.count)개 저장"
        } catch { self.status = error.localizedDescription + " · 이미 저장된 파일은 유지됩니다." }
      }
    }
  }
  func browse() {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    if panel.runModal() == .OK { load(panel.urls) }
  }
}

struct Palette: View {
  @ObservedObject var m: Model
  @FocusState var focus: Bool
  var body: some View {
    VStack(spacing: 12) {
      HStack {
        Image(systemName: "arrow.triangle.2.circlepath.circle.fill").foregroundStyle(.indigo).font(
          .title)
        Text("FileShift").font(.headline)
        Spacer()
        Text(m.shortcut).foregroundStyle(.secondary)
        Button("파일 선택…") { m.browse() }.disabled(m.busy)
        Button {
          NSApp.keyWindow?.orderOut(nil)
        } label: {
          Image(systemName: "xmark.circle.fill")
        }.buttonStyle(.plain).help("닫기 (Esc)")
      }
      if !m.files.isEmpty {
        ScrollView {
          VStack(spacing: 5) {
            ForEach(m.files.indices, id: \.self) { i in
              HStack {
                Text("\(i+1)").foregroundStyle(.secondary)
                Text(m.files[i].lastPathComponent).lineLimit(1).truncationMode(.middle)
                Spacer()
                if i > 0 {
                  Button {
                    m.files.swapAt(i, i - 1)
                  } label: {
                    Image(systemName: "arrow.up")
                  }.help("병합 순서 올리기")
                }
              }
            }
          }.padding(5)
        }.frame(height: m.files.count == 1 ? 30 : 82).disabled(m.busy)
      }
      Divider()
      if m.files.isEmpty {
        Spacer()
        Image(systemName: "doc.on.doc").font(.system(size: 48)).foregroundStyle(.indigo)
        Text("파일을 선택해 시작하세요").font(.title2.bold())
        Text("PDF 여러 개를 선택하면 병합 순서를 바꿀 수 있어요.").foregroundStyle(.secondary)
        Button("파일 선택…") { m.browse() }.buttonStyle(.borderedProminent).controlSize(.large)
        Spacer()
      } else {
        HStack {
          Image(systemName: "magnifyingglass")
          TextField("작업이나 형식 검색", text: $m.query).textFieldStyle(.plain).font(.title2).focused(
            $focus
          ).onAppear { focus = true }
        }
        ScrollViewReader { proxy in
          ScrollView {
            VStack(spacing: 4) {
              ForEach(Array(m.filtered.enumerated()), id: \.element) { i, action in
                Button {
                  m.index = i
                  m.start(action)
                } label: {
                  HStack {
                    Image(
                      systemName: action == merge || action == album
                        ? "square.stack" : "arrow.right.circle")
                    Text(action.contains(" ") ? action : action + "로 변환")
                    Spacer()
                    if action == "JPG" { Text("품질 \(Int(m.quality))%").font(.caption) }
                    if i == m.index { Image(systemName: "return") }
                  }.padding(10).contentShape(Rectangle())
                }.buttonStyle(.plain).background(
                  i == m.index ? Color.indigo : .clear, in: RoundedRectangle(cornerRadius: 9)
                ).foregroundStyle(i == m.index ? Color.white : .primary).id(i)
              }
            }
          }.onChange(of: m.index) { _, n in proxy.scrollTo(n) }
        }.disabled(m.busy)
        if m.selected == "JPG" {
          HStack {
            Text("JPEG 품질")
            Slider(value: $m.quality, in: 10...100, step: 1)
            Text("\(Int(m.quality))%")
          }
        }
      }
      Divider()
      HStack {
        if m.busy { ProgressView().controlSize(.small) }
        Text(m.status).font(.callout).lineLimit(3).help(m.status)
        Spacer()
        if !m.outputs.isEmpty {
          Button("Finder에서 보기") { NSWorkspace.shared.activateFileViewerSelecting(m.outputs) }
        } else if !m.choices.isEmpty {
          Text("↑↓  선택   ↵  실행").foregroundStyle(.secondary)
        }
      }
    }.padding(20).frame(width: 540, height: 478).background(.regularMaterial)
      .onAppear { focus = true }
      .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) {
        _ in focus = true
      }
  }
}

final class App: NSObject, NSApplicationDelegate {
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
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 540, height: 478),
      styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.standardWindowButton(.closeButton)?.isHidden = true
    window.isReleasedWhenClosed = false
    window.isMovableByWindowBackground = true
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
      { _, _, _ in
        DispatchQueue.main.async { controller.finder() }
        return noErr
      }, 1,
      [
        EventTypeSpec(
          eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
      ], nil, nil)
    change(keyItems[UserDefaults.standard.integer(forKey: "shortcut")])
    NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [self] e in
      guard e.window === window, NSApp.modalWindow == nil else { return e }
      switch Int(e.keyCode) {
      case kVK_Escape: window.orderOut(nil)
      case kVK_UpArrow: m.index = max(0, m.index - 1)
      case kVK_DownArrow: m.index = max(0, min(m.filtered.count - 1, m.index + 1))
      case kVK_Return, kVK_ANSI_KeypadEnter:
        if !e.isARepeat, let selected = m.selected { m.start(selected) }
      default: return e
      }
      return nil
    }
    show()
    #if SMOKE
      DispatchQueue.main.async { smoke(self) }
    #endif
  }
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
    window.center()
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
let controller = App()
application.delegate = controller
application.run()
