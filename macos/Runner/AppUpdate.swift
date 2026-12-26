import Cocoa
import FlutterMacOS
import Sparkle

// The Flutter settings screen is the user driver. Do not start a second
// background scheduler, prompt for permission, or select a different release.
final class AppUpdate: NSObject, SPUUserDriver, SPUUpdaterDelegate {
  private let channel: FlutterMethodChannel
  private var pending: FlutterResult?
  private var version = ""
  private var build = ""
  private var size: UInt64 = 0
  private var received: UInt64 = 0
  private var progress = -1
  private var started = false
  private var approved = false
  private lazy var updater = SPUUpdater(hostBundle: .main, applicationBundle: .main,
                                        userDriver: self, delegate: self)

  init(channel: FlutterMethodChannel) {
    self.channel = channel
    super.init()
  }

  func install(_ arguments: Any?, result: @escaping FlutterResult) {
    guard pending == nil, let info = arguments as? [String: Any],
          let tag = info["version"] as? String,
          tag.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression) != nil,
          let number = info["build"] as? String,
          let bytes = info["size"] as? NSNumber, bytes.uint64Value > 0 else {
      result(FlutterError(code: "update", message: "Invalid update request", details: nil))
      return
    }
    pending = result
    version = tag
    build = number
    size = bytes.uint64Value
    received = 0
    progress = -1
    approved = false
    do {
      if !started {
        try updater.start()
        started = true
      }
      updater.checkForUpdates()
    } catch {
      failed()
    }
  }

  private var base: String {
    "https://github.com/h0ng95/pocket-time/releases/download/v\(version)"
  }

  func feedURLString(for updater: SPUUpdater) -> String? {
    "\(base)/appcast.xml"
  }

  private func failed() {
    let completion = pending
    pending = nil
    approved = false
    completion?(FlutterError(code: "update", message: "Update stopped", details: nil))
  }

  func show(_ request: SPUUpdatePermissionRequest,
            reply: @escaping (SUUpdatePermissionResponse) -> Void) {
    reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false))
  }

  func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {}

  func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState,
                       reply: @escaping (SPUUserUpdateChoice) -> Void) {
    guard pending != nil, item.versionString == build, item.displayVersionString == version,
          item.contentLength == size,
          item.fileURL?.absoluteString == "\(base)/PocketTime-\(version)-macos.dmg" else {
      reply(.dismiss)
      failed()
      return
    }
    approved = true
    reply(.install)
  }

  func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
  func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}

  func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
    failed()
    acknowledgement()
  }

  func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
    failed()
    acknowledgement()
  }

  func showDownloadInitiated(cancellation: @escaping () -> Void) {
    received = 0
    report(0)
  }

  func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {}

  func showDownloadDidReceiveData(ofLength length: UInt64) {
    received += length
    report(Int(min(size, received) * 100 / size))
  }

  private func report(_ percent: Int) {
    if percent == progress || pending == nil { return }
    progress = percent
    channel.invokeMethod("updateProgress", arguments: percent)
  }

  func showDownloadDidStartExtractingUpdate() { report(100) }
  func showExtractionReceivedProgress(_ progress: Double) {}

  func showReadyToInstallAndRelaunch(_ reply: @escaping (SPUUserUpdateChoice) -> Void) {
    reply(approved && pending != nil ? .install : .dismiss)
  }

  func showInstallingUpdate(withApplicationTerminated terminated: Bool,
                            retryTerminatingApplication: @escaping () -> Void) {
    if !terminated && approved { retryTerminatingApplication() }
  }

  func showUpdateInstalledAndRelaunched(_ relaunched: Bool,
                                       acknowledgement: @escaping () -> Void) {
    if !relaunched { failed() }
    acknowledgement()
  }

  func dismissUpdateInstallation() {
    if pending != nil { failed() }
  }
}
