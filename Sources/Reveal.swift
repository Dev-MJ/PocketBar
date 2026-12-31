import Cocoa
import ScreenCaptureKit

// MenuBarAgent moves the real items itself. Hold the empty strip over that
// motion, then uncover the settled items starting next to the toggle.
final class MenuStripPanel: NSPanel {
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

final class Reveal {
  private let transition = BarTransition()
  private var overlay: NSPanel?
  var visibleFrame: CGRect? { overlay?.frame }
  var iconOpacities: [CGFloat] { overlay?.contentView?.subviews.map(\.alphaValue) ?? [] }
  private var menuCovers = [NSPanel]()
  private var foldCovers = [NSPanel]()
  private var foldEpoch = 0
  var holdingFold: Bool { !foldCovers.isEmpty }
  #if UX_TEST
    var menuCoverFrames: [CGRect] { menuCovers.filter(\.isVisible).map(\.frame) }
    var foldCoverCount: Int { foldCovers.count }
    var pulseCount: Int {
      foldCovers.filter { $0.contentView?.layer?.sublayers?.last?.animation(forKey: "pulse") != nil }.count
    }
  #endif
  private var revealWidth: CGFloat = 440
  private var divider = CGRect.zero
  private var background: CGImage?
  private var area = CGRect.zero
  private var epoch = 0

  func dismissOverlay() {
    overlay?.orderOut(nil)
    overlay = nil
    transition.reset()
  }

  func cancel() {
    epoch += 1
    background = nil
  }

  // Each display has its own wallpaper, menu height, backing scale and notch.
  // Only cover rows that actually exist, including inactive menu bars.
  private struct Row {
    let frame: CGRect
    let source: CGRect
    let pocketX: CGFloat
  }

