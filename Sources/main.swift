import Cocoa

final class PocketBar: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
  let reveal = Reveal()
  let transition = BarTransition()
  let pocketIcon = PocketIcon()
  let pocketPress = PocketPress()
  let blankSpace = BlankSpace()
  let updateChecker = UpdateChecker()
  var availableUpdate: UpdateInfo?
  var closingGroups = false
  var displayRefresh: DispatchWorkItem?
  weak var loginCheckbox: NSButton?
  weak var loginSettings: NSButton?
  var accessTimer: Timer?
  var settingsTimer: Timer?
  var refreshID: UUID?
  var dragMonitor: Any?
  var menuKeys = Set(UserDefaults.standard.stringArray(forKey: "menuKeys") ?? [])
  var hits = [Int: CGRect]()
  var presenting = false
  var trackingMenu = false
  var clickMonitors = [Any]()
  var collapseTimer: Timer?
  var collapseSeconds = UserDefaults.standard.object(forKey: "collapseSeconds") as? Int ?? 10
  var iconTintMode = IconTint.loadMode()
  var iconTintColor = IconTint.loadColor()
  weak var tintColorWell: NSColorWell?
  var previewViews = [(NSImageView, Extra)]()
  var inlineBar: MenuStripPanel?
  var returnToFolded = false
  lazy var preferences: NSWindow = {
    let w = NSWindow(
      contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
    w.isReleasedWhenClosed = false
    w.delegate = self
    return w
  }()
  static let toggleWidth: CGFloat = 24
  let toggle = NSStatusBar.system.statusItem(withLength: PocketBar.toggleWidth)
  var inlineWidth: CGFloat = 0
  var spacer: NSStatusItem?
  private var spacerKey: String?
  private var spacerCounter = 0
  let marker = NSStatusBar.system.statusItem(withLength: 12)
  let panel = NSPopover()
  var extras = [Extra]()
  var snapshotCache = SnapshotCache()
  var compactingSlots = false
  var revealing = false
  var folded = false
  var scanning = false
  private var scannedWithAccess = false
  private var scannedWithCapture = false
  var generation = 0
  #if UX_TEST
    let testing = CommandLine.arguments.contains("--check")
    var pressed = false
    @objc func didPress() { pressed = true }
    var sample: NSStatusItem?
  #else
    let testing = false
  #endif

  var activeSpacerWindow: NSWindow? {
    let windows: [NSWindow] = [spacer?.button?.window, marker.button?.window].compactMap { $0 }
    let visible = windows.filter { $0.isVisible && $0.frame.width > 50 }
    let candidates = visible.isEmpty ? windows : visible
    return candidates.max { $0.frame.maxX < $1.frame.maxX }
  }

  private func configureDivider(_ item: NSStatusItem) {
    item.button?.isEnabled = false
    (item.button?.cell as? NSButtonCell)?.highlightsBy = []
    item.button?.setAccessibilityElement(false)
    item.button?.window?.ignoresMouseEvents = true
  }

  private func cleanupStaleSpacerDefaults() {
    let defaults = UserDefaults.standard
    defaults.removeObject(forKey: "NSStatusItem Preferred Position Space")
    for key in defaults.dictionaryRepresentation().keys
    where key.hasPrefix("NSStatusItem Preferred Position PocketBarSpace_") {
      defaults.removeObject(forKey: key)
    }
  }

  func removeSpacer(keepItem: Bool = false) {
    if let item = spacer {
      item.length = 0
      if !keepItem {
        NSStatusBar.system.removeStatusItem(item)
        spacer = nil
      }
    }
    if !keepItem, let key = spacerKey {
      UserDefaults.standard.removeObject(forKey: key)
      spacerKey = nil
    }
    blankSpace.observe(keepItem ? [marker, spacer].compactMap { $0 } : [marker])
  }

  private func replaceSpacer(preferredPosition: Double) {
    if let old = spacer { NSStatusBar.system.removeStatusItem(old) }
    if let oldKey = spacerKey { UserDefaults.standard.removeObject(forKey: oldKey) }
    spacerCounter += 1
    let name = "PocketBarSpace_\(getpid())_\(spacerCounter)"
    let key = "NSStatusItem Preferred Position \(name)"
    UserDefaults.standard.set(preferredPosition, forKey: key)
    let item = NSStatusBar.system.statusItem(withLength: 0)
    item.autosaveName = name
    configureDivider(item)
    item.button?.title = ""
    item.button?.isHidden = true
    spacer = item
    spacerKey = key
  }

  // Create a second spacer on demand directly adjacent to marker using
  // NSStatusItem Preferred Position so the user only ever sees one divider (│).
  private func attachSpacer(screen: NSScreen, ticket: Int, completion: @escaping () -> Void) {
    let screenMaxX = Double(screen.frame.maxX)
    let screenWidth = Double(screen.frame.width)
    var lo = 0.0
    var hi = screenWidth
    var lastPref: Double?
    var lastSpacerMinX: CGFloat?

    func aligned() -> Bool {
      guard let m = marker.button?.window?.frame, let s = spacer?.button?.window?.frame,
        let t = toggle.button?.window?.frame,
        CaptureBounds.dividerState(marker: m, spacer: s, toggle: t) == .aligned
      else { return false }
      blankSpace.observe([marker, spacer].compactMap { $0 })
      return true
    }
    if aligned() {
      completion()
      return
    }
    func attempt(_ step: Int) {
      guard ticket == self.generation else { return }
      guard step <= 12, let mFrame = self.marker.button?.window?.frame else {
        self.removeSpacer()
        completion()
        return
      }
      let nextPref: Double
      if step == 1 {
        nextPref = max(0, min(screenWidth, (screenMaxX - Double(mFrame.maxX)) - 165)).rounded()
      } else if step == 2, let prevPref = lastPref, let prevX = lastSpacerMinX {
        let calibrated = prevPref + Double(prevX - mFrame.maxX)
        nextPref = max(lo, min(hi, calibrated)).rounded()
      } else {
        nextPref = ((lo + hi) * 0.5).rounded()
      }
      self.replaceSpacer(preferredPosition: nextPref)
      self.after(0.1) {
        guard ticket == self.generation else { return }
        func evaluate(canRetrySettle: Bool) {
          guard ticket == self.generation else { return }
          guard let m = self.marker.button?.window?.frame,
            let s = self.spacer?.button?.window?.frame,
            self.toggle.button?.window != nil
          else {
            self.removeSpacer()
            completion()
            return
          }
          let rawGap = max(s.minX - m.maxX, m.minX - s.maxX)
          if rawGap < -1 && canRetrySettle {
            self.after(0.14) { evaluate(canRetrySettle: false) }
            return
          }
          if aligned() {
            completion()
            return
          }
          lastPref = nextPref
          lastSpacerMinX = s.minX
          if s.minX > m.maxX {
            lo = max(lo, nextPref)
          } else {
            hi = min(hi, nextPref)
          }
          attempt(step + 1)
        }
        evaluate(canRetrySettle: true)
      }
    }
    attempt(1)
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    if !testing {
      cleanupStaleSpacerDefaults()
      toggle.autosaveName = "Pocket"
      marker.autosaveName = "Boundary"
    }
    // Reserve the adjacent slot before later login items appear. Verify its
    // actual position after layout, just like a dynamically inserted spacer.
    let restoreFold = UserDefaults.standard.bool(forKey: "folded")
    #if UX_TEST
      let reserveAtLaunch = restoreFold && (!testing || CommandLine.arguments.contains("--login-test"))
    #else
      let reserveAtLaunch = restoreFold
    #endif
    if reserveAtLaunch,
      let screen = NSScreen.screens.first, screen.auxiliaryTopRightArea == nil
    {
      let item = NSStatusBar.system.statusItem(withLength: 0)
      configureDivider(item)
      item.button?.isHidden = true
      spacer = item
    }
    // Marker reserves space only. Outside-click monitors handle dismissal.
    configureDivider(marker)
    blankSpace.observe([marker])
    toggle.button?.target = self
    toggle.button?.action = #selector(click)
    toggle.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    if let button = toggle.button {
      pocketPress.install(on: button)
      if let window = button.window {
        NotificationCenter.default.addObserver(
          self, selector: #selector(alignInlineBar), name: NSWindow.didMoveNotification,
          object: window)
      }
    }
    panel.delegate = self
    panel.behavior = .transient
    panel.animates = false
    NotificationCenter.default.addObserver(
      self, selector: #selector(displayChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(displayChanged),
      name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(didWake),
      name: NSWorkspace.didWakeNotification, object: nil)
    if let window = toggle.button?.window {
      NotificationCenter.default.addObserver(
        self, selector: #selector(displayChanged), name: NSWindow.didChangeScreenNotification,
        object: window)
    }
    update()
    if !testing { startUpdateChecks() }
    #if UX_TEST
      if testing {
        menuKeys = []
        sample = NSStatusBar.system.statusItem(withLength: 20)
        sample?.button?.title = "△"
        sample?.button?.target = self
        sample?.button?.action = #selector(didPress)
        if CommandLine.arguments.contains("--recovery-test") {
          testRecovery()
          return
        }
        if CommandLine.arguments.contains("--login-test") {
          testLogin()
          return
        }
        check()
        return
      }
      if CommandLine.arguments.contains("--layout-test") {
        testLayout()
        return
      }
      if CommandLine.arguments.contains("--refresh-test") {
        self.testSettingsRefresh()
        return
      }
      if CommandLine.arguments.contains("--hover-test") {
        after(0.6) {
          self.fold()
          self.testHover()
        }
        return
      }
      if CommandLine.arguments.contains("--menu-test") {
        self.testMenu()
        return
      }
      if CommandLine.arguments.contains("--ux-test") {
        after(0.6) {
          self.fold()
          self.runUX()
        }
        return
      }
    #endif
    let launchTicket = generation
    after(0.6) {
      guard self.generation == launchTicket else { return }
      if CommandLine.arguments.contains("--preview") {
        self.fold(preview: true)
      } else if CommandLine.arguments.contains("--screen-access") {
        self.screenAccess()
        self.fold(preview: true)
      } else if CommandLine.arguments.contains("--settings") {
        self.settings()
      } else if CommandLine.arguments.contains("--accessibility") {
        self.permission()
      } else if restoreFold {
        self.fold()
      } else {
        self.show()
      }
    }
  }

  func applicationWillTerminate(_ notification: Notification) {
    restoreCaptureSlots()
    removeSpacer()
    marker.length = 12
  }

  func after(_ seconds: Double, _ action: @escaping () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: action)
  }

  @objc func displayChanged() {
    displayRefresh?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self, let button = self.toggle.button else { return }
      if self.presenting || self.closingGroups { self.dismissGroups(animated: false) }
      if self.folded && !self.revealing && self.spacer == nil,
        let anchor = button.window, let screen = anchor.screen
      {
        let singleSlot =
          CaptureBounds.spacerLength(
            screenWidth: screen.frame.width, rightWidth: screen.auxiliaryTopRightArea?.width)
          + CaptureBounds.statusSlotPadding
        if CaptureBounds.needsSecondSpacer(
          markerMaxX: anchor.frame.minX, screenMinX: screen.frame.minX,
          rightAreaMinX: screen.auxiliaryTopRightArea?.minX, singleSlot: singleSlot)
        {
          self.unfoldTemporarily()
          let ticket = self.generation
          self.after(0.45) {
            if self.generation == ticket { self.fold() }
          }
          return
        }
      }
      self.resize()
      self.pocketIcon.render(on: button, leadingSpace: self.inlineWidth)
      self.pocketPress.sync()
      self.blankSpace.refreshMenu()
    }
    displayRefresh = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
  }

  @objc func resize() {
    guard folded && !revealing else { return }
    let screen = toggle.button?.window?.screen ?? NSScreen.main
    let width = screen?.frame.width ?? 1440
    let rightWidth = screen?.auxiliaryTopRightArea?.width
    let length = CaptureBounds.spacerLength(screenWidth: width, rightWidth: rightWidth)
    marker.length = length
    spacer?.length = length
  }

  func updateToggle() {
    guard let button = toggle.button else { return }
    pocketIcon.setExpanded(presenting || !folded, on: button)
    button.setAccessibilityLabel(presenting ? L("close.bar") : "PocketBar")
    button.toolTip = presenting ? L("collapse") : L("toggle.tip")
    pocketPress.toolTip = button.toolTip
  }

  func update() {
    updateToggle()
    blankSpace.active = folded && !revealing
    marker.button?.title = folded ? "" : "│"
    marker.button?.window?.ignoresMouseEvents = true
    marker.button?.isHidden = folded
    marker.button?.toolTip = folded ? nil : L("divider.tip")
    if let spacer {
      spacer.button?.window?.ignoresMouseEvents = true
      spacer.button?.isHidden = true
    }
    if folded && !revealing {
      resize()
    } else {
      marker.length = 12
      spacer?.length = 0
    }
  }

  private func saveFoldedState() {
    #if !UX_TEST
      UserDefaults.standard.set(folded, forKey: "folded")
    #endif
  }

  @objc func expand() {
    unfoldTemporarily()
    saveFoldedState()
  }

  func unfoldTemporarily() {
    restoreCaptureSlots()
    let shouldReveal = folded && !revealing && !testing
    dismissGroups(animated: false)
    if shouldReveal { reveal.play(anchor: toggle.button?.window, items: extras, opening: true) }
    endReveal()
    generation += 1
    let ticket = generation
    panel.close()
    scanning = false
    folded = false
    extras = []
    removeSpacer(keepItem: true)
    update()
    // Defer NSStatusBar.removeStatusItem past the reveal animation so its
    // MenuBarAgent IPC never stalls the opening fade.
    after(0.45) {
      if self.generation == ticket && !self.folded { self.removeSpacer() }
    }
  }

  @objc func fold() { fold(configure: false) }

  func fold(configure: Bool = false, preview: Bool = false, attempt: Int = 0) {
    guard !scanning, !folded else { return }
    func retry() {
      let ticket = generation
      after(min(2, 0.35 * Double(attempt + 1))) {
        guard self.generation == ticket else { return }
        self.fold(configure: configure, preview: preview, attempt: attempt + 1)
      }
    }
    guard let edge = marker.button?.window?.frame,
      let anchor = toggle.button?.window, let screen = anchor.screen,
      let primary = NSScreen.screens.first,
      let bounds = CaptureBounds.menuBar(
        screen: screen.frame, primaryTop: primary.frame.maxY, slot: anchor.frame),
      !edge.isEmpty, abs(edge.maxY - anchor.frame.maxY) <= 2
    else {
      if attempt < 6 { retry() }
      return
    }
    let initialAnchor = anchor.frame
    let initialScreen = screen.frame
    let rightArea = screen.auxiliaryTopRightArea
    accessTimer?.invalidate()
    stopWatchingSettings()
    preferences.orderOut(nil)
    panel.close()
    guard edge.maxX <= anchor.frame.minX + 1 else {
      if attempt < 3 { retry() } else { show(L("divider.move")) }
      return
    }
    let safeLength = CaptureBounds.spacerLength(
      screenWidth: screen.frame.width, rightWidth: screen.auxiliaryTopRightArea?.width)
    let singleSlot = safeLength + CaptureBounds.statusSlotPadding
    let needsSecond = CaptureBounds.needsSecondSpacer(
      markerMaxX: edge.maxX, screenMinX: screen.frame.minX,
      rightAreaMinX: screen.auxiliaryTopRightArea?.minX, singleSlot: singleSlot)
    let area = CaptureBounds.captureArea(
      menu: bounds, rightArea: screen.auxiliaryTopRightArea, dividerX: edge.minX)
    scanning = true
    update()
    generation += 1
    let ticket = generation

    let isCheck = testing
    let canRead = isCheck || AXIsProcessTrusted()
    let canCapture = CGPreflightScreenCaptureAccess()
    let apps =
      testing
      ? [NSRunningApplication.current]
      : NSWorkspace.shared.runningApplications.filter {
        $0.processIdentifier != getpid() && $0.processIdentifier > 0
      }
    DispatchQueue.global(qos: .userInitiated).async {
      let items =
        canRead ? Extra.scan(apps, before: edge.minX, screen: bounds) : []
      DispatchQueue.main.async {
        let valid = {
          ticket == self.generation && self.marker.button?.window?.frame == edge
            && anchor.frame == initialAnchor && anchor.screen?.frame == initialScreen
        }
        func stable() -> Bool {
          guard ticket == self.generation else { return false }
          if valid() { return true }
          self.scanning = false
          if attempt < 6 { retry() }
          return false
        }
        guard stable() else { return }
        let finish: ([Extra]) -> Void = { captured in
          guard stable() else { return }
          let items = self.snapshotCache.resolve(
            captured, allowed: canCapture && CGPreflightScreenCaptureAccess())
          #if UX_TEST
            NSLog(
              "PocketBar actual menu icons %ld/%ld, access=%d",
              items.filter { $0.snapshot != nil }.count, items.count,
              CGPreflightScreenCaptureAccess() ? 1 : 0)
            NSLog(
              "Accessible status menus %ld/%ld", items.filter { $0.menuElement != nil }.count,
              items.count)
          #endif
          self.extras = items
          if configure {
            self.scanning = false
            self.update()
            self.showSettings()
            return
          }
          let completeFold = {
            guard ticket == self.generation else { return }
            self.scanning = false
            if needsSecond && self.spacer == nil && attempt < 3 {
              retry()
              return
            }
            if !isCheck { self.reveal.play(anchor: anchor, items: items, opening: false, edge: edge) }
            self.scannedWithAccess = canRead
            self.scannedWithCapture = canCapture
            self.folded = true
            self.saveFoldedState()
            self.update()
            if !isCheck {
              let width = max(
                110, anchor.frame.minX - (items.first?.x ?? (anchor.frame.minX - 440)) + 36)
              self.reveal.prepare(anchor: anchor, divider: edge, width: width) {
                self.folded && !self.presenting && !self.revealing && ticket == self.generation
              }
            }
            if preview {
              self.after(0.55) {
                if self.folded && self.generation == ticket { self.presentGroups() }
              }
            }
          }
          if needsSecond {
            self.attachSpacer(screen: screen, ticket: ticket, completion: completeFold)
          } else {
            self.removeSpacer()
            completeFold()
          }
        }
        if isCheck {
          finish(items)
        } else {
          self.captureIcons(items, menu: bounds, area: area, valid: valid) { captured in
            guard stable() else { return }
            if let rightArea, attempt < 2 {
              self.recoverNotchIcons(
                captured, menu: bounds, rightArea: rightArea, ticket: ticket, completion: finish)
            } else {
              finish(captured)
            }
          }
        }
      }
    }
  }

  private var currentAppVersion: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
  }

  private func startUpdateChecks() {
    updateChecker.start(currentVersion: currentAppVersion) { [weak self] info in
      self?.applyAvailableUpdate(info)
    }
  }

  @objc private func didWake() {
    guard !testing else { return }
    updateChecker.checkIfStale(currentVersion: currentAppVersion) { [weak self] info in
      self?.applyAvailableUpdate(info)
    }
  }

  private func applyAvailableUpdate(_ info: UpdateInfo?) {
    availableUpdate = info
    if let button = toggle.button {
      pocketIcon.setUpdateAvailable(info != nil, on: button)
    }
  }

  @objc func openUpdate() {
    guard let url = availableUpdate?.url else { return }
    NSWorkspace.shared.open(url)
  }

  @objc func click() {
    if NSApp.currentEvent?.type == .rightMouseUp {
      collapseTimer?.invalidate()
      let menu = NSMenu()
      if let update = availableUpdate {
        let item = menu.addItem(
          withTitle: L("update.available", update.version), action: #selector(openUpdate),
          keyEquivalent: "")
        item.target = self
        menu.addItem(.separator())
      }
      for (label, action) in [
        (L("settings"), #selector(settings)),
        (
          folded || scanning ? L("expand") : L("collapse.left"),
          folded || scanning ? #selector(expand) : #selector(fold)
        ),
        (L("quit"), #selector(quit)),
      ] {
        menu.addItem(withTitle: label, action: action, keyEquivalent: "").target = self
      }
      menu.popUp(positioning: nil, at: NSPoint(x: inlineWidth, y: -4), in: toggle.button)
      restartCollapseTimer()
    } else if revealing {
      endReveal()
      dismissGroups()
    } else if scanning {
      return
    } else if !folded {
      returnToFolded = false
      fold()
    } else if NSEvent.modifierFlags.contains(.option) {
      expand()
    } else if closingGroups {
      presentGroups()
    } else if presenting || panel.isShown {
      dismissGroups()
    } else if !testing && !AXIsProcessTrusted() {
      show(L("access.required"))
    } else if !testing
      && (!scannedWithAccess || (!scannedWithCapture && CGPreflightScreenCaptureAccess()))
    {
      // A newly granted permission invalidates the folded snapshot. AX can
      // only enumerate these items while the originals are visible.
      unfoldTemporarily()
      let ticket = generation
      after(0.55) {
        if self.generation == ticket { self.fold(preview: true) }
      }
    } else {
      presentGroups()
    }
  }

  @objc func quit() { NSApp.terminate(nil) }

  func endReveal() {
    if revealing {
      generation += 1
      revealing = false
      update()
      reveal.finishMenu()
      restartCollapseTimer()
    }
  }

  func show(_ message: String? = nil) {
    guard let button = toggle.button else { return }
    panel.behavior = presenting ? .applicationDefined : .transient
    let stack = NSStackView()
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = 10
    stack.edgeInsets = NSEdgeInsets(top: 12, left: 14, bottom: 12, right: 14)
    func label(_ text: String, heading: Bool = false) {
      let field = NSTextField(labelWithString: text)
      field.font = .systemFont(ofSize: heading ? 14 : 12, weight: heading ? .semibold : .regular)
      field.textColor = heading ? .labelColor : .secondaryLabelColor
      stack.addArrangedSubview(field)
    }
    func action(_ title: String, _ selector: Selector) {
      stack.addArrangedSubview(NSButton(title: title, target: self, action: selector))
    }
    if folded && !extras.isEmpty {
      stack.edgeInsets = NSEdgeInsets(top: 5, left: 7, bottom: 5, right: 7)
    }
    if let message { label(message, heading: true) }
    func setupAccess() {
      label(L("setup.access"))
      let request = PocketPermission.accessibility.needsRequest
      action(L(request ? "permission.request" : "open.settings"), #selector(continueSetup))
    }
    if !folded {
      label("PocketBar", heading: true)
      label(L("setup"))
      if !AXIsProcessTrusted() {
        setupAccess()
      }
      label(L("setup.button"))
    } else if !testing && !AXIsProcessTrusted() {
      setupAccess()
    } else if extras.isEmpty {
      label(L("empty"))
      label(L("empty.tip"))
    } else {
      let maxWidth = min(640, (button.window?.screen?.visibleFrame.width ?? 640) - 100)
      var used: CGFloat = 0
      var row = NSStackView()

      for (i, extra) in extras.enumerated() where hits[i] == nil {
        let w = extra.width
        if used == 0 || used + w > maxWidth {
          row = NSStackView()
          row.spacing = 4
          stack.addArrangedSubview(row)
          used = 0
        }
        used += w + 4
        let cell = IconButton(title: "", target: self, action: #selector(activate(_:)))
        cell.image = extra.extraBarImage(mode: iconTintMode)
        cell.contentTintColor = extra.extraBarTintColor(
          mode: iconTintMode, customColor: iconTintColor)
        cell.imagePosition = .imageOnly
        cell.bezelStyle = .regularSquare
        cell.isBordered = false
        cell.imageScaling = .scaleProportionallyDown
        cell.showsBorderOnlyWhileMouseInside = true
        cell.widthAnchor.constraint(equalToConstant: w).isActive = true
        cell.heightAnchor.constraint(equalToConstant: 34).isActive = true
        cell.tag = i
        cell.toolTip = extra.name
        cell.setAccessibilityLabel(extra.name)
        row.addArrangedSubview(cell)
      }
    }
    let controller = NSViewController()
    stack.setFrameSize(stack.fittingSize)
    controller.view = stack
    panel.contentViewController = controller
    panel.contentSize = stack.fittingSize
    let anchor: NSView =
      inlineWidth > 0 && pocketPress.window?.isVisible == true ? pocketPress : button
    panel.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
  }

}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = PocketBar()
app.delegate = delegate
app.run()
