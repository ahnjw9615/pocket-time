import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private let baseSize = NSSize(width: 430, height: 670)
  private var mouseDownEvent: NSEvent?
  private var resizeFrame = NSRect.zero
  private var resizeStart = NSPoint.zero
  private var desktop: DesktopPartner?

  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { true }

  func openGame() {
    NSApp.activate(ignoringOtherApps: true)
    if isMiniaturized { deminiaturize(nil) }
    makeKeyAndOrderFront(nil)
    desktop?.windowChanged(true)
  }

  override func close() {
    guard desktop?.ready == true else { super.close(); return }
    orderOut(nil)
    desktop?.windowChanged(false)
  }

  override func performClose(_ sender: Any?) { close() }

  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown { mouseDownEvent = event }
    if event.type == .leftMouseUp { mouseDownEvent = nil }
    super.sendEvent(event)
  }

  override func awakeFromNib() {
    // Finder reopens the existing instance. Also guard a second direct launch
    // of the bundle's executable before constructing a Flutter engine.
    if let id = Bundle.main.bundleIdentifier,
       let other = NSRunningApplication.runningApplications(withBundleIdentifier: id)
         .first(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier &&
           ($0.launchDate ?? .distantPast) < (NSRunningApplication.current.launchDate ?? .distantFuture) }) {
      other.activate(options: [.activateIgnoringOtherApps])
      exit(0)
    }
    let controller = FlutterViewController()
    styleMask = [.borderless, .miniaturizable, .closable]
    isOpaque = false
    backgroundColor = .clear
    controller.backgroundColor = .clear
    hasShadow = true
    contentViewController = controller
    title = "Pocket Time"
    let available = screen?.visibleFrame.height ?? baseSize.height
    let scale = min(1, available / baseSize.height)
    setContentSize(NSSize(width: baseSize.width * scale, height: baseSize.height * scale))
    center()

    RegisterGeneratedPlugins(registry: controller)
    desktop = DesktopPartner(game: self, messenger: controller.engine.binaryMessenger)
    let channel = FlutterMethodChannel(
      name: "pocket_time/window", binaryMessenger: controller.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(nil); return }
      switch call.method {
      case "drag":
        if let event = self.mouseDownEvent, NSEvent.pressedMouseButtons & 1 != 0 {
          self.mouseDownEvent = nil
          self.performDrag(with: event)
        }
      case "beginResize":
        self.resizeStart = NSEvent.mouseLocation
        self.resizeFrame = self.frame
      case "resize":
        self.resizeFromCorner()
      case "minimize":
        self.miniaturize(nil)
      case "close":
        result(nil)
        self.close()
        return
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      result(nil)
    }
    super.awakeFromNib()
  }

  // Keep the top left fixed while resizing from the speaker grille.
  private func resizeFromCorner() {
    let pointer = NSEvent.mouseLocation
    let dx = pointer.x - resizeStart.x
    let dy = resizeStart.y - pointer.y
    let ratio = baseSize.width / baseSize.height
    let delta = abs(dx) > abs(dy) ? dx / ratio : dy
    let available = resizeFrame.maxY - (screen?.visibleFrame.minY ?? 0)
    let height = min(max(500, available), max(500, resizeFrame.height + delta))
    let target = NSRect(x: resizeFrame.minX, y: resizeFrame.maxY - height,
                        width: (height * ratio).rounded(), height: height.rounded())
    setFrame(target, display: true)
    invalidateShadow()
  }
}
