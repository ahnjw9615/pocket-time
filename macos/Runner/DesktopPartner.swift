import Cocoa
import FlutterMacOS

private final class PartnerPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

private final class PartnerView: NSImageView {
  weak var desktop: DesktopPartner?
  private var start = NSPoint.zero
  private var origin = NSPoint.zero
  private var moved = false
  private(set) var pressed = false

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    start = NSEvent.mouseLocation
    origin = window?.frame.origin ?? .zero
    pressed = true
    moved = false
  }

  override func mouseDragged(with event: NSEvent) {
    let point = NSEvent.mouseLocation
    let dx = point.x - start.x
    let dy = point.y - start.y
    if abs(dx) >= 4 || abs(dy) >= 4 { moved = true }
    if moved && desktop?.pinned == false {
      window?.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy))
    }
  }

  override func mouseUp(with event: NSEvent) {
    pressed = false
    if !moved {
      desktop?.openGame()
    } else if desktop?.pinned == false {
      desktop?.rememberPosition()
    }
  }

  override func rightMouseDown(with event: NSEvent) {
    guard let menu = desktop?.makeMenu() else { return }
    NSMenu.popUpContextMenu(menu, with: event, for: self)
  }
}

/// A non-activating native surface. No second Flutter engine or game clock.
final class DesktopPartner: NSObject {
  private weak var game: MainFlutterWindow?
  private let channel: FlutterMethodChannel
  private let pet: PartnerPanel
  private let view: PartnerView
  private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private var pixels: Data?
  private var timer: Timer?
  private var anchor: NSPoint?
  private var work = NSRect.zero
  private var phase = 0
  private var visible = true
  private var reduced = false
  private var walking = false
  private var menuLabels: [String: String] = [:]
  private var hovering = false
  private(set) var pinned = false
  private(set) var ready = false

