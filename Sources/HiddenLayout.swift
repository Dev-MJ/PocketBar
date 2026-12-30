import Cocoa

extension PocketBar {
  @objc func setHidden(_ sender: NSButton) {
    guard let key = sender.identifier?.rawValue, extras.contains(where: { $0.key == key })
    else { return }
    hidden.set(key, hidden: sender.state == .on)
    #if !UX_TEST
      UserDefaults.standard.set(hidden.keys.sorted(), forKey: "hiddenItemKeys")
    #endif
    guard preferences.isVisible else { return }
    let restoreFocus = preferences.firstResponder === sender
    showSettings(refresh: true)
    if restoreFocus, let list = preferences.contentView?.subviews.compactMap({ $0 as? NSScrollView }).first,
      let checkbox = list.documentView?.subviews.first(where: { $0.identifier == sender.identifier })
    {
      preferences.makeFirstResponder(checkbox)
    }
  }

  @objc func appLaunched(_ notification: Notification) {
    guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
      as? NSRunningApplication, app.processIdentifier != getpid(),
      app.activationPolicy != .prohibited else { return }
    scheduleHiddenCheck()
  }

  // Some apps expose no AXExtrasMenuBar at all when launched behind a wide
  // divider. Re-read the real, expanded row after login bursts or display changes.
  @objc func scheduleHiddenCheck() {
    guard folded || scanning else { return }
    layoutCheck?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self, self.folded || self.scanning else { return }
      guard !self.scanning, !self.placingSpacers, !self.presenting, !self.closingGroups, !self.revealing,
        !self.trackingMenu, !self.panel.isShown, NSEvent.pressedMouseButtons == 0
      else {
        self.scheduleHiddenCheck()
        return
      }
      self.unfoldTemporarily(animated: false)
      self.fold()
    }
    layoutCheck = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
  }
}
