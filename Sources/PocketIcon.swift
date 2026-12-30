import Cocoa

/// A monochrome template, tinted by the system for the current menu bar.
final class PocketIcon {
  private static let frames = (0...30).map { draw(progress: CGFloat($0) / 30) }
  private let motion = BarTransition()
  private var target: Bool?

  private var index = 0
  private var leadingSpace: CGFloat = 0
  private var updateAvailable = false
  private let updateDot: BadgeDot = {
    let view = BadgeDot(frame: NSRect(x: 0, y: 0, width: 6, height: 6))
    view.wantsLayer = true
    view.layer?.backgroundColor = NSColor.systemYellow.cgColor
    view.layer?.cornerRadius = 3
    view.layer?.borderWidth = 0.6
    view.layer?.borderColor = NSColor.black.withAlphaComponent(0.35).cgColor
    view.isHidden = true
    return view
  }()

  // MenuBarAgent mirrors the native status image to other menu bars.
  // Keep it populated even while the slot widens to accommodate inline items.
  func render(on button: NSStatusBarButton, leadingSpace: CGFloat) {
    self.leadingSpace = leadingSpace
    let glyph = Self.frames[index]
    if leadingSpace > 0 {
      let size = NSSize(width: leadingSpace + glyph.size.width, height: glyph.size.height)
      let image = NSImage(size: size, flipped: false) { _ in
        glyph.draw(
          at: NSPoint(x: leadingSpace, y: 0), from: .zero, operation: .sourceOver, fraction: 1)
        return true
      }
      image.isTemplate = true
      button.image = image
    } else {
      button.image = glyph
    }
    syncUpdateDot(on: button)
  }

  // Fallback for a denied or timed-out screen capture. Never change the
  // button's intrinsic size or replace its accessibility and click targets.
  func setVerifying(_ verifying: Bool, on button: NSStatusBarButton?) {
    guard let button else { return }
    let key = "PocketBar.verifying"
    if !verifying || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      button.layer?.removeAnimation(forKey: key)
      return
    }
    button.wantsLayer = true
    button.layer?.add(Self.pulse(from: 1, to: 0.32), forKey: key)
  }

  static func pulse(from: CGFloat, to: CGFloat) -> CABasicAnimation {
    let pulse = CABasicAnimation(keyPath: "opacity")
    pulse.fromValue = from
    pulse.toValue = to
    pulse.duration = 0.36
    pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    pulse.autoreverses = true
    pulse.repeatCount = .infinity
    return pulse
  }

  func setUpdateAvailable(_ available: Bool, on button: NSStatusBarButton) {
    updateAvailable = available
    syncUpdateDot(on: button)
  }

  private func syncUpdateDot(on button: NSStatusBarButton) {
    if updateDot.superview !== button {
      button.addSubview(updateDot)
    }
    let dotSize: CGFloat = 6
    let width = max(button.bounds.width, leadingSpace + PocketBar.toggleWidth)
    let height = max(button.bounds.height, 22)
    let x = width - dotSize - 1.5
    let y = button.isFlipped ? 2.5 : (height - dotSize - 2.5)
    updateDot.frame = NSRect(x: x, y: y, width: dotSize, height: dotSize)
    updateDot.isHidden = !updateAvailable
  }

  func setExpanded(_ expanded: Bool, on button: NSStatusBarButton) {
    guard target != expanded else { return }
    if target == nil {
      motion.attach(strip: nil, content: nil, initiallyOpen: expanded)
      motion.onProgress = { [weak self, weak button] progress in
        guard let self else { return }
        index = Int((progress * CGFloat(Self.frames.count - 1)).rounded())
        if let button { render(on: button, leadingSpace: leadingSpace) }
      }
    }
    target = expanded
    motion.run(opening: expanded)
  }

  private static func draw(progress: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: 19, height: 19), flipped: false) { _ in
      guard let c = NSGraphicsContext.current?.cgContext else { return false }
      c.setStrokeColor(NSColor.black.cgColor)
      c.setLineWidth(1.6)
      c.setLineJoin(.round)
      c.move(to: CGPoint(x: 2, y: 12.5))
      c.addQuadCurve(to: CGPoint(x: 3, y: 13.5), control: CGPoint(x: 2, y: 13.6))
      c.addQuadCurve(to: CGPoint(x: 16, y: 13.5), control: CGPoint(x: 9.5, y: 12.9))
      c.addQuadCurve(to: CGPoint(x: 17, y: 12.5), control: CGPoint(x: 17, y: 13.6))
      c.addLine(to: CGPoint(x: 17, y: 6))
      c.addQuadCurve(to: CGPoint(x: 16, y: 4.5), control: CGPoint(x: 17, y: 5))
      c.addLine(to: CGPoint(x: 10.25, y: 1.8))
      c.addQuadCurve(to: CGPoint(x: 8.75, y: 1.8), control: CGPoint(x: 9.5, y: 1.45))
      c.addLine(to: CGPoint(x: 3, y: 4.5))
      c.addQuadCurve(to: CGPoint(x: 2, y: 6), control: CGPoint(x: 2, y: 5))
      c.closePath()
      c.strokePath()

      c.setFillColor(NSColor.black.cgColor)
      for i in 0..<3 {
        let t = min(1, max(0, (progress - CGFloat(i) * 0.11) / 0.78))
        let lift = t * t * (3 - 2 * t)
        let x = 13.75 - CGFloat(i) * 4.25
        let y = 8.5 + lift * (i == 1 ? 8.75 : 8.25)
        let dot = CGRect(x: x - 1.35, y: y - 1.35, width: 2.7, height: 2.7)
        // A transparent halo separates each dot from the rim as it passes.
        c.setBlendMode(.clear)
        c.fillEllipse(in: dot.insetBy(dx: -0.65, dy: -0.65))
        c.setBlendMode(.normal)
        c.fillEllipse(in: dot)
      }
      return true
    }
    image.isTemplate = true
    return image
  }
}

private final class BadgeDot: NSView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
