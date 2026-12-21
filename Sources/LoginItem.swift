import Cocoa
import ServiceManagement

extension PocketBar {
  func loginItemControls() -> NSStackView {
    let row = NSStackView()
    let checkbox = NSButton(
      checkboxWithTitle: L("login"), target: self, action: #selector(changeLoginItem(_:)))
    let settings = NSButton(
      title: L("login.approval"), target: self, action: #selector(openLoginItems))
    row.addArrangedSubview(checkbox)
    row.addArrangedSubview(settings)
    loginCheckbox = checkbox
    loginSettings = settings
    refreshLoginItem()
    return row
  }

  private func refreshLoginItem() {
    guard let loginCheckbox else { return }
    let status = SMAppService.mainApp.status
    loginCheckbox.allowsMixedState = status == .requiresApproval
    loginCheckbox.state = status == .requiresApproval ? .mixed : status == .enabled ? .on : .off
    loginSettings?.isHidden = status != .requiresApproval
  }

  func windowDidBecomeKey(_ notification: Notification) {
    if notification.object as? NSWindow === preferences { refreshLoginItem() }
  }

  @objc private func openLoginItems() {
    SMAppService.openSystemSettingsLoginItems()
  }

  @objc private func changeLoginItem(_ sender: NSButton) {
    let service = SMAppService.mainApp
    defer { refreshLoginItem() }
    do {
      if service.status == .requiresApproval {
        try service.unregister()
      } else if sender.state == .on {
        try service.register()
      } else {
        try service.unregister()
      }
    } catch {
      let alert = NSAlert(error: error)
      alert.messageText = L("login.error")
      alert.beginSheetModal(for: preferences)
    }
  }
}
