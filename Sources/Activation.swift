import Cocoa

extension PocketBar {
  // Move the originals during the opening animation, underneath the captured
  // rows. Keep the existing spacers in place so closing needs no placement probe.
  func prepareActivation(anchor: NSWindow) {
    guard !extras.isEmpty, !placingSpacers else { return }
    reveal.holdForActivation(anchor: anchor, replica: notchPocket.visibleFrame,
      glyph: toggle.button?.image) {
      self.pocketPress.pinned = true
      self.notchPocket.pinned = true
      self.revealing = true
      for spacer in self.spacers { spacer.length = 0 }
      self.marker.length = 12
    }
  }

  func endReveal() {
    reveal.finishMenu { [weak self] in
      guard let self else { return }
      self.pocketPress.pinned = false
      self.notchPocket.pinned = false
      self.pocketPress.sync()
      self.notchPocket.update(self.toggle.button)
    }
    guard revealing else { return }
    revealing = false
    guard let plan = targetPlan else { return }
    for slot in [marker] + spacers { slot.length = plan.length }
  }

  @objc func activate(_ button: NSButton) {
    guard presenting, folded, !trackingMenu, extras.indices.contains(button.tag) else { return }
    activeMenuPID = nil
    restartCollapseTimer()
    let item = extras[button.tag]
    let anchor = button.window?.convertToScreen(button.convert(button.bounds, to: nil))
    if let anchor, let source = item.menuElement ?? Extra.menuChild(item.element),
      showAnchored(Extra.menuItems(source), below: anchor)
    {
      return
    }

    // Only an unusually early click should need to wait for MenuBarAgent.
    let ticket = generation
    let deadline = CACurrentMediaTime() + 0.5
    func pressWhenReady() {
      guard self.presenting, self.generation == ticket,
        let slot = self.toggle.button?.window, let screen = slot.screen,
        let top = NSScreen.screens.first?.frame.maxY,
        let menu = CaptureBounds.menuBar(screen: screen.frame, primaryTop: top, slot: slot.frame)
      else { return }
      if self.revealing && Extra.frame(of: item.element, screen: menu) != nil {
        self.open(item, below: menu, primaryTop: top)
      } else if CACurrentMediaTime() < deadline {
        self.after(1.0 / 60, pressWhenReady)
      } else {
        NSSound.beep()
      }
    }
    pressWhenReady()
  }

  // Some apps position a floating window relative to their live status item.
  // Close our list but leave the item in place until that window disappears.
  // Standard popup menus (NSMenu) already float above our panels and close on
  // outside clicks, so keep our list and selected icon visible instead.
  private func open(_ item: Extra, below menu: CGRect, primaryTop: CGFloat) {
    var pid: pid_t = 0
    AXUIElementGetPid(item.element, &pid)
    var list = panel.contentViewController?.view.window?.frame ?? .zero
    list.origin.y = primaryTop - list.maxY
    let menuLevel = NSWindow.Level.popUpMenu.rawValue
    func popups() -> [(CGWindowID, CGRect)] {
      guard pid > 0, pid != getpid(),
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]]
      else { return [] }
      return windows.compactMap { window in
        guard window[kCGWindowOwnerPID as String] as? pid_t == pid,
          let level = window[kCGWindowLayer as String] as? Int,
          level > 0, level < menuLevel,
          let bounds = window[kCGWindowBounds as String] as? NSDictionary,
          var rect = CGRect(dictionaryRepresentation: bounds),
          rect.maxX > menu.minX, rect.minX < menu.maxX, rect.maxY > menu.maxY,
          abs(rect.minY - menu.maxY) <= 16 || rect.intersects(list),
          let id = window[kCGWindowNumber as String] as? CGWindowID
        else { return nil }
        rect.origin.y = primaryTop - rect.maxY
        return (id, rect)
      }
    }
    let existing = Set(popups().map(\.0))
    guard item.open() else { NSSound.beep(); return }
    let ticket = generation
    let deadline = CACurrentMediaTime() + 0.35
    func check(_ popup: CGWindowID? = nil) {
      guard self.generation == ticket else { return }
      if let popup {
        let windows = CGWindowListCopyWindowInfo(.optionIncludingWindow, popup) as? [[String: Any]]
        if windows?.first?[kCGWindowIsOnscreen as String] as? Bool == true {
          if let bounds = windows?.first?[kCGWindowBounds as String] as? NSDictionary,
            var frame = CGRect(dictionaryRepresentation: bounds) {
            frame.origin.y = primaryTop - frame.maxY
            self.popupFrames[popup] = frame
          }
          self.after(0.15) { check(popup) }
        } else {
          self.popupFrames.removeValue(forKey: popup)
          if self.popupFrames.isEmpty {
            if !self.presenting {
              self.dismissGroups(animated: false)
            } else if let restore = self.shiftedPanelOrigin,
              CACurrentMediaTime() <= restore.until,
              let window = self.panel.contentViewController?.view.window
            {
              window.setFrameOrigin(restore.origin)
              self.shiftedPanelOrigin = nil
            }
          }
        }
      } else if !self.presenting || self.trackingMenu {
        return
      } else if let (id, frame) = popups().first(where: { !existing.contains($0.0) }) {
        if self.activeMenuPID == pid { self.activeMenuPID = nil }
        self.popupFrames[id] = frame
        self.dismissGroups()
        self.after(0.15) { check(id) }
      } else if !self.activeMenuFrames(for: pid).isEmpty {
        self.activeMenuPID = pid
      } else if CACurrentMediaTime() < deadline {
        self.after(0.05) { check() }
      }
    }
    check()
  }

  func activeMenuFrames(for pid: pid_t) -> [CGRect] {
    guard pid > 0, pid != getpid(),
      let primaryTop = NSScreen.screens.first?.frame.maxY,
      let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]]
    else { return [] }
    let menuLevel = NSWindow.Level.popUpMenu.rawValue
    return windows.compactMap { window in
      guard window[kCGWindowOwnerPID as String] as? pid_t == pid,
        let level = window[kCGWindowLayer as String] as? Int, level >= menuLevel,
        let bounds = window[kCGWindowBounds as String] as? NSDictionary,
        var rect = CGRect(dictionaryRepresentation: bounds),
        !rect.isEmpty
      else { return nil }
      rect.origin.y = primaryTop - rect.maxY
      return rect
    }
  }

  func prunePopups() {
    guard !popupFrames.isEmpty else { return }
    let primaryTop = NSScreen.screens.first?.frame.maxY
    for id in Array(popupFrames.keys) {
      let windows = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]]
      guard let info = windows?.first,
        info[kCGWindowIsOnscreen as String] as? Bool == true
      else {
        popupFrames.removeValue(forKey: id)
        continue
      }
      if let primaryTop,
        let bounds = info[kCGWindowBounds as String] as? NSDictionary,
        var frame = CGRect(dictionaryRepresentation: bounds)
      {
        frame.origin.y = primaryTop - frame.maxY
        popupFrames[id] = frame
      }
    }
  }
}
