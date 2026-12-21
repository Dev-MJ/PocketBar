import Cocoa

/// A monochrome template, tinted by the system for the current menu bar.
final class PocketIcon {
  private static let frames = (0...30).map { draw(progress: CGFloat($0) / 30) }
  private let motion = BarTransition()
  private var target: Bool?

  private var pin: MenuStripPanel?
  private var index = 0
  private var revision = 0

  // MenuBarAgent animates a resized status item from its previous origin.
  // Display only the glyph at the original location while space is reserved.
  func pin(to button: NSStatusBarButton) {
    revision += 1
    guard pin == nil, let window = button.window else { return }
    let frame = window.frame
    let panel = MenuStripPanel(
      contentRect: frame, styleMask: [.nonactivatingPanel, .borderless],
      backing: .buffered, defer: false)
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.animationBehavior = .none
    panel.ignoresMouseEvents = true
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
    let view = NSImageView(frame: CGRect(origin: .zero, size: frame.size))
    view.appearance = button.effectiveAppearance
    view.contentTintColor = .labelColor
    view.image = Self.frames[index]
    panel.contentView = view
    panel.setFrame(frame, display: false)
    pin = panel
    button.image = nil
    panel.orderFrontRegardless()
  }

  var pinnedView: NSView? { pin?.contentView }

  func unpin(from button: NSStatusBarButton) {
    revision += 1
    let expected = revision
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { [weak self] in
      guard let self, revision == expected else { return }
      button.image = Self.frames[index]
      pin?.orderOut(nil)
      pin = nil
    }
  }

  func setExpanded(_ expanded: Bool, on button: NSStatusBarButton) {
    guard target != expanded else { return }
    if target == nil {
      motion.attach(strip: nil, content: nil, initiallyOpen: expanded)
      motion.onProgress = { [weak self, weak button] progress in
        guard let self else { return }
        index = Int((progress * CGFloat(Self.frames.count - 1)).rounded())
        if let view = pin?.contentView as? NSImageView {
          view.image = Self.frames[index]
        } else if button?.image !== Self.frames[index] {
          button?.image = Self.frames[index]
        }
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
