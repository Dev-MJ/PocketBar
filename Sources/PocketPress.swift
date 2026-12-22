import Cocoa

// MenuBarAgent paints a pressed background even for borderless status buttons.
// Keep the real button for accessibility and Command-drag. Route plain pointer
// presses through a nonactivating surface over just the pocket glyph.
final class PocketPress: NSView {
  private weak var button: NSStatusBarButton?
  private let surface = MenuStripPanel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
    backing: .buffered, defer: false)
  private var normalWidth: CGFloat = 0
  var reservedWidth: CGFloat = 0
  private var pressed: Int?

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
      self?.surface.ignoresMouseEvents = event.modifierFlags.contains(.command)
    }
    _ = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
      self?.surface.ignoresMouseEvents = event.modifierFlags.contains(.command)
      return event
    }
    sync()
  }

  @objc func sync() {
    guard let slot = button?.window, let screen = slot.screen, slot.isVisible,
      slot.frame.width > 0, slot.frame.height > 0, slot.frame.height <= 48,
      slot.frame.maxY == screen.frame.maxY, screen.frame.contains(slot.frame)
    else {
      surface.orderOut(nil)
      return
    }
    if reservedWidth == 0 || normalWidth == 0 { normalWidth = slot.frame.width }
    var frame = slot.frame
    frame.origin.x = frame.maxX - normalWidth
    frame.size.width = normalWidth
    surface.setFrame(frame, display: false)
    surface.ignoresMouseEvents = NSEvent.modifierFlags.contains(.command)
    surface.orderFrontRegardless()
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) { pressed = event.buttonNumber }
  override func rightMouseDown(with event: NSEvent) { mouseDown(with: event) }
  override func rightMouseUp(with event: NSEvent) { mouseUp(with: event) }
  override func mouseUp(with event: NSEvent) {
    defer { pressed = nil }
    guard pressed == event.buttonNumber,
      bounds.contains(convert(event.locationInWindow, from: nil)),
      let button, let action = button.action
    else { return }
    NSApp.sendAction(action, to: button.target, from: button)
  }
}
