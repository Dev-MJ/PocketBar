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
  private var cover: NSPanel?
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
    cover?.orderOut(nil)
    cover = nil
    background = nil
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
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
      guard self.epoch == id, canCapture() else { return }
      SCScreenshotManager.captureImage(in: rect) { image, _ in
        DispatchQueue.main.async {
          if self.epoch == id && canCapture() { self.background = image }
        }
      }
    }
  }

  func finishMenu() {
    guard let panel = cover else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
      panel.orderOut(nil)
      if self.cover === panel { self.cover = nil }
    }
  }

  // A cached strip can include an old desktop, window edge or status icon.
  // Sample only the area affected by the temporary status-item layout.
  func holdForActivation(anchor: NSWindow?, ready: @escaping () -> Void) {
    guard let anchor, let screen = anchor.screen, let primary = NSScreen.screens.first,
      CGPreflightScreenCaptureAccess()
    else {
      ready()
      return
    }
    let right = anchor.frame.minX
    // The original icons slide from the spacer's off-screen position,
    // well to the left of their final frames. Include the whole travel path.
    let left = max(screen.frame.minX, right - revealWidth - ceil(screen.frame.width * 0.5))
    let frame = CGRect(
      x: left, y: anchor.frame.minY, width: right - left, height: anchor.frame.height)
    guard !frame.isEmpty, frame.height <= 48, screen.frame.contains(frame),
      frame.maxY == screen.frame.maxY
    else {
      ready()
      return
    }
    let source = CGRect(
      x: frame.minX, y: primary.frame.maxY - frame.maxY, width: frame.width, height: frame.height)
    let id = epoch
    var pending = true
    func finish(_ image: CGImage?) {
      guard pending else { return }
      pending = false
      guard self.epoch == id else { return }
      if let image, anchor.frame.minX == right {
        let panel = self.makePanel(image: image, frame: frame)
        self.cover?.orderOut(nil)
        self.cover = panel
        self.show(panel)
      }
      ready()
    }
    SCScreenshotManager.captureImage(in: source) { image, _ in
      DispatchQueue.main.async { finish(image) }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { finish(nil) }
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

  private func makePanel(image: CGImage, frame: CGRect) -> NSPanel {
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
