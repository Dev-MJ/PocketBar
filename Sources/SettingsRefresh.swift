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
      let divider = marker.button?.window, let window = toggle.button?.window,
      let screen = window.screen, divider.screen == screen,
      divider.frame.maxY == screen.frame.maxY, window.frame.maxY == screen.frame.maxY,
      divider.frame.maxX <= window.frame.minX + 1,
      let primary = NSScreen.screens.first,
      AXIsProcessTrusted()
    else { return }
    let id = UUID()
    let edge = divider.frame
    let slot = window.frame
    refreshID = id
    guard
      let bounds = CaptureBounds.menuBar(
        screen: screen.frame, primaryTop: primary.frame.maxY,
        slot: slot)
    else {
      refreshID = nil
      return
    }
    let apps = NSWorkspace.shared.runningApplications.filter {
      $0.processIdentifier > 0 && $0.processIdentifier != getpid()
    }
    let rightArea = screen.auxiliaryTopRightArea
    let screensInfo = NSScreen.screens.map { (frame: $0.frame, notched: $0.auxiliaryTopRightArea != nil) }
    let primaryTop = primary.frame.maxY
    let knownKeys = knownNotchHiddenKeys
    DispatchQueue.global(qos: .utility).async {
      let allItems = Extra.scanAll(apps, screen: bounds)
      let localLeft = allItems.filter { $0.rect.minX < edge.minX }
      let activeRightMenuArea = rightArea.map {
        CGRect(x: $0.minX, y: bounds.minY, width: max(0, $0.maxX - $0.minX), height: bounds.height)
      }
      let mirror =
        rightArea != nil
        ? Extra.mirrorPlan(
          allItems: allItems, localLeftCount: localLeft.count, screens: screensInfo,
          primaryTop: primaryTop, activeRightArea: activeRightMenuArea, dividerX: edge.minX,
          dividerWidth: edge.width, pocketWidth: slot.width)
        : nil
      let items: [Extra]
      if let mirror {
        items = mirror.items
      } else if let rightArea, edge.minX < rightArea.minX {
        items = localLeft + allItems.filter { $0.rect.minX >= edge.minX && knownKeys.contains($0.key) }
      } else {
        items = localLeft
      }
      DispatchQueue.main.async {
        guard self.refreshID == id else { return }
        let valid = {
          self.preferences.isVisible && !self.folded && !self.scanning
            && divider.frame == edge && window.frame == slot && window.screen == screen
            && divider.screen == screen && NSEvent.pressedMouseButtons == 0
        }
        guard valid() else {
          self.refreshID = nil
          return
        }
        let area =
          mirror?.area
          ?? CaptureBounds.captureArea(
            menu: bounds, rightArea: rightArea, dividerX: edge.minX)
        let changed = !items.elementsEqual(self.extras) { a, b in
          a.key == b.key && a.rect == b.rect && a.name == b.name && CFEqual(a.element, b.element)
        }
        let needsRetry = self.extras.contains {
          ($0.snapshot == nil || $0.usingCachedSnapshot)
            && CaptureBounds.capturableRect($0.captureRect ?? $0.rect, in: area) != nil
        }
        guard changed || (needsRetry && CGPreflightScreenCaptureAccess()) else {
          self.refreshID = nil
          return
        }
        self.captureIcons(
          items, menu: bounds, area: area, mirror: mirror != nil,
          activeArea: activeRightMenuArea, valid: valid) { captured in
          guard self.refreshID == id else { return }
          self.refreshID = nil
          guard valid() else { return }
          let updated = self.snapshotCache.resolve(
            captured, allowed: CGPreflightScreenCaptureAccess())
          let recovered = zip(self.extras, updated).contains { old, new in
            (old.snapshot == nil || old.usingCachedSnapshot)
              && new.snapshot != nil && !new.usingCachedSnapshot
          }
          guard changed || recovered else { return }
          self.extras = updated
          self.showSettings(refresh: true)
        }
      }
    }
  }
}
