import Cocoa

final class PocketBar: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
  let reveal = Reveal()
  let transition = BarTransition()
  let pocketIcon = PocketIcon()
  let pocketPress = PocketPress()
  let blankSpace = BlankSpace()
  var closingGroups = false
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
  var generation = 0
  var testing = CommandLine.arguments.contains("--check")
  var pressed = false
  @objc func didPress() { pressed = true }
  var sample: NSStatusItem?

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
    if let button = toggle.button { pocketPress.install(on: button) }
    panel.delegate = self
    panel.behavior = .transient
    panel.animates = false
    NotificationCenter.default.addObserver(
      self, selector: #selector(resize),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    update()
    if testing {
      menuKeys = []
      sample = NSStatusBar.system.statusItem(withLength: 20)
      sample?.button?.title = "△"
      sample?.button?.target = self
      sample?.button?.action = #selector(didPress)
      check()
    } else {
      #if UX_TEST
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
  }

  func after(_ seconds: Double, _ action: @escaping () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: action)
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
    if !testing { UserDefaults.standard.set(false, forKey: "folded") }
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
    let bounds = CGRect(
      x: screen.frame.minX, y: primary.frame.maxY - screen.frame.maxY,
      width: screen.frame.width, height: screen.frame.height)
    scanning = true
    update()
    generation += 1
    let ticket = generation

    let isCheck = testing
    let apps =
      testing
      ? [NSRunningApplication.current]
      : NSWorkspace.shared.runningApplications.filter {
        $0.processIdentifier != getpid() && $0.processIdentifier > 0
      }
    DispatchQueue.global(qos: .userInitiated).async {
      let items =
        (isCheck || AXIsProcessTrusted()) ? Extra.scan(apps, before: edge.minX, screen: bounds) : []
      DispatchQueue.main.async {
        guard ticket == self.generation else { return }
        let finish: ([Extra]) -> Void = { items in
          guard ticket == self.generation else { return }
          NSLog(
            "PocketBar actual menu icons %ld/%ld, access=%d",
            items.filter { $0.snapshot != nil }.count, items.count,
            CGPreflightScreenCaptureAccess() ? 1 : 0)
          NSLog(
            "Accessible status menus %ld/%ld", items.filter { $0.menuElement != nil }.count,
            items.count)
          self.extras = items
          self.scanning = false
          if configure {
            self.update()
            self.showSettings()
            return
          }
          if !isCheck { self.reveal.play(anchor: anchor, items: items, opening: false, edge: edge) }
          self.folded = true
          if !self.testing { UserDefaults.standard.set(true, forKey: "folded") }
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

  @objc func click() {
    if NSApp.currentEvent?.type == .rightMouseUp {
      collapseTimer?.invalidate()
      let menu = NSMenu()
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

  @objc func activate(_ button: NSButton) {
    guard !closingGroups, extras.indices.contains(button.tag) else { return }
    restartCollapseTimer()
    let item = extras[button.tag]
    let anchor = button.window?.convertToScreen(button.convert(button.bounds, to: nil))
    if let anchor, let source = item.menuElement,
      showAnchored(Extra.menuItems(source), below: anchor)
    {
      return
    }
    activateIndex(button.tag, below: anchor)
  }

  func activateIndex(_ index: Int, below box: CGRect? = nil) {
    guard extras.indices.contains(index), folded, !revealing else { return }
    let item = extras[index]
    if item.open() { return }
    revealing = true
    let ticket = generation
    reveal.holdForActivation(anchor: toggle.button?.window) {
      guard self.generation == ticket, self.revealing else {
        self.reveal.finishMenu()
        return
      }
      self.update()
      self.after(0.08) {
        guard self.generation == ticket else { return }
        if let box, let source = Extra.menuChild(item.element) {
          let entries = Extra.menuItems(source)
          if entries.contains(where: { !$0.title.isEmpty }) {
            self.endReveal()
            _ = self.showAnchored(entries, below: box)
            return
          }
        }
        let accepted = item.open()
        self.after(0.04) {
          guard self.generation == ticket else { return }
          self.endReveal()
          if !accepted { NSSound.beep() }
        }
      }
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
    if !folded {
      label("PocketBar", heading: true)
      label(L("setup"))
      if !AXIsProcessTrusted() {
        label(L("setup.access"))
        action(L("access.info"), #selector(permission))
      }
      label(L("setup.button"))
    } else if !testing && !AXIsProcessTrusted() {
      action(L("access.info"), #selector(permission))
      label(L("expand.tip"))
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
        cell.image = extra.displayImage
        cell.imagePosition = .imageOnly
        cell.bezelStyle = .regularSquare
        cell.isBordered = false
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
    let anchor = pocketIcon.pinnedView ?? button
    panel.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
  }

  func check() {
    after(0.65) {
      guard self.sample?.button?.window?.occlusionState.contains(.visible) == true else { exit(1) }
      self.show()
      print("setup", self.panel.contentSize)
      guard self.panel.contentSize.width > 180, self.panel.contentSize.height > 75 else { exit(7) }
      self.fold()
      self.after(0.85) {
        print(
          "items", self.extras.map { $0.x }, "hidden",
          self.sample?.button?.window?.occlusionState.contains(.visible) == false)
        guard self.extras.count == 1,
          self.sample?.button?.window?.occlusionState.contains(.visible) == false
        else { exit(2) }
        let ctx = CGContext(
          data: nil, width: 120, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 48))
        let icon = Extra.crop(
          ctx.makeImage()!, in: CGRect(x: 250, y: 2, width: 60, height: 24),
          for: CGRect(x: 280, y: 2, width: 30, height: 24))
        guard icon?.size == NSSize(width: 27.5, height: 22) else { exit(8) }
        self.extras[0].snapshot = icon
        let first = self.extras[0]
        self.extras.append(
          Extra(element: first.element, name: "Test 2", key: "second", rect: first.rect))
        self.showSettings()
        print("settings", self.preferences.frame)
        print(
          "locale", self.preferences.title, L("delay", 10), self.permissionMenu().items.map(\.title)
        )
        print("guide", PocketPermission.screen.explanation(granted: false).messageText)
        guard self.preferences.frame.width >= 480, self.preferences.frame.height > 130 else {
          exit(9)
        }
        self.preferences.orderOut(nil)
        let segment = NSSegmentedControl(
          labels: ["A", "B"], trackingMode: .selectOne, target: nil, action: nil)
        segment.tag = 0
        segment.selectedSegment = 1
        self.setPlacement(segment)
        self.presentGroups()
        guard self.hits.count == 1, self.hits[0] != nil else { exit(10) }
        self.after(0.35) {
          print("bar", self.panel.contentSize)
          guard self.panel.isShown, self.panel.contentSize.height >= 34 else { exit(3) }
          let button = NSButton()
          button.tag = 0
          self.activate(button)
          self.after(0.8) {
            print("action received", self.pressed)
            guard self.pressed, !self.revealing, self.presenting, self.inlineBar?.isVisible == true,
              self.panel.isShown
            else { exit(5) }
            self.endReveal()
            self.after(0.4) {
              guard self.sample?.button?.window?.occlusionState.contains(.visible) == false else {
                exit(6)
              }
              let frame = self.toggle.button!.window!.frame
              let strip = CGRect(
                x: frame.minX - 100, y: frame.minY, width: 100, height: frame.height)
              self.reveal.animate(
                image: ctx.makeImage()!, frame: strip, items: [first], divider: .zero, opening: true
              )
              self.expand()
              self.after(0.07) {
                if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                  guard self.reveal.visibleFrame == strip,
                    let opacity = self.reveal.iconOpacities.first,
                    opacity > 0, opacity < 1
                  else { exit(11) }
                }
              }
              self.after(0.58) {
                guard self.reveal.visibleFrame == nil else { exit(12) }
                guard self.sample?.button?.window?.occlusionState.contains(.visible) == true else {
                  exit(4)
                }
                print("restored")
                NSApp.terminate(nil)
              }
            }
          }
        }
      }
    }
  }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = PocketBar()
app.delegate = delegate
app.run()
