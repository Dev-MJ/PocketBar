import Cocoa

// MenuBarAgent can hide the mirrored pocket beside the notch while leaving
// its slot empty. Keep the native status item in place for the other displays.
final class NotchPocket {
  private final class Button: NSButton {
    var canActivate: (() -> Bool)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func sendAction(_ action: Selector?, to target: Any?) -> Bool {
      guard canActivate?() == true else { return false }
      return super.sendAction(action, to: target)
    }
    override func rightMouseDown(with event: NSEvent) {}
    override func rightMouseUp(with event: NSEvent) {
      if NSMouseInRect(convert(event.locationInWindow, from: nil), bounds, isFlipped),
        let action { _ = sendAction(action, to: target) }
    }
  }

  private let panel = MenuStripPanel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
    backing: .buffered, defer: false)
  var pinned = false
  private var timer: Timer?
  private var settlingUntil = TimeInterval.zero
  private weak var source: NSStatusBarButton?

  init() {
    panel.title = "PocketBar"
    panel.isOpaque = false
    panel.hasShadow = false
    // A completely clear borderless panel is click-through on alpha == 0 pixels,
    // so clicks on the hollow interior or padding around the pocket glyph fall
    // through to the menu bar underneath. Keep a barely non-zero alpha hit area.
    panel.backgroundColor = NSColor.black.withAlphaComponent(0.001)
    panel.animationBehavior = .none
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 4)
    panel.collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary, .ignoresCycle]
    let button = Button()
    button.isBordered = false
    (button.cell as? NSButtonCell)?.highlightsBy = []
    button.imagePosition = .imageOnly
    button.setAccessibilityLabel("PocketBar")
    button.canActivate = { [weak self] in
      guard let self else { return false }
      let frame = panel.frame
      refresh()
      return panel.isVisible && panel.frame == frame
    }
    panel.contentView = button
  }

  var visibleFrame: CGRect? { panel.isVisible ? panel.frame : nil }

  var menuAnchor: NSView? {
    NSApp.currentEvent?.window === panel ? panel.contentView : nil
  }

  func update(_ source: NSStatusBarButton?) {
    self.source = source
    guard source != nil, NSScreen.screens.contains(where: { $0.auxiliaryTopRightArea != nil }) else {
      timer?.invalidate()
      timer = nil
      panel.orderOut(nil)
      return
    }
    // MenuBarAgent can hide the real button several frames after resizing
    // the divider. Follow that transition before returning to the idle cadence.
    settlingUntil = ProcessInfo.processInfo.systemUptime + 2
    timer?.invalidate()
    refresh()
    scheduleRefresh()
  }

  private func scheduleRefresh() {
    let settling = ProcessInfo.processInfo.systemUptime < settlingUntil
    let timer = Timer(timeInterval: settling ? 1.0 / 30 : 0.5, repeats: false) { [weak self] _ in
      guard let self, source != nil else { return }
      refresh()
      scheduleRefresh()
    }
    if !settling { timer.tolerance = 0.1 }
    self.timer = timer
    RunLoop.main.add(timer, forMode: .common)
  }

  private func refresh() {
    guard !pinned else { return }
    guard let source, let button = panel.contentView as? Button,
      let screen = NSScreen.screens.first(where: { $0.auxiliaryTopRightArea != nil }),
      let area = screen.auxiliaryTopRightArea,
      let window = source.window,
      !(window.screen?.auxiliaryTopRightArea == area && window.occlusionState.contains(.visible)),
      let frame = hiddenSlot(for: source, in: area, screenMinX: screen.frame.minX)
    else {
      if panel.isVisible { panel.orderOut(nil) }
      return
    }
    button.image = source.image
    button.target = source.target
    button.action = source.action
    button.toolTip = source.toolTip
    if panel.frame != frame { panel.setFrame(frame, display: false) }
    if !panel.isVisible { panel.orderFrontRegardless() }
  }

  private func hiddenSlot(
    for source: NSStatusBarButton, in area: CGRect, screenMinX: CGFloat
  ) -> CGRect? {
    guard let top = NSScreen.screens.first?.frame.maxY, let width = source.window?.frame.width,
      let windows = CGWindowListCopyWindowInfo(.optionAll, 0) as? [[String: Any]]
    else { return nil }
    let items = windows.compactMap { window -> (CGRect, Bool, Bool)? in
      guard window[kCGWindowLayer as String] as? Int == NSWindow.Level.statusBar.rawValue,
        let bounds = window[kCGWindowBounds as String] as? NSDictionary,
        var frame = CGRect(dictionaryRepresentation: bounds), !frame.isEmpty, frame.height <= 48
      else { return nil }
      frame.origin.y = top - frame.maxY
      let name = window[kCGWindowName as String] as? String
      let pocket =
        name == "Pocket"
        || (name == Bundle.main.bundleIdentifier && abs(frame.width - width) <= 1)
      return (frame, pocket, window[kCGWindowIsOnscreen as String] as? Bool == true)
    }
    return CaptureBounds.hiddenPocket(in: area, items: items, screenMinX: screenMinX)
  }
}
