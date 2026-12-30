import Cocoa

// MenuBarAgent highlights the entire status slot even when its button is disabled.
// Keep the blank portion inert and let the normal outside-click monitor dismiss groups.
final class BlankSpace: NSObject {
  private var slots = [NSWindow]()
  private var activeSlot: NSWindow? {
    let wide = slots.filter { $0.frame.width > 30 && $0.frame.height <= 48 }
    return wide.filter { $0.occlusionState.contains(.visible) }.max { $0.frame.maxX < $1.frame.maxX }
      ?? wide.max { $0.frame.maxX < $1.frame.maxX }
  }
  private func display(for slot: NSWindow) -> NSScreen? {
    let anchor = CGPoint(x: slot.frame.maxX - 1, y: slot.frame.midY)
    return NSScreen.screens.first(where: { NSMouseInRect(anchor, $0.frame, false) }) ?? slot.screen
  }
  private let panel: MenuStripPanel = {
    let panel = MenuStripPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    panel.isOpaque = false
    panel.hasShadow = false
    panel.backgroundColor = NSColor.black.withAlphaComponent(0.001)
    panel.animationBehavior = .none
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
    panel.collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary, .ignoresCycle]
    panel.setAccessibilityElement(false)
    return panel
  }()
  private var menuEnd: CGFloat?
  func leftBoundary(on screen: NSScreen) -> CGFloat {
    let menu = menuEnd ?? screen.frame.midX
    let notch = screen.auxiliaryTopRightArea?.minX ?? screen.frame.minX
    return max(menu, notch)
  }

  var active = false {
    didSet {
      guard active != oldValue else { return }
      if active { refreshMenu() } else { sync() }
    }
  }

  func observe(_ items: [NSStatusItem]) {
    NotificationCenter.default.removeObserver(self)
    NSWorkspace.shared.notificationCenter.removeObserver(self)
    let windows = items.compactMap { $0.button?.window }
    slots = windows
    guard !windows.isEmpty else {
      panel.orderOut(nil)
      return
    }
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(refreshMenu),
      name: NSWorkspace.didActivateApplicationNotification, object: nil)
    for window in windows {
      for name in [
        NSWindow.didMoveNotification, NSWindow.didResizeNotification,
        NSWindow.didChangeOcclusionStateNotification,
      ] {
        NotificationCenter.default.addObserver(
          self, selector: #selector(sync), name: name, object: window)
      }
    }
    sync()
  }

  // A long application menu can extend over the spacer. Leave those menus
  // clickable, and use only the right half until their bounds are known.
  @objc func refreshMenu() {
    guard active else { return }
    menuEnd = nil
    sync()
    guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
      let slot = activeSlot, let screen = display(for: slot)
    else { return }
    let pid = app.processIdentifier
    let bounds = screen.frame
    DispatchQueue.global(qos: .utility).async { [weak self] in
      let root = AXUIElementCreateApplication(pid)
      AXUIElementSetMessagingTimeout(root, 0.1)
      guard let bar = Extra.read(root, "AXMenuBar"), CFGetTypeID(bar) == AXUIElementGetTypeID(),
        let items = Extra.read(bar as! AXUIElement, "AXChildren") as? [AXUIElement]
      else { return }
      var end = bounds.minX
      for item in items {
        var rect = CGRect.zero
        guard let value = Extra.read(item, "AXFrame"), CFGetTypeID(value) == AXValueGetTypeID(),
          AXValueGetValue(value as! AXValue, .cgRect, &rect),
          rect.minX >= bounds.minX, rect.maxX <= bounds.maxX
        else { continue }
        end = max(end, rect.maxX)
      }
      let right = end
      DispatchQueue.main.async { [weak self = self] in
        guard let self, active, let slot = activeSlot, self.display(for: slot)?.frame == bounds,
          right > bounds.minX,
          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        else { return }
        menuEnd = right + 8
        sync()
      }
    }
  }

  @objc private func sync() {
    guard active, let slot = activeSlot, slot.occlusionState.contains(.visible),
      let screen = display(for: slot), slot.frame.width > 30,
      slot.frame.height <= 48, slot.frame.maxY == screen.frame.maxY
    else {
      panel.orderOut(nil)
      return
    }
    let left = leftBoundary(on: screen)
    guard left < slot.frame.maxX else {
      panel.orderOut(nil)
      return
    }
    var covered = slot.frame
    for other in slots.sorted(by: { $0.frame.maxX > $1.frame.maxX })
    where other.occlusionState.contains(.visible) && other.frame.width > 30
      && other.frame.maxY == covered.maxY && abs(other.frame.maxX - covered.minX) <= 1 {
      covered = covered.union(other.frame)
    }
    let region = covered.intersection(
      CGRect(
        x: left, y: screen.frame.minY,
        width: screen.frame.maxX - left, height: screen.frame.height))
    guard !region.isEmpty else {
      panel.orderOut(nil)
      return
    }
    panel.setFrame(region, display: false)
    panel.orderFrontRegardless()
  }
}
