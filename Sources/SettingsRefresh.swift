import Cocoa

extension PocketBar {
  // Hidden status items report stale AX positions. Watch the layout only while
  // settings has the real items unfolded, without changing the fold state.
  func watchSettings() {
    stopWatchingSettings()
    guard !testing else { return }
    let timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
      self?.refreshSettings()
    }
    timer.tolerance = 0.15
    settingsTimer = timer
    // A Command-drag may end outside PocketBar. Wait for MenuBarAgent to settle.
    dragMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
      guard let self, let screen = self.toggle.button?.window?.screen,
        event.modifierFlags.contains(.command)
          || abs(NSEvent.mouseLocation.y - screen.frame.maxY) < 50
      else { return }
      self.after(0.35) { [weak self] in self?.refreshSettings() }
    }
  }

  func stopWatchingSettings() {
    settingsTimer?.invalidate()
    settingsTimer = nil
    if let dragMonitor {
      NSEvent.removeMonitor(dragMonitor)
      self.dragMonitor = nil
    }
    refreshID = nil
  }

  private func refreshSettings() {
    guard settingsTimer != nil, preferences.isVisible, !preferences.isMiniaturized,
      !folded, !scanning, refreshID == nil, NSEvent.pressedMouseButtons == 0,
      let edge = marker.button?.window?.frame, let window = toggle.button?.window,
      edge.maxX <= window.frame.minX + 1, let screen = window.screen,
      let primary = NSScreen.screens.first,
      AXIsProcessTrusted()
    else { return }
    let id = UUID()
    refreshID = id
    guard
      let bounds = CaptureBounds.menuBar(
        screen: screen.frame, primaryTop: primary.frame.maxY,
        slot: window.frame)
    else {
      refreshID = nil
      return
    }
    let apps = NSWorkspace.shared.runningApplications.filter {
      $0.processIdentifier > 0 && $0.processIdentifier != getpid()
    }
    DispatchQueue.global(qos: .utility).async {
      let items = Extra.scan(apps, before: edge.minX, screen: bounds)
      DispatchQueue.main.async {
        guard self.refreshID == id else { return }
        let valid = {
          self.preferences.isVisible && !self.folded && !self.scanning
            && self.marker.button?.window?.frame == edge && NSEvent.pressedMouseButtons == 0
        }
        guard valid() else {
          self.refreshID = nil
          return
        }
        let changed = !items.elementsEqual(self.extras) { a, b in
          a.key == b.key && a.rect == b.rect && a.name == b.name && CFEqual(a.element, b.element)
        }
        guard
          changed
            || (self.extras.contains(where: { $0.snapshot == nil })
              && CGPreflightScreenCaptureAccess())
        else {
          self.refreshID = nil
          return
        }
        Extra.capture(items, screen: bounds) { updated in
          guard self.refreshID == id else { return }
          self.refreshID = nil
          guard valid(), changed || updated.contains(where: { $0.snapshot != nil }) else { return }
          self.extras = updated
          self.showSettings(refresh: true)
        }
      }
    }
  }
}
