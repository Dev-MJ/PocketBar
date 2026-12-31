import Cocoa

extension PocketBar {
  var nativeIndices: [Int] {
    extras.indices.filter { menuKeys.contains(extras[$0].key) }
  }

  // Make room in the real status area so adjacent items stay visible.
  // Keep the pocket glyph at the right edge as the item grows to the left.
  private func reserveInlineSpace(_ width: CGFloat) {
    guard inlineWidth != width, let button = toggle.button else { return }
    inlineWidth = width
    pocketPress.reservedWidth = width
    toggle.length = Self.toggleWidth + width
    pocketIcon.render(on: button, leadingSpace: width)
  }

  // Other status items (for example a changing clock) can move our slot
  // after expansion. Keep the strip beside the native pocket glyph.
  @objc func alignInlineBar() {
    guard presenting, !revealing, let bar = inlineBar, let slot = toggle.button?.window,
      let screen = slot.screen, slot.frame.maxY == screen.frame.maxY,
      screen.frame.contains(slot.frame)
    else { return }
    let edge = slot.frame.minX + inlineWidth - inlineOffset
    bar.setFrameOrigin(NSPoint(x: edge - bar.frame.width, y: slot.frame.minY))
  }

  func presentGroups() {
    guard !presenting, folded, let button = toggle.button,
      let anchor = button.window, let screen = anchor.screen
    else { return }
    if closingGroups {
      presenting = true
      groupScreen = screen.frame
      updateToggle()
      closingGroups = false
      transition.run(opening: true)
      observeOutsideClicks()
      restartCollapseTimer()
      return
    }
    prunePopups()
    let sameScreen = groupScreen == screen.frame
    if !popupFrames.isEmpty || (revealing && sameScreen) {
      presenting = true
      groupScreen = screen.frame
      updateToggle()
      // Reuse the covered row. Reserving the slots again would move live popups.
      if hits.count < extras.count {
        show()
        if !popupFrames.isEmpty { avoidPopups(on: screen) }
      }
      inlineBar?.orderFrontRegardless()
      restartCollapseTimer()
      return
    }
    if revealing {
      dismissGroups(animated: false)
    }
    presenting = true
    groupScreen = screen.frame
    updateToggle()
    // The status slot may still be shrinking after a close. The press surface
    // stays on the pocket glyph throughout that animation.
    let glyph = pocketPress.window
    let right = glyph?.isVisible == true && glyph?.screen == screen
      ? glyph!.frame.minX : anchor.frame.minX
    let leftBoundary = blankSpace.leftBoundary(on: screen)
    // Keep the existing status items between the active spacer and the pocket clear
    // of the active application's menus and the camera housing as they shift.
    // An off-screen single divider (length 10000) still tracks its right edge at
    // `maxX` next to the pocket even though `occlusionState` is not `.visible`.
    let divider = dividerWindows.filter {
      !$0.frame.isEmpty && $0.frame.width > 30
        && abs($0.frame.maxY - screen.frame.maxY) <= 2 && $0.frame.maxX <= right + 1
    }.max { $0.frame.maxX < $1.frame.maxX }
    let spacerEdge = divider.flatMap {
      $0.frame.maxX > screen.frame.minX && $0.frame.maxX <= screen.frame.maxX
        ? $0.frame.maxX : nil
    }
    let layout = CaptureBounds.inlineBudget(
      screenWidth: screen.frame.width, right: right, leftBoundary: leftBoundary,
      spacerEdge: spacerEdge)
    // MenuBarAgent mirrors the widened slot on every display. Leave room
    // for the pocket on the narrowest notched menu bar as well.
    let available = NSScreen.screens.compactMap { $0.auxiliaryTopRightArea?.width }.min()
    let budget = CaptureBounds.effectiveInlineBudget(
      layout: (layout.budget, layout.reserveSpace),
      onNotchedScreen: screen.auxiliaryTopRightArea != nil,
      narrowestNotchRightWidth: available,
      rightOffsetFromScreenEnd: screen.frame.maxX - right)
    var width: CGFloat = 0
    for i in nativeIndices {
      let w = extras[i].width
      guard width + w <= budget else { continue }
      hits[i] = CGRect(x: width, y: 0, width: w, height: anchor.frame.height)
      width += w
    }
    if width > 0 {
      if layout.reserveSpace {
        reserveInlineSpace(width)
      }
      inlineOffset = max(0, right - layout.anchorRight)
      let frame = CGRect(
        x: layout.anchorRight - width, y: anchor.frame.minY, width: width,
        height: anchor.frame.height)
      let bar = MenuStripPanel(
        contentRect: frame, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered,
        defer: false)
      bar.isOpaque = false
      bar.backgroundColor = .clear
      bar.hasShadow = false
      bar.animationBehavior = .none
      bar.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
      bar.collectionBehavior = [.transient, .fullScreenAuxiliary, .ignoresCycle]
      let view = NSView(frame: CGRect(origin: .zero, size: frame.size))
      view.wantsLayer = true
      bar.contentView = view
      for i in hits.keys.sorted() {
        let item = extras[i]
        let cell = IconButton(
          image: item.displayImage, target: self, action: #selector(activate(_:)))
        cell.tag = i
        cell.isBordered = false
        cell.imageScaling = .scaleProportionallyDown
        cell.imagePosition = .imageOnly
        guard let box = hits[i] else { continue }
        cell.frame = box
        cell.toolTip = item.name
        cell.setAccessibilityLabel(item.name)
        view.addSubview(cell)
      }
      bar.setFrame(frame, display: false)
      inlineBar = bar
    }
    prepareActivation(anchor: anchor)
    if extras.isEmpty || hits.count < extras.count { show() }
    transition.iconDelay = inlineWidth > 0 ? 0.55 : 0
    transition.attach(
      strip: inlineBar, content: panel.isShown ? panel.contentViewController?.view : nil)
    transition.run(opening: true)
    inlineBar?.orderFrontRegardless()
    observeOutsideClicks()
    restartCollapseTimer()
  }

  private func avoidPopups(on screen: NSScreen) {
    shiftedPanelOrigin = nil
    guard let window = panel.contentViewController?.view.window else { return }
    let frame = window.frame
    let occupied = popupFrames.values
    guard occupied.contains(where: { $0.intersects(frame) }) else { return }
    for popup in occupied {
      for x in [popup.maxX + 6, popup.minX - frame.width - 6] {
        let candidate = frame.offsetBy(dx: x - frame.minX, dy: 0)
        if screen.frame.contains(candidate), !occupied.contains(where: { $0.intersects(candidate) }) {
          shiftedPanelOrigin = (frame.origin, CACurrentMediaTime() + 0.45)
          window.setFrameOrigin(candidate.origin)
          return
        }
      }
    }
  }

  private func observeOutsideClicks() {
    let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    // The status button may receive the same click via MenuBarAgent on mouse-up.
    // Ignore clicks inside the toggle so the mouse-up cannot reopen it.
    if let monitor = NSEvent.addGlobalMonitorForEvents(
      matching: clicks,
      handler: { [weak self] event in
        guard let self, self.presenting, !self.trackingMenu else { return }
        let point = event.screenPoint ?? NSEvent.mouseLocation
        guard !self.pointerOverGroups(at: point) else { return }
        self.dismissGroups()
      })
    {
      clickMonitors.append(monitor)
    }
    if let monitor = NSEvent.addLocalMonitorForEvents(
      matching: clicks,
      handler: { [weak self] event in
        guard let self, self.presenting, !self.trackingMenu, let window = event.window,
          window !== self.toggle.button?.window, window !== self.pocketPress.window
        else { return event }
        if window === self.inlineBar || window === self.panel.contentViewController?.view.window {
          var hit = window.contentView?.hitTest(event.locationInWindow)
          while let view = hit {
            if view is NSControl { return event }
            hit = view.superview
          }
        }
        self.dismissGroups()
        return event
      })
    {
      clickMonitors.append(monitor)
    }
  }

  func restartCollapseTimer() {
    collapseTimer?.invalidate()
    collapseTimer = nil
    guard presenting, collapseSeconds > 0, !trackingMenu else { return }
    // MenuBarAgent hosts the status button separately from our panels.
    // Use screen coordinates so the spaces between buttons count as well.
    var outsideSince: TimeInterval?
    collapseTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) {
      [weak self] timer in
      guard let self, self.presenting else {
        timer.invalidate()
        return
      }
      if self.trackingMenu || self.pointerOverGroups() {
        outsideSince = nil
        return
      }
      let now = ProcessInfo.processInfo.systemUptime
      guard let start = outsideSince else {
        outsideSince = now
        return
      }
      if now - start >= Double(self.collapseSeconds) { self.dismissGroups() }
    }
  }

