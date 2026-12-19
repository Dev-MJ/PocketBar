import Cocoa

extension PocketBar {
  var nativeIndices: [Int] {
    extras.indices.filter { menuKeys.contains(extras[$0].key) }
  }

  // Never resize the status item. MenuBarAgent animates its contents from
  // the old origin and delivers the next click through a different window.
  func presentGroups() {
    guard !presenting, folded, let button = toggle.button,
      let anchor = button.window, let screen = anchor.screen
    else { return }
    presenting = true
    button.image = NSImage(
      systemSymbolName: "chevron.up.circle.fill", accessibilityDescription: "PocketBar 닫기")
    button.toolTip = "PocketBar 접기"
    if closingGroups {
      closingGroups = false
      transition.run(opening: true)
      observeOutsideClicks()
      restartCollapseTimer()
      return
    }
    let right = anchor.frame.minX
    let budget = min(480, screen.frame.width * 0.28, max(0, right - screen.frame.minX))
    var width: CGFloat = 0
    for i in nativeIndices {
      let w = extras[i].width
      guard width + w <= budget else { continue }
      hits[i] = CGRect(x: width, y: 0, width: w, height: anchor.frame.height)
      width += w
    }
    if width > 0 {
      let frame = CGRect(
        x: right - width, y: anchor.frame.minY, width: width, height: anchor.frame.height)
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
        cell.imagePosition = .imageOnly
        cell.frame = hits[i]!
        cell.toolTip = item.name
        cell.setAccessibilityLabel(item.name)
        view.addSubview(cell)
      }
      bar.setFrame(frame, display: false)
      inlineBar = bar
    }
    if extras.isEmpty || hits.count < extras.count { show() }
    transition.attach(
      strip: inlineBar, content: panel.isShown ? panel.contentViewController?.view : nil)
    transition.run(opening: true)
    inlineBar?.orderFrontRegardless()
    observeOutsideClicks()
    restartCollapseTimer()
  }

  private func observeOutsideClicks() {
    let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    // The status button may receive the same click via MenuBarAgent on mouse-up.
    // Leave its frame alone so the toggle cannot close and immediately reopen.
    if let monitor = NSEvent.addGlobalMonitorForEvents(
      matching: clicks,
      handler: { [weak self] _ in
        guard let self, self.presenting, !self.trackingMenu, !self.pointerOverGroups() else {
          return
        }
        self.dismissGroups()
      })
    {
      clickMonitors.append(monitor)
    }
    if let monitor = NSEvent.addLocalMonitorForEvents(
      matching: clicks,
      handler: { [weak self] event in
        guard let self, self.presenting, !self.trackingMenu, let window = event.window,
          window !== self.toggle.button?.window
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
    guard presenting, collapseSeconds > 0, !trackingMenu, !revealing else { return }
    // MenuBarAgent hosts the status button separately from our panels.
    // Use screen coordinates so the spaces between buttons count as well.
    var outsideSince: TimeInterval?
    collapseTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) {
      [weak self] timer in
      guard let self, self.presenting else {
        timer.invalidate()
        return
      }
      if self.trackingMenu || self.revealing || self.pointerOverGroups() {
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

  private func pointerOverGroups() -> Bool {
    let point = NSEvent.mouseLocation
    let popover = panel.isShown ? panel.contentViewController?.view.window : nil
    return [toggle.button?.window, inlineBar, popover].contains { window in
      guard let window, window.isVisible else { return false }
      return window.frame.contains(point)
    }
  }

  @objc func changeCollapseInterval(_ sender: NSPopUpButton) {
    guard let value = sender.selectedItem?.tag else { return }
    collapseSeconds = value
    UserDefaults.standard.set(value, forKey: "collapseSeconds")
    restartCollapseTimer()
  }

  func dismissGroups(animated: Bool = true) {
    if closingGroups && animated { return }
    for monitor in clickMonitors { NSEvent.removeMonitor(monitor) }
    clickMonitors.removeAll()
    collapseTimer?.invalidate()
    collapseTimer = nil
    let animate = presenting && animated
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
    closingGroups = false
    hits.removeAll()
    inlineBar?.orderOut(nil)
    inlineBar = nil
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
    if presenting { dismissGroups(animated: false) }
  }

  @objc func settings() {
    if !preferences.isVisible { returnToFolded = folded }
    expand()
    let ticket = generation
    after(0.65) {
      guard self.generation == ticket else { return }
      self.fold(configure: true)
    }
  }

  func permissionMenu() -> NSMenu {
    let menu = NSMenu()
    for (name, allowed, action) in [
      ("손쉬운 사용", AXIsProcessTrusted(), #selector(permission)),
      ("화면 기록", CGPreflightScreenCaptureAccess(), #selector(screenAccess)),
    ] {
      let status = allowed ? "허용됨" : "권한 필요"
      menu.addItem(withTitle: "\(name) (\(status))…", action: action, keyEquivalent: "").target =
        self
    }
    return menu
  }

  @objc func showPermissions(_ sender: NSButton) {
    permissionMenu().popUp(
      positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 3), in: sender)
  }

  @objc func screenAccess() {
    if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
    NSWorkspace.shared.open(
      URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
  }

  @objc func setPlacement(_ sender: NSSegmentedControl) {
    guard extras.indices.contains(sender.tag) else { return }
    let key = extras[sender.tag].key
    if sender.selectedSegment == 1 { menuKeys.insert(key) } else { menuKeys.remove(key) }
    if !testing { UserDefaults.standard.set(Array(menuKeys), forKey: "menuKeys") }
  }

  func showSettings(refresh: Bool = false) {
    let w = preferences
    let oldTop = w.frame.maxY
    let oldList = w.contentView?.subviews.compactMap { $0 as? NSScrollView }.first
    let scrollOffset =
      oldList.map { max(0, ($0.documentView?.frame.height ?? 0) - $0.contentView.bounds.maxY) } ?? 0
    w.title = "PocketBar 설정"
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
    text("아이콘 표시 위치", heading: true)
    text("⌘ 키를 누른 채 아이콘을 │ 왼쪽으로 옮기면 목록에 자동으로 추가됩니다.")
    accessTimer?.invalidate()
    if !AXIsProcessTrusted() && !testing {
      accessTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
        guard let self, self.preferences.isVisible else {
          timer.invalidate()
          return
        }
        if AXIsProcessTrusted() {
          timer.invalidate()
          self.settings()
        }
      }
      text("아이콘 목록을 불러오려면 손쉬운 사용을 허용하세요.")
    } else if extras.isEmpty {
      text("손쉬운 사용 허용됨")
      text("아직 구분선 왼쪽에 표시할 아이콘이 없습니다.")
    }
    if !CGPreflightScreenCaptureAccess() {
      text("실제 아이콘은 화면 기록 권한이 필요합니다. 허용한 뒤 앱을 다시 여세요.")
    } else if extras.contains(where: { $0.snapshot == nil }) {
      text("캡처하지 못한 항목은 앱 아이콘으로 표시합니다.")
    }
    if !extras.isEmpty {
      let scroll = NSScrollView()
      scroll.hasVerticalScroller = extras.count > 7
      scroll.autohidesScrollers = true
      scroll.drawsBackground = false
      let height = extras.count * 44
      let list = NSView(frame: NSRect(x: 0, y: 0, width: 456, height: height))
      for (i, item) in extras.enumerated() {
        let y = height - 44 * (i + 1)
        let preview = NSImageView(frame: NSRect(x: 0, y: y + 7, width: 50, height: 30))
        preview.image = item.displayImage
        list.addSubview(preview)
        let name = NSTextField(labelWithString: item.name)
        name.lineBreakMode = .byTruncatingTail
        name.toolTip = item.name
        name.frame = NSRect(x: 58, y: y + 11, width: 216, height: 21)
        list.addSubview(name)
        let control = NSSegmentedControl(
          labels: ["별도 바", "메뉴 막대"], trackingMode: .selectOne, target: self,
          action: #selector(setPlacement(_:)))
        control.tag = i
        control.setAccessibilityLabel(item.name)
        control.selectedSegment = menuKeys.contains(item.key) ? 1 : 0
        control.frame = NSRect(x: 280, y: y + 8, width: 168, height: 28)
        list.addSubview(control)
      }
      scroll.documentView = list
      scroll.widthAnchor.constraint(equalToConstant: 480).isActive = true
      scroll.heightAnchor.constraint(equalToConstant: CGFloat(min(height, 308))).isActive = true
      root.addArrangedSubview(scroll)

    }
    let timing = NSStackView()
    timing.addArrangedSubview(NSTextField(labelWithString: "자동 접기"))
    let interval = NSPopUpButton()
    for seconds in [5, 10, 15, 30, 60, 0] {
      interval.addItem(withTitle: seconds == 0 ? "사용 안 함" : "\(seconds)초 후")
      interval.lastItem?.tag = seconds
    }
    interval.selectItem(withTag: collapseSeconds)
    interval.target = self
    interval.action = #selector(changeCollapseInterval(_:))
    timing.addArrangedSubview(interval)
    root.addArrangedSubview(timing)
    let actions = NSStackView()
    actions.widthAnchor.constraint(equalToConstant: 460).isActive = true
    let permissions = NSButton(title: "권한 설정", target: self, action: #selector(showPermissions(_:)))
    permissions.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
    permissions.imagePosition = .imageTrailing
    actions.addArrangedSubview(permissions)
    actions.addArrangedSubview(NSView())
    let saved = NSTextField(labelWithString: "자동 저장")
    saved.font = .systemFont(ofSize: 11)
    saved.textColor = .secondaryLabelColor
    actions.addArrangedSubview(saved)
    let done = NSButton(title: "접고 미리보기", target: self, action: #selector(preview))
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
    }
    if refresh {
      w.setFrameTopLeftPoint(NSPoint(x: w.frame.minX, y: oldTop))
    } else {
      if !w.isVisible { w.center() }
      NSApp.activate(ignoringOtherApps: true)
      w.makeKeyAndOrderFront(nil)
      watchSettings()
    }
  }

  @objc func preview() {
    returnToFolded = false
    preferences.orderOut(nil)
    fold(preview: true)
  }
}

final class IconButton: NSButton {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