  init(game: MainFlutterWindow, messenger: FlutterBinaryMessenger) {
    self.game = game
    channel = FlutterMethodChannel(name: "pocket_time/desktop", binaryMessenger: messenger)
    let rect = NSRect(x: 0, y: 0, width: 112, height: 120)
    pet = PartnerPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                       backing: .buffered, defer: false)
    view = PartnerView(frame: rect)
    super.init()
    pet.title = "Pocket Time Partner"
    pet.isOpaque = false
    pet.backgroundColor = .clear
    pet.hasShadow = false
    pet.hidesOnDeactivate = false
    pet.level = .floating
    pet.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    pet.isReleasedWhenClosed = false
    pet.contentView = view
    view.desktop = self
    view.imageScaling = .scaleAxesIndependently
    status.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "Pocket Time")
    status.button?.toolTip = "Pocket Time"
    NotificationCenter.default.addObserver(
      self, selector: #selector(layoutPartner),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(nil); return }
      switch call.method {
      case "configure":
        guard let options = call.arguments as? [String: Any] else {
          result(FlutterError(code: "options", message: "Expected preferences", details: nil))
          return
        }
        self.configure(options)
      case "image":
        self.updateImage((call.arguments as? FlutterStandardTypedData)?.data)
      case "show":
        self.openGame()
      case "quit":
        result(nil)
        NSApp.terminate(nil)
        return
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(nil)
    }
  }

  deinit {
    timer?.invalidate()
    NotificationCenter.default.removeObserver(self)
    NSStatusBar.system.removeStatusItem(status)
  }

  func windowChanged(_ shown: Bool) {
    channel.invokeMethod("window", arguments: shown)
  }

  @objc func openGame() { game?.openGame() }

  @objc private func selectAction(_ item: NSMenuItem) {
    channel.invokeMethod("action", arguments: item.representedObject)
  }

  func makeMenu() -> NSMenu {
    let menu = NSMenu()
    func add(_ action: String) {
      guard let title = menuLabels[action] else { return }
      let item = menu.addItem(withTitle: title, action: #selector(selectAction(_:)), keyEquivalent: "")
      item.target = self
      item.representedObject = action
    }
    menu.addItem(withTitle: menuLabels["open"] ?? "Pocket Time", action: #selector(openGame), keyEquivalent: "").target = self
    menu.addItem(.separator())
    add("pin")
    add("visibility")
    add("reset")
    menu.addItem(.separator())
    add("quit")
    return menu
  }

  private func configure(_ options: [String: Any]) {
    ready = true
    let pin = options["pinned"] as? Bool ?? false
    if options["reset"] as? Bool == true {
      anchor = nil
    } else if let x = options["x"] as? Int, let y = options["y"] as? Int {
      anchor = NSPoint(x: CGFloat(x), y: CGFloat(y))
    } else if pin && !pinned && pet.isVisible {
      rememberPosition()
    }
    pinned = pin
    let scale = CGFloat(max(80, min(125, options["scale"] as? Int ?? 100))) / 100
    pet.setContentSize(NSSize(width: (112 * scale).rounded(), height: (120 * scale).rounded()))
    visible = options["visible"] as? Bool ?? true
    reduced = options["reduced"] as? Bool ?? false
    walking = options["walking"] as? Bool ?? false
    if let labels = options["menu"] as? [String: String] { menuLabels = labels }
    status.menu = makeMenu()
    layoutPartner()
  }

  private func updateImage(_ data: Data?) {
    guard let data = data, data.count == 224 * 240 * 4,
          let provider = CGDataProvider(data: data as CFData),
          let image = CGImage(width: 224, height: 240, bitsPerComponent: 8, bitsPerPixel: 32,
                              bytesPerRow: 224 * 4, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                              provider: provider, decode: nil, shouldInterpolate: false,
                              intent: .defaultIntent) else {
      pixels = nil
      view.image = nil
      layoutPartner()
      return
    }
    pixels = data
    view.image = NSImage(cgImage: image, size: view.frame.size)
    if !pet.isVisible { layoutPartner() }
  }

  func rememberPosition() {
    anchor = pet.frame.origin
    layoutPartner()
    let point = pet.frame.origin
    channel.invokeMethod("position", arguments: [Int(point.x), Int(point.y)])
  }

  private func clamped(_ point: NSPoint) -> NSPoint {
    NSPoint(x: max(work.minX, min(work.maxX - pet.frame.width, point.x)),
            y: max(work.minY, min(work.maxY - pet.frame.height, point.y)))
  }

  @objc private func layoutPartner() {
    timer?.invalidate()
    timer = nil
    phase = 0
    guard visible, pixels != nil, let main = NSScreen.screens.first else {
      pet.orderOut(nil)
      if hovering {
        hovering = false
        channel.invokeMethod("hover", arguments: false)
      }
      return
    }
    let origin = anchor ?? NSPoint(x: main.visibleFrame.maxX - pet.frame.width - 40,
                                   y: main.visibleFrame.minY + 40)
    let center = NSPoint(x: origin.x + pet.frame.width / 2, y: origin.y + pet.frame.height / 2)
    work = (NSScreen.screens.first { $0.frame.contains(center) } ?? main).visibleFrame
    anchor = clamped(origin)
    pet.setFrameOrigin(clamped(origin))
    pet.orderFrontRegardless()
    step()
    timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
      self?.step()
    }
  }

  private func step() {
    guard let origin = anchor, let data = pixels, !view.pressed else { return }
    let point = NSEvent.mouseLocation
    let frame = pet.frame
    let inside = frame.contains(point)
    var opaque = false
    if inside {
      let x = min(223, Int((point.x - frame.minX) * 224 / frame.width))
      let y = 239 - min(239, Int((point.y - frame.minY) * 240 / frame.height))
      opaque = data[(y * 224 + x) * 4 + 3] != 0
    }
    if pet.ignoresMouseEvents == opaque { pet.ignoresMouseEvents = !opaque }
    if hovering != opaque {
      hovering = opaque
      channel.invokeMethod("hover", arguments: opaque)
    }
    guard walking, !pinned, !reduced, !inside else { return }
    phase = (phase + 1) % 360
    if phase > 180 || phase % 2 != 0 { return }
    let dx = (26 * sin(CGFloat(phase) * .pi / 90)).rounded()
    let jump = phase / 2 - 45
    let dy = CGFloat(max(0, 12 - jump * jump / 2))
    pet.setFrameOrigin(clamped(NSPoint(x: origin.x + dx, y: origin.y + dy)))
  }
}