  private func pointerOverGroups(at point: CGPoint = NSEvent.mouseLocation) -> Bool {
    let popover = panel.isShown ? panel.contentViewController?.view.window : nil
    if [pocketPress.window, toggle.button?.window, inlineBar, popover].contains(where: { window in
      guard let window, window.isVisible else { return false }
      return NSMouseInRect(point, window.frame, false)
    }) {
      return true
    }
    // Keep the group alive while moving the cursor across always-visible icons
    // positioned between the inline bar (left of the divider) and the pocket.
    if let bar = inlineBar, bar.isVisible, let slot = toggle.button?.window, slot.isVisible,
      bar.frame.maxX < slot.frame.minX
    {
      let bridge = CGRect(
        x: bar.frame.maxX, y: bar.frame.minY,
        width: slot.frame.minX - bar.frame.maxX, height: bar.frame.height)
      if NSMouseInRect(point, bridge, false) { return true }
    }
    if let pid = activeMenuPID {
      let frames = activeMenuFrames(for: pid)
      if frames.contains(where: { NSMouseInRect(point, $0, false) }) { return true }
      if frames.isEmpty { activeMenuPID = nil }
    }
    return false
  }

  func cancelAutoFoldTimer() {
    autoFoldActive = false
    autoFoldTimer?.invalidate()
    autoFoldTimer = nil
  }

