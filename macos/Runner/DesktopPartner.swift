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
    desktop?.endHover()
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
    desktop?.endHover()
    guard let menu = desktop?.makeMenu() else { return }
    NSMenu.popUpContextMenu(menu, with: event, for: self)
  }
}

/// A non-activating native surface. No second Flutter engine or game clock.
final class DesktopPartner: NSObject {
  private static let surface = NSSize(width: 168, height: 152)
  private static let pixelWidth = Int(surface.width) * 2
  private static let pixelHeight = Int(surface.height) * 2
  // The stored origin is the lower left of the previous 112-point panel.
  private static let positionOffset = (surface.width - 112) / 2
  private weak var game: MainFlutterWindow?
  private let channel: FlutterMethodChannel
  private lazy var appUpdate = AppUpdate(channel: channel)
  private let pet: PartnerPanel
  private let view: PartnerView
  private let bubble: PartnerPanel
  private let bubbleView = NSImageView(frame: .zero)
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
    let rect = NSRect(origin: .zero, size: Self.surface)
    pet = PartnerPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                       backing: .buffered, defer: false)
    bubble = PartnerPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
    view = PartnerView(frame: rect)
    super.init()
    for panel in [pet, bubble] {
      panel.isOpaque = false
      panel.backgroundColor = .clear
      panel.hasShadow = false
      panel.hidesOnDeactivate = false
      panel.level = .floating
      panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
      panel.isReleasedWhenClosed = false
    }
    bubble.title = "Pocket Time Progress"
    bubble.ignoresMouseEvents = true
    bubble.contentView = bubbleView
    bubbleView.imageScaling = .scaleAxesIndependently
    pet.title = "Pocket Time Partner"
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
      case "bubble":
        self.updateBubble(call.arguments as? [String: Any])
      case "show":
        self.openGame()
      case "installUpdate":
        self.appUpdate.install(call.arguments, result: result)
        return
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
    bubble.orderOut(nil)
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
    add("update")
    menu.addItem(.separator())
    add("quit")
    return menu
  }

  private func configure(_ options: [String: Any]) {
    ready = true
    let pin = options["pinned"] as? Bool ?? false
    let scale = CGFloat(max(80, min(125, options["scale"] as? Int ?? 100))) / 100
    if options["reset"] as? Bool == true {
      anchor = nil
    } else if let x = options["x"] as? Int, let y = options["y"] as? Int {
      anchor = NSPoint(x: CGFloat(x) - (Self.positionOffset * scale).rounded(), y: CGFloat(y))
    } else if pin && !pinned && pet.isVisible {
      rememberPosition()
    }
    pinned = pin
    pet.setContentSize(NSSize(width: (Self.surface.width * scale).rounded(),
                              height: (Self.surface.height * scale).rounded()))
    visible = options["visible"] as? Bool ?? true
    reduced = options["reduced"] as? Bool ?? false
    walking = options["walking"] as? Bool ?? false
    if let labels = options["menu"] as? [String: String] { menuLabels = labels }
    status.menu = makeMenu()
    layoutPartner()
  }

  private func bitmap(_ data: Data, interpolate: Bool) -> CGImage? {
    let stride = Self.pixelWidth * 4
    guard data.count > 0, data.count <= stride * Self.pixelHeight, data.count % stride == 0,
          let provider = CGDataProvider(data: data as CFData) else { return nil }
    return CGImage(width: Self.pixelWidth, height: data.count / stride, bitsPerComponent: 8, bitsPerPixel: 32,
                   bytesPerRow: stride, space: CGColorSpaceCreateDeviceRGB(),
                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                   provider: provider, decode: nil, shouldInterpolate: interpolate,
                   intent: .defaultIntent)
  }

  private func updateImage(_ data: Data?) {
    guard let data = data, data.count == Self.pixelWidth * Self.pixelHeight * 4,
          let image = bitmap(data, interpolate: false) else {
      pixels = nil
      view.image = nil
      layoutPartner()
      return
    }
    pixels = data
    view.image = NSImage(cgImage: image, size: view.frame.size)
    if !pet.isVisible { layoutPartner() }
  }

  private func updateBubble(_ options: [String: Any]?) {
    guard hovering, pet.isVisible, !view.pressed,
          let data = (options?["rgba"] as? FlutterStandardTypedData)?.data,
          let image = bitmap(data, interpolate: true) else {
      bubble.orderOut(nil)
      return
    }
    let frame = pet.frame
    let height = (CGFloat(image.height) * frame.height / CGFloat(Self.pixelHeight)).rounded()
    let below = options?["below"] as? Bool ?? false
    let inset = CGFloat(options?["headInset"] as? Int ?? 0)
    let head = frame.maxY - (inset * frame.height / Self.surface.height).rounded()
    let rect = NSRect(x: frame.minX, y: below ? frame.minY - height : head,
                      width: frame.width, height: height)
    bubble.setFrame(rect, display: false)
    bubbleView.image = NSImage(cgImage: image, size: rect.size)
    if !bubble.isVisible { bubble.orderFrontRegardless() }
  }

  func endHover() {
    guard hovering else { return }
    hovering = false
    bubble.orderOut(nil)
    channel.invokeMethod("hover", arguments: nil)
  }

  func rememberPosition() {
    anchor = pet.frame.origin
    layoutPartner()
    let point = pet.frame.origin
    channel.invokeMethod("position", arguments: [Int(point.x + savedOffset), Int(point.y)])
  }

  private var savedOffset: CGFloat {
    (Self.positionOffset * pet.frame.width / Self.surface.width).rounded()
  }

  private func clamped(_ point: NSPoint) -> NSPoint {
    NSPoint(x: max(work.minX, min(work.maxX - pet.frame.width, point.x)),
            y: max(work.minY, min(work.maxY - pet.frame.height, point.y)))
  }

  @objc private func layoutPartner() {
    endHover()
    timer?.invalidate()
    timer = nil
    phase = 0
    guard visible, pixels != nil, let main = NSScreen.screens.first else {
      pet.orderOut(nil)
      return
    }
    let origin = anchor ?? NSPoint(x: main.visibleFrame.maxX - pet.frame.width - 40 + savedOffset,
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
      let w = Self.pixelWidth, h = Self.pixelHeight
      let x = min(w - 1, Int((point.x - frame.minX) * CGFloat(w) / frame.width))
      let y = h - 1 - min(h - 1, Int((point.y - frame.minY) * CGFloat(h) / frame.height))
      opaque = data[(y * w + x) * 4 + 3] != 0
    }
    if pet.ignoresMouseEvents == opaque { pet.ignoresMouseEvents = !opaque }
    if !opaque || !walking {
      endHover()
    } else if !hovering {
      hovering = true
      let space = Int((work.maxY - frame.maxY) * Self.surface.height / frame.height)
      channel.invokeMethod("hover", arguments: space)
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
