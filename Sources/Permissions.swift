import Cocoa

enum PocketPermission: CaseIterable {
  case accessibility, screen

  var name: String { self == .accessibility ? L("access") : L("screen") }
  var allowed: Bool {
    self == .accessibility ? AXIsProcessTrusted() : CGPreflightScreenCaptureAccess()
  }

  func explanation(granted: Bool) -> NSAlert {
    let alert = NSAlert()
    alert.alertStyle = .informational
    alert.messageText = L(granted ? "granted.title" : "why.title", name)
    alert.informativeText = L(self == .accessibility ? "access.body" : "screen.body")
    if !granted {
      alert.informativeText += "\n\n" + L("enable")
    }
    alert.addButton(withTitle: L("open.settings"))
    alert.addButton(withTitle: L(granted ? "close" : "later")).keyEquivalent = "\u{1b}"
    return alert
  }

  func openSettings() {
    let pane: String
    switch self {
    case .accessibility:
      pane = "Privacy_Accessibility"
      if !allowed {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
      }
    case .screen:
      pane = "Privacy_ScreenCapture"
      if !allowed { _ = CGRequestScreenCaptureAccess() }
    }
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

  @objc func permission() { explain(.accessibility) }
  @objc func screenAccess() { explain(.screen) }

  private func explain(_ permission: PocketPermission) {
    presentPermissionGuide(permission.explanation(granted: permission.allowed)) {
      permission.openSettings()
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