  func restartAutoFoldTimer() {
    autoFoldTimer?.invalidate()
    autoFoldTimer = nil
    guard autoFoldActive, !folded, collapseSeconds > 0, !testing else { return }
    var outsideSince: TimeInterval?
    autoFoldTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) {
      [weak self] timer in
      guard let self, self.autoFoldActive, !self.folded, self.collapseSeconds > 0 else {
        timer.invalidate()
        return
      }
      let busy =
        self.scanning || self.trackingMenu || self.preferences.isVisible || self.panel.isShown
        || NSEvent.pressedMouseButtons != 0 || NSEvent.modifierFlags.contains(.command)
        || self.pointerInMenuBar()
      if busy {
        outsideSince = nil
        return
      }
      let now = ProcessInfo.processInfo.systemUptime
      guard let start = outsideSince else {
        outsideSince = now
        return
      }
      if now - start >= Double(self.collapseSeconds) {
        self.cancelAutoFoldTimer()
        self.fold()
      }
    }
  }

  private func pointerInMenuBar(at point: CGPoint = NSEvent.mouseLocation) -> Bool {
    NSScreen.screens.contains { screen in
      point.x >= screen.frame.minX && point.x <= screen.frame.maxX
        && point.y >= screen.frame.maxY - 48 && point.y <= screen.frame.maxY
    }
  }

  @objc func changeCollapseInterval(_ sender: NSPopUpButton) {
    guard let value = sender.selectedItem?.tag else { return }
    collapseSeconds = value
    UserDefaults.standard.set(value, forKey: "collapseSeconds")
    restartCollapseTimer()
    restartAutoFoldTimer()
  }

  @objc func changeTintMode(_ sender: NSPopUpButton) {
    guard let tag = sender.selectedItem?.tag, IconTintMode.allCases.indices.contains(tag) else {
      return
    }
    iconTintMode = IconTintMode.allCases[tag]
    if !testing { IconTint.saveMode(iconTintMode) }
    tintColorWell?.isHidden = iconTintMode != .custom
    refreshPreviewTint()
  }

  @objc func changeTintColor(_ sender: NSColorWell) {
    iconTintColor = sender.color
    if !testing { IconTint.saveColor(iconTintColor) }
    refreshPreviewTint()
  }

  private func refreshPreviewTint() {
    for (view, item) in previewViews {
      view.image = item.extraBarImage(mode: iconTintMode)
      view.contentTintColor = item.extraBarTintColor(mode: iconTintMode, customColor: iconTintColor)
    }
  }

  func dismissGroups() {
    activeMenuPID = nil
    shiftedPanelOrigin = nil
    if popupFrames.isEmpty {
      dismissGroups(animated: true)
    } else {
      // Only hide the list. A live popup still owns the status item position.
      presenting = false
      collapseTimer?.invalidate()
      transition.reset()
      inlineBar?.orderOut(nil)
      panel.close()
      updateToggle()
    }
  }

  func dismissGroups(animated: Bool) {
    if closingGroups && animated { return }
    for monitor in clickMonitors { NSEvent.removeMonitor(monitor) }
    clickMonitors.removeAll()
    collapseTimer?.invalidate()
    collapseTimer = nil
    let animate = presenting && animated
    if presenting || !popupFrames.isEmpty { generation += 1 }
    popupFrames.removeAll()
    activeMenuPID = nil
    shiftedPanelOrigin = nil
    trackingMenu = false
    presenting = false
    update()
    if animate {
      closingGroups = true
      transition.run(opening: false) { [weak self] in self?.finishClosingGroups() }
    } else {
      finishClosingGroups()
    }
  }

  private func finishClosingGroups() {
    endReveal()
    groupScreen = nil
    closingGroups = false
    hits.removeAll()
    inlineBar?.orderOut(nil)
    inlineBar = nil
    inlineOffset = 0
    reserveInlineSpace(0)
    if panel.isShown { panel.close() }
    transition.reset()
  }

  func windowWillClose(_ notification: Notification) {
    guard notification.object as? NSWindow === preferences else { return }
    accessTimer?.invalidate()
    stopWatchingSettings()
    if returnToFolded && !scanning && !folded { fold() }
    returnToFolded = false
  }

  func popoverDidClose(_ notification: Notification) {
    guard presenting, !trackingMenu else { return }
    if popupFrames.isEmpty { dismissGroups(animated: false) } else { dismissGroups() }
  }

  @objc func settings() {
    pocketPress.cancelReplica()
    if folded && !extras.isEmpty {
      knownNotchHiddenKeys = Set(extras.map(\.key))
    }
    if !preferences.isVisible { returnToFolded = folded }
    unfoldTemporarily()
    let ticket = generation
    after(0.65) {
      guard self.generation == ticket else { return }
      self.fold(configure: true)
    }
  }

  @objc func setPlacement(_ sender: NSSegmentedControl) {
    guard extras.indices.contains(sender.tag) else { return }
    let key = extras[sender.tag].key
    if sender.selectedSegment == 1 { menuKeys.insert(key) } else { menuKeys.remove(key) }
    #if !UX_TEST
      UserDefaults.standard.set(Array(menuKeys), forKey: "menuKeys")
    #endif
  }

  func showSettings(refresh: Bool = false) {
    let w = preferences
    let oldTop = w.frame.maxY
    let oldList = w.contentView?.subviews.compactMap { $0 as? NSScrollView }.first
    let scrollOffset =
      oldList.map { max(0, ($0.documentView?.frame.height ?? 0) - $0.contentView.bounds.maxY) } ?? 0
    w.title = L("settings.title")
    let root = NSStackView()
    root.orientation = .vertical
    root.alignment = .leading
    root.spacing = 12
    root.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
    func text(_ title: String, heading: Bool = false) {
      let label = NSTextField(labelWithString: title)
      label.font = .systemFont(ofSize: heading ? 16 : 12, weight: heading ? .semibold : .regular)
      label.textColor = heading ? .labelColor : .secondaryLabelColor
      root.addArrangedSubview(label)
    }
    text(L("location"), heading: true)
    let blocked = extras.indices.filter { !hidden.keys.contains(extras[$0].key) }
    text(L("location.tip"))
    if !blocked.isEmpty {
      let warning = NSTextField(labelWithString: L("hide.blocked", blocked.count))
      warning.font = .systemFont(ofSize: 13, weight: .semibold)
      root.addArrangedSubview(warning)
    }
    accessTimer?.invalidate()
    let access = AXIsProcessTrusted()
    let capture = CGPreflightScreenCaptureAccess()
    if !testing {
      accessTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
        guard let self, self.preferences.isVisible else {
          timer.invalidate()
          return
        }
        guard self.preferences.attachedSheet == nil else { return }
        if access != AXIsProcessTrusted() || capture != CGPreflightScreenCaptureAccess() {
          self.showSettings(refresh: true)
        }
      }
    }
    if !access && !testing {
      text(L("location.access"))
    } else if extras.isEmpty {
      text(L("access.enabled"))
      text(L("location.empty"))
    }
    if !capture {
      text(L("location.capture"))
    } else if extras.contains(where: { $0.snapshot == nil }) {
      text(L("location.fallback"))
    }
    previewViews.removeAll()
    if !extras.isEmpty {
      let scroll = NSScrollView()
      scroll.hasVerticalScroller = extras.count > 7
      scroll.autohidesScrollers = true
      scroll.drawsBackground = false
      let height = extras.count * 44
      let list = NSView(frame: NSRect(x: 0, y: 0, width: 456, height: height))
      for (i, item) in extras.enumerated() {
        let y = height - 44 * (i + 1)
        let needsMove = !hidden.keys.contains(item.key)
        if needsMove {
          let highlight = NSBox(frame: NSRect(x: 0, y: y + 2, width: 456, height: 40))
          highlight.boxType = .custom
          highlight.cornerRadius = 8
          highlight.fillColor = NSColor.systemOrange.withAlphaComponent(0.14)
          highlight.borderColor = NSColor.systemOrange.withAlphaComponent(0.55)
          highlight.borderWidth = 1
          highlight.setAccessibilityElement(false)
          list.addSubview(highlight)
        }
        let checkbox = NSButton(
          checkboxWithTitle: "", target: self, action: #selector(setHidden(_:)))
        checkbox.identifier = NSUserInterfaceItemIdentifier(item.key)
        checkbox.state = needsMove ? .off : .on
        checkbox.toolTip = L("hide.item", item.name)
        checkbox.setAccessibilityLabel(checkbox.toolTip)
        checkbox.frame = NSRect(x: 7, y: y + 11, width: 22, height: 22)
        list.addSubview(checkbox)
        let preview = NSImageView(frame: NSRect(x: 26, y: y + 7, width: 50, height: 30))
        preview.image = item.extraBarImage(mode: iconTintMode)
        preview.contentTintColor = item.extraBarTintColor(
          mode: iconTintMode, customColor: iconTintColor)
        previewViews.append((preview, item))
        list.addSubview(preview)
        let name = NSTextField(labelWithString: item.name)
        name.lineBreakMode = .byTruncatingTail
        name.toolTip = item.name
        name.frame = NSRect(x: 84, y: y + 11, width: 0, height: 21)
        list.addSubview(name)
        let control = NSSegmentedControl(
          labels: [L("extra"), L("inline")], trackingMode: .selectOne, target: self,
          action: #selector(setPlacement(_:)))
        control.tag = i
        control.setAccessibilityLabel(item.name)
        control.selectedSegment = menuKeys.contains(item.key) ? 1 : 0
        let width = max(168, ceil(control.fittingSize.width))
        control.frame = NSRect(x: 448 - width, y: CGFloat(y + 8), width: width, height: 28)
        name.frame.size.width = control.frame.minX - name.frame.minX - 6
        control.isHidden = needsMove
        list.addSubview(control)
        if needsMove {
          let move = NSTextField(labelWithString: L("hide.move"))
          move.font = .systemFont(ofSize: 12, weight: .semibold)
          move.alignment = .right
          move.frame = NSRect(x: control.frame.minX, y: CGFloat(y + 13), width: width - 4, height: 18)
          move.setAccessibilityLabel(item.name + " " + L("hide.move"))
          list.addSubview(move)
        }
      }
      scroll.documentView = list
      scroll.widthAnchor.constraint(equalToConstant: 480).isActive = true
      scroll.heightAnchor.constraint(equalToConstant: CGFloat(min(height, 308))).isActive = true
      root.addArrangedSubview(scroll)

    }
    let timing = NSStackView()
    timing.addArrangedSubview(NSTextField(labelWithString: L("auto")))
    let interval = NSPopUpButton()
    for seconds in [5, 10, 15, 30, 60, 0] {
      interval.addItem(withTitle: seconds == 0 ? L("never") : L("delay", seconds))
      interval.lastItem?.tag = seconds
    }
    interval.selectItem(withTag: collapseSeconds)
    interval.target = self
    interval.action = #selector(changeCollapseInterval(_:))
    timing.addArrangedSubview(interval)
    root.addArrangedSubview(timing)
    let tintRow = NSStackView()
    tintRow.alignment = .centerY
    tintRow.addArrangedSubview(NSTextField(labelWithString: L("tint")))
    let tintMenu = NSPopUpButton()
    for (index, mode) in IconTintMode.allCases.enumerated() {
      tintMenu.addItem(withTitle: mode.title)
      tintMenu.lastItem?.tag = index
    }
    tintMenu.selectItem(withTag: IconTintMode.allCases.firstIndex(of: iconTintMode) ?? 0)
    tintMenu.target = self
    tintMenu.action = #selector(changeTintMode(_:))
    tintRow.addArrangedSubview(tintMenu)
    let colorWell = NSColorWell()
    colorWell.color = iconTintColor
    colorWell.target = self
    colorWell.action = #selector(changeTintColor(_:))
    colorWell.isHidden = iconTintMode != .custom
    colorWell.widthAnchor.constraint(equalToConstant: 44).isActive = true
    colorWell.heightAnchor.constraint(equalToConstant: 24).isActive = true
    tintColorWell = colorWell
    tintRow.addArrangedSubview(colorWell)
    root.addArrangedSubview(tintRow)
    root.addArrangedSubview(loginItemControls())
    let actions = NSStackView()
    actions.widthAnchor.constraint(greaterThanOrEqualToConstant: 460).isActive = true
    let permissions = NSButton(
      title: L("permissions"), target: self, action: #selector(showPermissions(_:)))
    permissions.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
    permissions.imagePosition = .imageTrailing
    actions.addArrangedSubview(permissions)
    let version = NSTextField(labelWithString: "v\(currentAppVersion)")
    version.font = .systemFont(ofSize: 11)
    version.textColor = .secondaryLabelColor
    actions.addArrangedSubview(version)
    actions.addArrangedSubview(NSView())
    let saved = NSTextField(labelWithString: L("saved"))
    saved.font = .systemFont(ofSize: 11)
    saved.textColor = .secondaryLabelColor
    actions.addArrangedSubview(saved)
    let done = NSButton(title: L("preview"), target: self, action: #selector(preview))
    done.isEnabled = blocked.isEmpty && !extras.isEmpty && (access || testing)
    if !blocked.isEmpty { done.toolTip = L("hide.review") }
    done.keyEquivalent = "\r"
    actions.addArrangedSubview(done)
    root.addArrangedSubview(actions)
    w.contentView = root
    w.setContentSize(root.fittingSize)
    w.layoutIfNeeded()
    if let scroll = root.arrangedSubviews.compactMap({ $0 as? NSScrollView }).first,
      let list = scroll.documentView
    {
      list.scroll(
        NSPoint(
          x: 0, y: max(0, list.frame.height - scroll.contentView.bounds.height - scrollOffset)))
      if !refresh, let first = blocked.first {
        list.scrollToVisible(NSRect(x: 0, y: list.frame.height - CGFloat(first + 1) * 44,
          width: 1, height: 44))
      }
    }
    if refresh {
      w.setFrameTopLeftPoint(NSPoint(x: w.frame.minX, y: oldTop))
    } else {
      if !w.isVisible {
        if let screen = toggle.button?.window?.screen ?? NSScreen.main {
          let area = screen.visibleFrame
          w.setFrameOrigin(
            NSPoint(
              x: round(area.midX - w.frame.width / 2),
              y: round(area.midY - w.frame.height / 2)))
        } else {
          w.center()
        }
      }
      NSApp.activate(ignoringOtherApps: true)
      w.makeKeyAndOrderFront(nil)
      watchSettings()
    }
  }

  @objc func preview() {
    if preferences.isVisible && extras.contains(where: { !hidden.keys.contains($0.key) }) {
      return
    }
    returnToFolded = false
    stopWatchingSettings()
    preferences.orderOut(nil)
    fold(preview: true)
  }
}

final class IconButton: NSButton {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
