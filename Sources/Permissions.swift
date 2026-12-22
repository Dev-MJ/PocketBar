import Cocoa

enum PocketPermission: String, CaseIterable {
  case accessibility, screen

  var name: String { self == .accessibility ? L("access") : L("screen") }
  var allowed: Bool {
    self == .accessibility ? AXIsProcessTrusted() : CGPreflightScreenCaptureAccess()
  }

  private var requestKey: String { "permission.requested." + rawValue }

  func explanation(granted: Bool, request: Bool = false) -> NSAlert {
    let alert = NSAlert()
    alert.alertStyle = .informational
    alert.messageText = L(granted ? "granted.title" : "why.title", name)
    alert.informativeText = L(self == .accessibility ? "access.body" : "screen.body")
    if !granted && !request {
      alert.informativeText += "\n\n" + L("enable") + " " + L("permission.retry")
    }
    if !granted {
      let path = (Bundle.main.bundlePath as NSString).abbreviatingWithTildeInPath
      alert.informativeText += "\n\n" + L("permission.running", path)
    }
    alert.addButton(withTitle: L(request ? "permission.request" : "open.settings"))
    alert.addButton(withTitle: L(granted ? "close" : "later")).keyEquivalent = "\u{1b}"
    return alert
  }

  // The first native prompt already offers a route to System Settings.
  // After a denial macOS may suppress that prompt, so retries use the pane directly.
  var needsRequest: Bool {
    !allowed && !UserDefaults.standard.bool(forKey: requestKey)
  }

  func proceed(request: Bool) {
    guard request else {
      openSettings()
      return
    }
    guard needsRequest else { return }
    UserDefaults.standard.set(true, forKey: requestKey)
    switch self {
    case .accessibility:
      let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
      _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    case .screen:
      _ = CGRequestScreenCaptureAccess()
    }
  }

  private func openSettings() {
    let pane = self == .accessibility ? "Privacy_Accessibility" : "Privacy_ScreenCapture"
    NSWorkspace.shared.open(
      URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
  }
}

extension PocketBar {
  func permissionMenu() -> NSMenu {
    let menu = NSMenu()
    for permission in PocketPermission.allCases {
      let status = permission.allowed ? L("granted") : L("needed")
      let action =
        permission == .accessibility ? #selector(self.permission) : #selector(screenAccess)
      menu.addItem(
        withTitle: L("permission.item", permission.name, status), action: action, keyEquivalent: ""
      )
      .target = self
    }
    return menu
  }

  @objc func showPermissions(_ sender: NSButton) {
    permissionMenu().popUp(
      positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 3), in: sender)
  }

  // The setup popover already explains Accessibility. Avoid a second app dialog.
  @objc func continueSetup() {
    panel.close()
    let access = PocketPermission.accessibility
    if !access.allowed { access.proceed(request: access.needsRequest) }
  }

  @objc func permission() { explain(.accessibility) }
  @objc func screenAccess() { explain(.screen) }

  private func explain(_ permission: PocketPermission) {
    let request = permission.needsRequest
    presentPermissionGuide(permission.explanation(granted: permission.allowed, request: request)) {
      permission.proceed(request: request)
    }
  }

  func presentPermissionGuide(_ alert: NSAlert, onContinue: @escaping () -> Void) {
    guard preferences.attachedSheet == nil else { return }
    panel.close()
    let proceed: (NSApplication.ModalResponse) -> Void = { response in
      guard response == .alertFirstButtonReturn else { return }
      onContinue()
    }
    NSApp.activate(ignoringOtherApps: true)
    if preferences.isVisible {
      alert.beginSheetModal(for: preferences, completionHandler: proceed)
    } else {
      proceed(alert.runModal())
    }
  }
}
