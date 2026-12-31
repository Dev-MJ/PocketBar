import Cocoa

final class PocketBar: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
  let reveal = Reveal()
  let transition = BarTransition()
  let pocketIcon = PocketIcon()
  let pocketPress = PocketPress()
  let notchPocket = NotchPocket()
  let blankSpace = BlankSpace()
  let updateChecker = UpdateChecker()
  @MainActor private lazy var updateInstaller = UpdateInstaller()
  var availableUpdate: UpdateInfo?
  var closingGroups = false
  var displayRefresh: DispatchWorkItem?
  private var pendingPreview: DispatchWorkItem?
  var pendingPreviewTicket: Int?
  private var pendingFold: DispatchWorkItem?
  weak var loginCheckbox: NSButton?
  weak var loginSettings: NSButton?
  var accessTimer: Timer?
  var settingsTimer: Timer?
  var refreshID: UUID?
  var dragMonitor: Any?
  var hidden = HiddenSelection(UserDefaults.standard.stringArray(forKey: "hiddenItemKeys") ?? [])
  var layoutCheck: DispatchWorkItem?
  var menuKeys = Set(UserDefaults.standard.stringArray(forKey: "menuKeys") ?? [])
  var hits = [Int: CGRect]()
  var presenting = false
  var groupScreen: CGRect?
  var trackingMenu = false
  var activeMenuPID: pid_t?
  var popupFrames = [CGWindowID: CGRect]()
  var shiftedPanelOrigin: (origin: CGPoint, until: TimeInterval)?
  var clickMonitors = [Any]()
  var collapseTimer: Timer?
  var autoFoldTimer: Timer?
  var autoFoldActive = false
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
  static let toggleWidth: CGFloat = 19
  let toggle = NSStatusBar.system.statusItem(withLength: PocketBar.toggleWidth)
  var inlineWidth: CGFloat = 0
  var inlineOffset: CGFloat = 0
  let marker = NSStatusBar.system.statusItem(withLength: 12)
  let panel = NSPopover()
  var extras = [Extra]()
  var knownNotchHiddenKeys = Set<String>()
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

  var spacers = [NSStatusItem]()
  var lastNeighborPosition: CGFloat?
  var dividerEpoch = 0
  var targetPlan: CaptureBounds.DividerPlan?
  var placingSpacers = false {
    didSet {
      pocketIcon.setVerifying(placingSpacers && !reveal.holdingFold, on: toggle.button)
    }
  }
  var expandSettleUntil: TimeInterval = 0

  func configureDivider(_ item: NSStatusItem) {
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

  func applicationDidFinishLaunching(_ notification: Notification) {
    if !testing {
      cleanupStaleSpacerDefaults()
      toggle.autosaveName = "Pocket"
      marker.autosaveName = "Boundary"
    }
    knownNotchHiddenKeys = hidden.keys
    #if !UX_TEST
      NSWorkspace.shared.notificationCenter.addObserver(
        self, selector: #selector(appLaunched(_:)),
        name: NSWorkspace.didLaunchApplicationNotification, object: nil)
      NotificationCenter.default.addObserver(
        self, selector: #selector(scheduleHiddenCheck),
        name: NSApplication.didChangeScreenParametersNotification, object: nil)
    #endif
    let restoreFold = UserDefaults.standard.bool(forKey: "folded")
    // Marker reserves space only. Outside-click monitors handle dismissal.
    configureDivider(marker)
    blankSpace.observe([marker])
    toggle.button?.target = self
    toggle.button?.action = #selector(click)
    toggle.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    if let button = toggle.button {
      pocketPress.openReplicaAction = { [weak self] rightClick, optionClick in
        self?.handleClick(rightClick: rightClick, optionClick: optionClick)
      }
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
      self, selector: #selector(spaceChanged),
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
        if CommandLine.arguments.contains("--selection-test") {
          testHiddenSelection()
          return
        }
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
    resetDividers()
  }

  func after(_ seconds: Double, _ action: @escaping () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: action)
  }

  @objc private func spaceChanged() {
    if presenting || closingGroups || !popupFrames.isEmpty { dismissGroups(animated: false) }
    displayChanged()
  }

  @objc func displayChanged() {
    reveal.cancelFold()
    displayRefresh?.cancel()
    notchPocket.update(toggle.button)
    let work = DispatchWorkItem { [weak self] in
      guard let self, let button = self.toggle.button, let anchor = button.window,
        let screen = anchor.screen else { return }
      if let groupScreen = self.groupScreen, groupScreen != screen.frame {
        self.dismissGroups(animated: false)
      }
      self.pocketPress.sync()
      self.pocketPress.finishReplica()
      self.resize()
      self.pocketIcon.render(on: button, leadingSpace: self.inlineWidth)
      self.notchPocket.update(button)
      self.blankSpace.refreshMenu()
    }
    displayRefresh = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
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
    notchPocket.update(toggle.button)
    blankSpace.active = folded
    marker.button?.title = folded ? "" : "│"
    marker.button?.window?.ignoresMouseEvents = true
    marker.button?.isHidden = folded
    marker.button?.toolTip = folded ? nil : L("divider.tip")
    if folded {
      resize()
    } else {
      resetDividers()
    }
  }

  func saveFoldedState() {
    #if !UX_TEST
      UserDefaults.standard.set(folded, forKey: "folded")
    #endif
  }

  @objc func expand() {
    unfoldTemporarily()
    saveFoldedState()
    if !testing {
      autoFoldActive = true
      restartAutoFoldTimer()
    }
  }

  func unfoldTemporarily(animated: Bool = true) {
    layoutCheck?.cancel()
    layoutCheck = nil
    cancelAutoFoldTimer()
    pendingPreview?.cancel()
    pendingPreview = nil
    pendingPreviewTicket = nil
    pendingFold?.cancel()
    pendingFold = nil
    restoreCaptureSlots()
    let shouldReveal = animated && folded && !revealing && !testing
    dismissGroups(animated: false)
    if shouldReveal { reveal.play(anchor: toggle.button?.window, items: extras, opening: true) }
    generation += 1
    panel.close()
    scanning = false
    folded = false
    extras = []
    update()
  }

  @objc func fold() { fold(configure: false) }

  func fold(configure: Bool = false, preview: Bool = false, attempt: Int = 0) {
    guard !scanning, !folded else { return }
    cancelAutoFoldTimer()
    // If the expand reveal overlay is still covering the menu bar, clear it and
    // let MenuBarAgent finish returning icons from off-screen before capturing.
    if !testing && reveal.visibleFrame != nil {
      reveal.dismissOverlay()
      let ticket = generation
      after(0.25) {
        guard self.generation == ticket else { return }
        self.fold(configure: configure, preview: preview, attempt: attempt)
      }
      return
    }
    // Wait for a recent expand teardown to finish clearing spacers and sliding
    // the original icons back on screen before scanning or capturing them.
    if !testing {
      let remaining = expandSettleUntil - ProcessInfo.processInfo.systemUptime
      if remaining > 0 || hasLiveSpacerWindows() {
        let delay = max(0.12, min(0.5, remaining > 0 ? remaining : 0.15))
        let ticket = generation
        pendingFold?.cancel()
        let work = DispatchWorkItem { [weak self] in
          guard let self, self.generation == ticket else { return }
          self.pendingFold = nil
          self.fold(configure: configure, preview: preview, attempt: attempt)
        }
        pendingFold = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        return
      }
    }
    pendingFold?.cancel()
    pendingFold = nil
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
    let area = CaptureBounds.captureArea(
      menu: bounds, rightArea: screen.auxiliaryTopRightArea, dividerX: edge.minX)
    scanning = true
    update()
    generation += 1
    let ticket = generation

    let isCheck = testing
    let canRead = isCheck || AXIsProcessTrusted()
    let canCapture = CGPreflightScreenCaptureAccess()
    let screensInfo = NSScreen.screens.map { (frame: $0.frame, notched: $0.auxiliaryTopRightArea != nil) }
    let primaryTop = primary.frame.maxY
    let knownKeys = knownNotchHiddenKeys
    let apps =
      testing
      ? [NSRunningApplication.current]
      : NSWorkspace.shared.runningApplications.filter {
        $0.processIdentifier != getpid() && $0.processIdentifier > 0
      }
    DispatchQueue.global(qos: .userInitiated).async {
      let allItems = canRead ? Extra.scanAll(apps, screen: bounds) : []
      let localLeft = allItems.filter { $0.rect.minX < edge.minX }
      let activeRightMenuArea = rightArea.map {
        CGRect(x: $0.minX, y: bounds.minY, width: max(0, $0.maxX - $0.minX), height: bounds.height)
      }
      let mirror =
        !isCheck && rightArea != nil
        ? Extra.mirrorPlan(
          allItems: allItems, localLeftCount: localLeft.count, screens: screensInfo,
          primaryTop: primaryTop, activeRightArea: activeRightMenuArea, dividerX: edge.minX,
          dividerWidth: edge.width, pocketWidth: initialAnchor.width)
        : nil
      let notchObscured = !isCheck && mirror == nil && rightArea.map { edge.minX < $0.minX } == true
      let items: [Extra]
      let captureArea: CGRect
      if let mirror {
        items = mirror.items
        captureArea = mirror.area
      } else if configure && notchObscured {
        let extrasRight = allItems.filter {
          $0.rect.minX >= edge.minX && knownKeys.contains($0.key)
        }
        items = localLeft + extrasRight
        captureArea = area
      } else {
        items = localLeft
        captureArea = area
      }
      let rightCandidates =
        !configure && notchObscured && rightArea != nil
        ? allItems.filter { $0.rect.minX >= rightArea!.minX }
        : []
      DispatchQueue.main.async {
        let valid = {
          ticket == self.generation && self.marker.button?.window?.frame == edge
            && anchor.frame == initialAnchor && anchor.screen?.frame == initialScreen
        }
        func stable() -> Bool {
          guard ticket == self.generation else { return false }
          if valid() { return true }
          self.scanning = false
          self.notchPocket.update(self.toggle.button)
          if attempt < 6 { retry() }
          return false
        }
        guard stable() else { return }
        let finish: ([Extra], [String: (NSImage, Bool)]) -> Void = { captured, rightSnapshots in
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
          // The first AX read just after closing Settings can be empty.
          if items.isEmpty && canRead && !self.hidden.keys.isEmpty && attempt < 2 {
            self.scanning = false
            retry()
            return
          }
          #if UX_TEST
            // Existing layout fixtures use the entire test region.
            if !CommandLine.arguments.contains("--selection-test") {
              self.hidden = HiddenSelection(items.map(\.key))
            }
          #endif
          let keys = items.map(\.key)
          guard self.hidden.permits(keys, trusted: isCheck || AXIsProcessTrusted()),
            canRead, Set(localLeft.map(\.key)).isSubset(of: Set(keys))
          else {
            self.scanning = false
            self.saveFoldedState()
            self.update()
            // A new icon can arrive between the last Settings refresh and Preview.
            if preview && canRead && items.contains(where: { !self.hidden.keys.contains($0.key) }) {
              self.showSettings()
            } else {
              self.show(canRead ? L("hide.review") : L("access.required"))
            }
            return
          }
          if !notchObscured {
            self.knownNotchHiddenKeys = Set(items.map(\.key))
          }
          func commitFold() {
            self.scanning = false
            if !isCheck && !self.reveal.holdingFold {
              self.reveal.play(anchor: anchor, items: items, opening: false, edge: edge)
            }
            self.scannedWithAccess = canRead
            self.scannedWithCapture = canCapture
            self.folded = true
            self.update()
            if !isCheck {
              // AX icon widths omit the gaps between slots. Measure the full
              // span on the display that supplied the captures.
              let left = items.compactMap(\.captureRect).map(\.minX).min()
              let span = left.map { captureArea.maxX - $0 }
                ?? (anchor.frame.minX - (items.first?.x ?? anchor.frame.minX))
              let width = max(110, span + 48)
              self.reveal.prepare(anchor: anchor, divider: edge, width: width) {
                self.folded && !self.presenting && !self.revealing && ticket == self.generation
              }
              self.reconcileFoldedItems(
                ticket: ticket, menuY: bounds.minY, maxWidth: bounds.width,
                rightSnapshots: rightSnapshots, previewAfter: preview && notchObscured,
                recover: notchObscured)
            }
            if preview && !notchObscured {
              if self.placingSpacers {
                self.pendingPreviewTicket = ticket
              } else {
                self.schedulePreview(ticket: ticket, delay: 0.55)
              }
            }
          }
          if canCapture {
            self.reveal.holdForFold(
              anchor: anchor, leftmost: items.first?.x ?? edge.minX,
              replica: self.notchPocket.visibleFrame, valid: stable, ready: commitFold)
          } else {
            commitFold()
          }
        }
        if isCheck {
          finish(items, [:])
        } else {
          let proceed: ([Extra]) -> Void = { captured in
            guard stable() else { return }
            if configure, mirror == nil, let rightArea, attempt < 2 {
              self.recoverNotchIcons(
                captured, menu: bounds, rightArea: rightArea, ticket: ticket
              ) { recovered in
                finish(recovered, [:])
              }
            } else if !rightCandidates.isEmpty, let rightArea, canCapture {
              let rightMenuArea = CGRect(
                x: rightArea.minX, y: bounds.minY,
                width: max(0, rightArea.maxX - rightArea.minX), height: bounds.height)
              Extra.capture(rightCandidates, screen: rightMenuArea) { rightCaptured in
                var map = [String: (NSImage, Bool)]()
                for item in rightCaptured {
                  if let snap = item.snapshot {
                    map[item.key] = (snap, item.isMonochrome)
                  }
                }
                finish(captured, map)
              }
            } else {
              finish(captured, [:])
            }
          }
          self.captureIcons(
            items, menu: bounds, area: captureArea, mirror: mirror != nil,
            activeArea: activeRightMenuArea, valid: valid, completion: proceed)
        }
      }
    }
  }

  // On a standalone notched display where the unfolded divider sits behind the
  // notch, macOS 26 MenuBarAgent can temporarily reorder a left-of-divider item
  // to the right of the notch until collapsed. Once collapsed, scan off-screen
  // items strictly left of the divider to recover the exact hidden list.
  private func reconcileFoldedItems(
    ticket: Int, menuY: CGFloat, maxWidth: CGFloat,
    rightSnapshots: [String: (NSImage, Bool)], previewAfter: Bool, recover: Bool
  ) {
    after(0.18) {
      guard self.folded, self.generation == ticket else { return }
      if self.placingSpacers {
        self.reconcileFoldedItems(
          ticket: ticket, menuY: menuY, maxWidth: maxWidth, rightSnapshots: rightSnapshots,
          previewAfter: previewAfter, recover: recover)
        return
      }
      guard let divider = self.marker.button?.window?.frame,
        divider.width > 100
      else {
        if previewAfter && self.folded && self.generation == ticket {
          self.schedulePreview(ticket: ticket, delay: 0.25)
        }
        return
      }
      let apps = NSWorkspace.shared.runningApplications.filter {
        $0.processIdentifier != getpid() && $0.processIdentifier > 0
      }
      let limit = divider.minX
      DispatchQueue.global(qos: .userInitiated).async {
        let offscreen = Extra.scanOffscreen(apps, before: limit, menuY: menuY, maxWidth: maxWidth)
        DispatchQueue.main.async {
          guard self.folded, self.generation == ticket, !self.revealing else { return }
          if !AXIsProcessTrusted() || (!offscreen.isEmpty &&
            !self.hidden.permits(offscreen.map(\.key), trusted: true))
          {
            self.unfoldTemporarily(animated: false)
            self.saveFoldedState()
            self.show(L("hide.review"))
            return
          }
          if recover && !offscreen.isEmpty {
            let existingByKey = Dictionary(
              self.extras.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
            let merged: [Extra] = offscreen.map { item in
              if let existing = existingByKey[item.key] {
                return existing
              }
              var updated = item
              if let snapped = rightSnapshots[item.key] {
                updated.snapshot = snapped.0
                updated.isMonochrome = snapped.1
              }
              return updated
            }
            let resolved = self.snapshotCache.resolve(
              merged, allowed: CGPreflightScreenCaptureAccess())
            let changed = resolved.map(\.key) != self.extras.map(\.key)
            self.extras = resolved
            self.knownNotchHiddenKeys = Set(resolved.map(\.key))
            if changed && self.presenting {
              self.show()
            }
          }
          if previewAfter {
            self.schedulePreview(ticket: ticket, delay: 0.1)
          }
        }
      }
    }
  }

  var currentAppVersion: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
  }

  private func startUpdateChecks() {
    updateChecker.start(currentVersion: currentAppVersion) { [weak self] info in
      self?.applyAvailableUpdate(info)
    }
  }

  @objc private func didWake() {
    guard !testing else { return }
    scheduleHiddenCheck()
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

  @MainActor @objc func openUpdate(_ sender: NSMenuItem) {
    guard let version = sender.representedObject as? String else { return }
    updateInstaller.install(version, currentVersion: currentAppVersion)
  }

  func schedulePreview(ticket: Int, delay: Double) {
    pendingPreview?.cancel()
    pendingPreviewTicket = nil
    let work = DispatchWorkItem { [weak self] in
      guard let self else { return }
      if self.folded && self.generation == ticket { self.presentGroups() }
      self.pendingPreview = nil
    }
    pendingPreview = work
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
  }

  @objc func click() {
    // MenuBarAgent can deliver the status button action right after PocketPress
    // already handled the same inactive-display click via replica tracking.
    if pocketPress.recentlyFiredReplica { return }
    handleClick(
      rightClick: NSApp.currentEvent?.type == .rightMouseUp,
      optionClick: NSApp.currentEvent?.modifierFlags.contains(.option) == true)
  }

  private func handleClick(rightClick: Bool, optionClick: Bool = false) {
    pocketPress.cancelReplica()
    pendingPreview?.cancel()
    pendingPreview = nil
    pendingPreviewTicket = nil
    if rightClick {
      collapseTimer?.invalidate()
      let resumeAutoFold = autoFoldActive
      autoFoldTimer?.invalidate()
      autoFoldTimer = nil
      let menu = NSMenu()
      if let update = availableUpdate {
        let item = menu.addItem(
          withTitle: L("update.available", update.version), action: #selector(openUpdate(_:)),
          keyEquivalent: "")
        item.representedObject = update.version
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
      menu.popUp(positioning: nil, at: NSPoint(x: inlineWidth, y: -4),
        in: notchPocket.menuAnchor ?? toggle.button)
      restartCollapseTimer()
      if resumeAutoFold && !folded && !scanning {
        autoFoldActive = true
        restartAutoFoldTimer()
      }
    } else if scanning {
      return
    } else if !folded {
      returnToFolded = false
      fold()
    } else if optionClick {
      expand()
    } else if placingSpacers {
      // A click during verification should not open a strip at a trial position.
      pendingPreviewTicket = generation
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

  func show(_ message: String? = nil) {
    guard let button = toggle.button else { return }
    shiftedPanelOrigin = nil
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
      action(L("settings"), #selector(settings))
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
