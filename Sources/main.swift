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
  let spacer = NSStatusBar.system.statusItem(withLength: 0)
  let marker = NSStatusBar.system.statusItem(withLength: 12)
  let panel = NSPopover()
  var extras = [Extra]()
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

  func applicationDidFinishLaunching(_ notification: Notification) {
    for (item, name) in [(toggle, "Pocket"), (marker, "Boundary"), (spacer, "Space")] {
      if !testing { item.autosaveName = name }
    }
    // These items reserve space only. Outside-click monitors handle dismissal.
    for item in [marker, spacer] {
      item.button?.isEnabled = false
      (item.button?.cell as? NSButtonCell)?.highlightsBy = []
      item.button?.setAccessibilityElement(false)
    }
    blankSpace.observe(spacer)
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
    after(0.6) {
      if CommandLine.arguments.contains("--preview") {
        self.fold(preview: true)
      } else if CommandLine.arguments.contains("--screen-access") {
        self.screenAccess()
        self.fold(preview: true)
      } else if CommandLine.arguments.contains("--settings") {
        self.settings()
      } else if CommandLine.arguments.contains("--accessibility") {
        self.permission()
      } else if UserDefaults.standard.bool(forKey: "folded") {
        self.fold()
      } else {
        self.show()
      }
    }
  }

  func after(_ seconds: Double, _ action: @escaping () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: action)
  }

  @objc func displayChanged() {
    displayRefresh?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self, let button = self.toggle.button else { return }
      if self.presenting || self.closingGroups { self.dismissGroups(animated: false) }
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
    // One very wide item can be discarded independently by MenuBarAgent.
    let width = toggle.button?.window?.screen?.frame.width ?? NSScreen.main?.frame.width ?? 1440
    marker.length = floor(width * 0.47)
    spacer.length = marker.length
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
    for item in [marker, spacer] {
      item.button?.window?.ignoresMouseEvents = true
      item.button?.isHidden = folded || item === spacer
    }
    marker.button?.toolTip = folded ? nil : L("divider.tip")
    if folded && !revealing {
      resize()
    } else {
      marker.length = 12
      spacer.length = 0
    }
  }

  private func saveFoldedState() {
    #if !UX_TEST
      UserDefaults.standard.set(folded, forKey: "folded")
    #endif
  }

  @objc func expand() {
    let shouldReveal = folded && !revealing && !testing
    dismissGroups(animated: false)
    if shouldReveal { reveal.play(anchor: toggle.button?.window, items: extras, opening: true) }
    endReveal()
    generation += 1
    panel.close()
    scanning = false
    folded = false
    extras = []
    saveFoldedState()
    update()
  }

  @objc func fold() { fold(configure: false) }

  func fold(configure: Bool = false, preview: Bool = false) {
    guard !scanning, !folded, let edge = marker.button?.window?.frame,
      let anchor = toggle.button?.window, let screen = anchor.screen,
      let primary = NSScreen.screens.first
    else { return }
    accessTimer?.invalidate()
    stopWatchingSettings()
    preferences.orderOut(nil)
    panel.close()
    guard edge.maxX <= anchor.frame.minX + 1 else {
      show(L("divider.move"))
      return
    }
    guard
      let bounds = CaptureBounds.menuBar(
        screen: screen.frame, primaryTop: primary.frame.maxY,
        slot: anchor.frame)
    else { return }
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
        guard ticket == self.generation else { return }
        let finish: ([Extra]) -> Void = { items in
          guard ticket == self.generation else { return }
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
          self.scanning = false
          if configure {
            self.update()
            self.showSettings()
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
        if isCheck {
          finish(items)
        } else {
          Extra.capture(items, screen: bounds, completion: finish)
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
      expand()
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
