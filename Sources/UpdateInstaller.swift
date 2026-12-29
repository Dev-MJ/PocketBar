import Cocoa
import Sparkle

// The menu click authorizes exactly the version shown to the user.
@MainActor
final class UpdateInstaller: NSObject, SPUUserDriver {
  private lazy var updater = SPUUpdater(
    hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: nil)
  private var started = false
  private var requestedVersion: String?
  private var cancellation: (() -> Void)?
  private let panel = NSAlert()
  private let progress = NSProgressIndicator(frame: NSRect(x: 0, y: 0, width: 280, height: 16))

  func install(_ version: String, currentVersion: String) {
    guard requestedVersion == nil else { return }
    if !started {
      updater.userAgentString = "PocketBar/\(currentVersion)"
      updater.sendsSystemProfile = false
      do {
        try updater.start()
      } catch {
        report(error.localizedDescription)
        return
      }
      started = true
      panel.accessoryView = progress
      let button = panel.addButton(withTitle: L("update.cancel"))
      button.target = self
      button.action = #selector(cancel)
    }
    guard !updater.sessionInProgress else { return }
    requestedVersion = version
    updater.checkForUpdates()
  }

  private func display(_ key: String, cancel: (() -> Void)? = nil) {
    cancellation = cancel
    panel.buttons.first?.isEnabled = cancel != nil
    panel.messageText = L(key, requestedVersion ?? "")
    progress.isIndeterminate = true
    progress.startAnimation(nil)
    panel.layout()
    panel.window.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }

  @objc private func cancel() {
    let action = cancellation
    cancellation = nil
    panel.window.orderOut(nil)
    requestedVersion = nil
    action?()
  }

  private func report(_ detail: String) {
    dismissUpdateInstallation()
    let alert = NSAlert()
    alert.messageText = L("update.failed")
    alert.informativeText = detail
    alert.addButton(withTitle: L("update.releases"))
    alert.addButton(withTitle: L("update.cancel"))
    if alert.runModal() == .alertFirstButtonReturn {
      NSWorkspace.shared.open(UpdateChecker.fallbackURL)
    }
  }

  func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
    reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false))
  }

  func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
    display("update.checking", cancel: cancellation)
  }

  func showUpdateFound(
    with item: SUAppcastItem, state: SPUUserUpdateState,
    reply: @escaping (SPUUserUpdateChoice) -> Void
  ) {
    guard let version = requestedVersion, !item.isInformationOnlyUpdate,
      UpdateInfo(version: version).matches(version: item.displayVersionString, archive: item.fileURL)
    else {
      let wasRequested = requestedVersion != nil
      reply(.dismiss)
      if wasRequested { report(L("update.changed")) }
      return
    }
    reply(.install)
  }

  func showDownloadInitiated(cancellation: @escaping () -> Void) {
    display("update.downloading", cancel: cancellation)
  }

  func showDownloadDidReceiveExpectedContentLength(_ length: UInt64) {
    progress.doubleValue = 0
    progress.maxValue = Double(length)
    progress.isIndeterminate = length == 0
  }

  func showDownloadDidReceiveData(ofLength length: UInt64) {
    progress.increment(by: Double(length))
  }

  func showDownloadDidStartExtractingUpdate() { display("update.installing") }

  func showExtractionReceivedProgress(_ value: Double) {
    progress.maxValue = 1
    progress.isIndeterminate = false
    progress.doubleValue = value
  }

  func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
    reply(requestedVersion == nil ? .dismiss : .install)
  }

  func showInstallingUpdate(
    withApplicationTerminated terminated: Bool, retryTerminatingApplication: @escaping () -> Void
  ) {
    if !terminated { display("update.installing", cancel: nil) }
  }

  func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) {
    report(error.localizedDescription)
    acknowledgement()
  }

  func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) {
    report(error.localizedDescription)
    acknowledgement()
  }

  func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) {
    acknowledgement()
  }

  func dismissUpdateInstallation() {
    cancellation = nil
    requestedVersion = nil
    progress.stopAnimation(nil)
    panel.window.orderOut(nil)
  }

  func showUpdateReleaseNotes(with data: SPUDownloadData) {}
  func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}
}
