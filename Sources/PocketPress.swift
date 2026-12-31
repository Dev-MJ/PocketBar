import Cocoa

// MenuBarAgent paints a pressed background even for borderless status buttons.
// Keep the real button for accessibility and Command-drag. Route plain pointer
// presses through a nonactivating surface over just the pocket glyph.
final class PocketPress: NSView {
  private weak var button: NSStatusBarButton?
  private let surface = MenuStripPanel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
    backing: .buffered, defer: false)
  var pinned = false
  private var normalWidth: CGFloat = 0
  private var resizingFrom: CGPoint?
  var reservedWidth: CGFloat = 0 {
    willSet { resizingFrom = button?.window?.frame.origin }
  }
  private var pressed: Int?
  private var replicaDown: (point: CGPoint, button: Int, option: Bool)?
  var openReplicaAction: ((_ rightClick: Bool, _ optionClick: Bool) -> Void)?
  private var replicaClick: (work: DispatchWorkItem, fire: () -> Void)?
  private var lastReplicaFire: TimeInterval = 0
  var recentlyFiredReplica: Bool {
    ProcessInfo.processInfo.systemUptime - lastReplicaFire < 0.25
  }

  func install(on button: NSStatusBarButton) {
    guard let slot = button.window else { return }
    self.button = button
    surface.isOpaque = false
    surface.hasShadow = false
    surface.backgroundColor = NSColor.black.withAlphaComponent(0.001)
    surface.animationBehavior = .none
    surface.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 3)
    surface.collectionBehavior = [
      .canJoinAllSpaces, .transient, .fullScreenAuxiliary, .ignoresCycle,
    ]
    surface.setAccessibilityElement(false)
    surface.contentView = self
    for name in [
      NSWindow.didMoveNotification, NSWindow.didResizeNotification,
      NSWindow.didChangeOcclusionStateNotification,
    ] {
      NotificationCenter.default.addObserver(
        self, selector: #selector(sync), name: name, object: slot)
    }
    _ = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
      if event.modifierFlags.contains(.command) { self?.cancelReplica() }
      self?.surface.ignoresMouseEvents = event.modifierFlags.contains(.command)
    }
    _ = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
      if event.modifierFlags.contains(.command) { self?.cancelReplica() }
      self?.surface.ignoresMouseEvents = event.modifierFlags.contains(.command)
      return event
    }
    _ = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .leftMouseUp, .leftMouseDragged,
        .rightMouseDown, .rightMouseUp, .rightMouseDragged]
    ) { [weak self] event in self?.trackReplica(event) }
    sync()
  }

  // On an inactive display MenuBarAgent can use the first click only to
  // move the status item. Confirm both endpoints against the relocated glyph.
  private func trackReplica(_ event: NSEvent) {
    if event.type == .leftMouseDragged || event.type == .rightMouseDragged {
      replicaDown = nil
      return
    }
    let isDown = event.type == .leftMouseDown || event.type == .rightMouseDown
    if isDown { cancelReplica() }
    guard isDown || replicaDown?.button == event.buttonNumber,
      event.modifierFlags.intersection([.command, .shift, .control]).isEmpty,
      let point = event.screenPoint
    else { return }
    let option = event.modifierFlags.contains(.option)
    if isDown {
      guard let target = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }),
        target != button?.window?.screen, point.y > target.frame.maxY - 48
      else { return }
      replicaDown = (point, event.buttonNumber, option)
    } else if let down = replicaDown {
      replicaDown = nil
      let isOption = down.option || option
      let fire: () -> Void = { [weak self] in
        guard let self else { return }
        self.replicaClick = nil
        guard self.surface.isVisible, NSMouseInRect(down.point, self.surface.frame, false),
          NSMouseInRect(point, self.surface.frame, false),
          let button = self.button, let action = button.action
        else { return }
        self.lastReplicaFire = ProcessInfo.processInfo.systemUptime
        if let openReplicaAction = self.openReplicaAction {
          openReplicaAction(down.button == 1, isOption)
        } else {
          NSApp.sendAction(action, to: button.target, from: button)
        }
      }
      let work = DispatchWorkItem(block: fire)
      replicaClick = (work, fire)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }
  }

  func cancelReplica() {
    replicaDown = nil
    replicaClick?.work.cancel()
    replicaClick = nil
  }

  func finishReplica() {
    guard let pending = replicaClick else { return }
    pending.work.cancel()
    replicaClick = nil
    pending.fire()
  }

  @objc func sync() {
    guard !pinned else { return }
    guard let slot = button?.window, let screen = slot.screen, slot.isVisible,
      slot.frame.width > 0, slot.frame.height > 0, slot.frame.height <= 48,
      slot.frame.maxY == screen.frame.maxY, screen.frame.contains(slot.frame)
    else {
      surface.orderOut(nil)
      return
    }
    // MenuBarAgent resizes the slot before shifting its origin. Its temporary
    // right edge is over a neighbour, so keep the hit area still until it moves.
    if slot.frame.origin == resizingFrom && surface.isVisible { return }
    resizingFrom = nil
    if reservedWidth == 0 || normalWidth == 0 { normalWidth = slot.frame.width }
    var frame = slot.frame
    frame.origin.x = frame.maxX - normalWidth
    frame.size.width = normalWidth
    surface.setFrame(frame, display: false)
    surface.ignoresMouseEvents = NSEvent.modifierFlags.contains(.command)
    surface.orderFrontRegardless()
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {
    cancelReplica()
    lastReplicaFire = 0
    pressed = event.buttonNumber
  }
  override func rightMouseDown(with event: NSEvent) { mouseDown(with: event) }
  override func rightMouseUp(with event: NSEvent) { mouseUp(with: event) }
  override func mouseUp(with event: NSEvent) {
    let wasPressed = pressed == event.buttonNumber
    pressed = nil
    let inside = NSMouseInRect(convert(event.locationInWindow, from: nil), bounds, isFlipped)
    if wasPressed {
      guard inside, let button, let action = button.action else { return }
      NSApp.sendAction(action, to: button.target, from: button)
      return
    }
    if let down = replicaDown, down.button == event.buttonNumber {
      replicaDown = nil
      guard inside, NSMouseInRect(down.point, surface.frame, false),
        event.modifierFlags.intersection([.command, .shift, .control]).isEmpty,
        let button, let action = button.action
      else { return }
      lastReplicaFire = ProcessInfo.processInfo.systemUptime
      if let openReplicaAction = self.openReplicaAction {
        openReplicaAction(
          down.button == 1, down.option || event.modifierFlags.contains(.option))
      } else {
        NSApp.sendAction(action, to: button.target, from: button)
      }
    }
  }
}

extension NSEvent {
  var screenPoint: CGPoint? {
    guard let location = cgEvent?.location, let primary = NSScreen.screens.first else { return nil }
    return CGPoint(x: location.x, y: primary.frame.maxY - location.y)
  }
}