  private func foldRows(anchor: NSWindow, leftmost: CGFloat, replica: CGRect?,
    activationWidth: CGFloat? = nil) -> [Row] {
    let screens = NSScreen.screens
    guard let active = anchor.screen, let top = screens.first?.frame.maxY,
      CaptureBounds.menuBar(screen: active.frame, primaryTop: top, slot: anchor.frame) != nil
    else { return [] }
    let windows = screens.count > 1
      ? CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]] ?? [] : []
    var bars = [CGRect]()
    var pockets = [CGRect]()
    for window in windows {
      guard let level = window[kCGWindowLayer as String] as? Int,
        level == NSWindow.Level.mainMenu.rawValue || level == NSWindow.Level.statusBar.rawValue,
        let bounds = window[kCGWindowBounds as String] as? NSDictionary,
        var frame = CGRect(dictionaryRepresentation: bounds)
      else { continue }
      if level == NSWindow.Level.mainMenu.rawValue {
        bars.append(frame)
      } else if let name = window[kCGWindowName as String] as? String,
        name == "Pocket" || name == Bundle.main.bundleIdentifier,
        abs(frame.width - anchor.frame.width) <= 1
      {
        frame.origin.y = top - frame.maxY
        pockets.append(frame)
      }
    }
    return screens.compactMap { screen in
      let bounds = screen.frame
      let height: CGFloat
      if screen == active {
        height = anchor.frame.height
      } else if let bar = bars.first(where: {
        $0.minX == bounds.minX && $0.width == bounds.width && $0.minY == top - bounds.maxY
          && $0.height > 0 && $0.height <= 64
      }) {
        height = bar.height
      } else {
        return nil
      }
      let offset = bounds.maxX - active.frame.maxX
      guard let region = CaptureBounds.foldRegion(screen: bounds, primaryTop: top, height: height,
        rightArea: screen.auxiliaryTopRightArea, leftmost: leftmost + offset)
      else { return nil }
      // Prefer a measured replica. macOS 27 can composite the entire row
      // into one window, in which case status slots are aligned from the right.
      let center = replica.flatMap { region.frame.contains($0) ? $0.midX : nil }
        ?? pockets.first(where: { region.frame.contains($0) })?.midX
        ?? (anchor.frame.midX + offset)
      if let activationWidth {
        guard let frame = CaptureBounds.activationRegion(in: region.frame, pocketX: center,
          pocketWidth: anchor.frame.width, hiddenWidth: activationWidth,
          notched: screen.auxiliaryTopRightArea != nil) else { return nil }
        var source = frame
        source.origin.y = top - frame.maxY
        return Row(frame: frame, source: source, pocketX: center - frame.minX)
      }
      return Row(frame: region.frame, source: region.source, pocketX: center - region.frame.minX)
    }
  }

  func holdForFold(anchor: NSWindow, leftmost: CGFloat, replica: CGRect?,
    valid: @escaping () -> Bool, ready: @escaping () -> Void)
  {
    cancelFold()
    let id = foldEpoch
    let rows = foldRows(anchor: anchor, leftmost: leftmost, replica: replica)
    guard !rows.isEmpty, CGPreflightScreenCaptureAccess() else { ready(); return }
    captureRows(rows) { captures in
      guard valid() else { return }
      if self.foldEpoch == id {
        for (row, image) in captures {
          let panel = self.makePanel(image: image, frame: row.frame, blendEdges: false)
          panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 5)
          self.addPulse(to: panel, image: image, center: row.pocketX)
          self.foldCovers.append(panel)
          self.show(panel)
        }
      }
      ready()
    }
  }

  private func captureRows(_ rows: [Row], completion: @escaping ([(Row, CGImage)]) -> Void) {
    var remaining = rows.count
    var captures = [(Row, CGImage)]()
    // Collect on the main queue and commit once. A slow or disconnected
    // display must not block the others or resurrect an old capture.
    func finish() {
      guard remaining >= 0 else { return }
      remaining = -1
      completion(captures)
    }
    for row in rows {
      SCScreenshotManager.captureImage(in: row.source) { image, _ in
        DispatchQueue.main.async {
          guard remaining > 0 else { return }
          if let image { captures.append((row, image)) }
          remaining -= 1
          if remaining == 0 { finish() }
        }
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { finish() }
  }

  // Dim the captured glyph with a strip of its own menu background. Animating
  // the real button alone would be invisible under the still image.
  private func addPulse(to panel: NSPanel, image: CGImage, center: CGFloat) {
    guard let layer = panel.contentView?.layer, center >= 16, center <= panel.frame.width - 16,
      !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
    let dim = CALayer()
    dim.frame = CGRect(x: floor(center) - 12, y: 0, width: 25, height: panel.frame.height)
    dim.contents = image
    dim.contentsRect = CGRect(x: (center - 15) / panel.frame.width, y: 0,
      width: 2 / panel.frame.width, height: 1)
    dim.opacity = 0
    layer.addSublayer(dim)
    dim.add(PocketIcon.pulse(from: 0, to: 0.68), forKey: "pulse")
  }

  func cancelFold() {
    foldEpoch += 1
    for panel in foldCovers { panel.orderOut(nil) }
    foldCovers.removeAll()
  }

  func finishFold() {
    guard holdingFold else { return }
    let id = foldEpoch
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.23) { [weak self] in
      guard let self, self.foldEpoch == id else { return }
      if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        self.cancelFold()
        return
      }
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.16
        context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        for panel in self.foldCovers { panel.animator().alphaValue = 0 }
      } completionHandler: {
        if self.foldEpoch == id { self.cancelFold() }
      }
    }
  }

  func prepare(anchor: NSWindow, divider: CGRect, width: CGFloat, canCapture: @escaping () -> Bool)
  {
    cancel()
    self.divider = divider
    revealWidth = width
    guard let screen = anchor.screen, canAnimate(on: screen), let primary = NSScreen.screens.first
    else { return }
    let right = anchor.frame.minX
    let left = max(screen.frame.minX, right - width - ceil(screen.frame.width * 0.5))
    guard
      let menu = CaptureBounds.menuBar(
        screen: screen.frame, primaryTop: primary.frame.maxY, slot: anchor.frame)
    else { return }
    let height = menu.height
    area = CGRect(x: left, y: screen.frame.maxY - height, width: right - left, height: height)
    guard area.width > 0, height > 0, screen.frame.contains(area), CGPreflightScreenCaptureAccess()
    else { return }
    let rect = CGRect(x: left, y: primary.frame.maxY - area.maxY, width: area.width, height: height)
    let id = epoch
    func captureBackground() {
      guard self.epoch == id, canCapture() else { return }
      if self.holdingFold {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { captureBackground() }
        return
      }
      SCScreenshotManager.captureImage(in: rect) { image, _ in
        DispatchQueue.main.async {
          if self.epoch == id && canCapture() { self.background = image }
        }
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) { captureBackground() }
  }

  func finishMenu(_ completion: @escaping () -> Void) {
    epoch += 1
    let panels = menuCovers
    guard !panels.isEmpty else { completion(); return }
    // Keep the old panels above the originals until the fold animation ends.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
      for panel in panels { panel.orderOut(nil) }
      self.menuCovers.removeAll { panels.contains($0) }
      if self.menuCovers.isEmpty { completion() }
    }
  }

  func holdForActivation(anchor: NSWindow, replica: CGRect?, glyph: NSImage?,
    ready: @escaping () -> Void)
  {
    let id = epoch
    let rows = foldRows(anchor: anchor, leftmost: anchor.frame.minX - revealWidth,
      replica: replica, activationWidth: revealWidth)
    guard !rows.isEmpty else { return }
    func install(_ captures: [(Row, CGImage)]) {
      guard self.epoch == id else { return }
      for row in rows {
        let image = captures.first { $0.0.frame == row.frame }?.1
        let panel = self.makePanel(image: image, frame: row.frame, blendEdges: false)
        // Block clicks on the originals underneath, even without capture access.
        panel.ignoresMouseEvents = false
        if image == nil {
          panel.backgroundColor = .windowBackgroundColor
          if row.pocketX < row.frame.width, let glyph {
            let icon = NSImageView(image: glyph)
            icon.frame = CGRect(x: row.pocketX - 11, y: (row.frame.height - 22) / 2,
              width: 22, height: 22)
            panel.contentView?.addSubview(icon)
          }
        }
        self.menuCovers.append(panel)
        self.show(panel)
      }
      // Let the compositor present the covers before moving any originals.
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60) {
        if self.epoch == id { ready() }
      }
    }
    if CGPreflightScreenCaptureAccess() { captureRows(rows, completion: install) }
    else { install([]) }
  }

  // A single captured strip cannot follow mirrored layouts or items crossing the notch.
  private func canAnimate(on screen: NSScreen) -> Bool {
    NSScreen.screens.count == 1 && screen.auxiliaryTopRightArea == nil
  }

  func play(anchor: NSWindow?, items: [Extra], opening: Bool, edge: CGRect? = nil) {
    guard let anchor, let screen = anchor.screen, canAnimate(on: screen), let background,
      !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
      abs(area.maxX - anchor.frame.minX) < 2, area.maxY == screen.frame.maxY,
      screen.frame.contains(area)
    else { return }
    animate(
      image: background, frame: area, items: items, divider: edge ?? divider, opening: opening)
  }

  // The system moves the originals underneath. Animate their crops at their
  // settled positions and hand control back once MenuBarAgent has stopped.
  func animate(image: CGImage, frame: CGRect, items: [Extra], divider: CGRect, opening: Bool) {
    guard let primary = NSScreen.screens.first else { return }
    overlay?.orderOut(nil)
    transition.reset()
    let panel = makePanel(image: image, frame: frame)
    overlay = panel
    for item in items {
      guard let snapshot = item.snapshot else { continue }
      var rect = item.rect
      rect.origin.y = primary.frame.maxY - rect.maxY
      guard frame.intersects(rect) else { continue }
      let icon = NSImageView(frame: rect.offsetBy(dx: -frame.minX, dy: -frame.minY))
      icon.image = snapshot
      icon.imageScaling = .scaleAxesIndependently
      panel.contentView?.addSubview(icon)
    }
    if frame.contains(divider) {
      let line = NSTextField(labelWithString: "│")
      line.textColor = .white
      line.sizeToFit()
      line.setFrameOrigin(
        NSPoint(
          x: divider.midX - frame.minX - line.frame.width / 2,
          y: divider.midY - frame.minY - line.frame.height / 2))
      panel.contentView?.addSubview(line)
    }
    transition.attach(strip: panel, content: nil, initiallyOpen: !opening)
    transition.run(opening: opening)
    show(panel)
    DispatchQueue.main.asyncAfter(deadline: .now() + (opening ? 0.38 : 0.30)) { [weak self] in
      guard let self, self.overlay === panel else { return }
      panel.orderOut(nil)
      self.overlay = nil
      self.transition.reset()
    }
  }

  private func show(_ panel: NSPanel) {
    panel.orderFrontRegardless()
    panel.displayIfNeeded()
    CATransaction.flush()
  }

  private func makePanel(image: CGImage?, frame: CGRect, blendEdges: Bool = true) -> NSPanel {
    let panel = MenuStripPanel(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
    panel.ignoresMouseEvents = true
    panel.hasShadow = false
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.animationBehavior = .none
    panel.collectionBehavior = [.transient, .fullScreenAuxiliary, .ignoresCycle]
    let view = NSView(frame: CGRect(origin: .zero, size: frame.size))
    view.wantsLayer = true
    panel.contentView = view
    panel.setFrame(frame, display: false)
    guard let layer = view.layer else { return panel }
    let strip = CALayer()
    strip.frame = view.bounds
    strip.contents = image
    layer.addSublayer(strip)
    guard blendEdges else { return panel }
    // Blend the ends into the live menu bar when the newly active app
    // changes its tint. Keep the actual icon path fully opaque.
    let edges = CAGradientLayer()
    edges.frame = view.bounds
    edges.startPoint = CGPoint(x: 0, y: 0.5)
    edges.endPoint = CGPoint(x: 1, y: 0.5)
    let clear = NSColor.clear.cgColor
    let opaque = NSColor.black.cgColor
    edges.colors = [clear, opaque, opaque, clear]
    edges.locations = [
      0, NSNumber(value: min(0.25, 96 / frame.width)),
      NSNumber(value: 1 - min(0.1, 24 / frame.width)), 1,
    ]
    strip.mask = edges
    return panel
  }
}
